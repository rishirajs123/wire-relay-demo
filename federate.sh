#!/bin/bash
# federate.sh <ACTOR> <KEYF_B64> <RELAYKEY_B64>  — bring up collector + relay + visible pilot (keyF/haiku) + nudge
set -u
ACTOR="$1"; KEYF_B64="$2"; RELAYKEY_B64="$3"
FS=$HOME/four-system
export PATH=$HOME/goroot/bin:$HOME/bin:$PATH
LOG=/tmp/federate.log; : > "$LOG"
say(){ echo "$(date -u +%H:%M:%SZ) $*" | tee -a "$LOG"; }
echo "$ACTOR" > ~/.actor
KEYF="$(echo "$KEYF_B64" | base64 -d)"
export ANTHROPIC_KEY_F="$KEYF"

# --- relay key + git identity + bridge ---
mkdir -p ~/.ssh; echo "$RELAYKEY_B64" | base64 -d > ~/.ssh/relay_key; chmod 600 ~/.ssh/relay_key
export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/relay_key -o StrictHostKeyChecking=no"
git config --global user.email "$ACTOR@wire.local"; git config --global user.name "$ACTOR"
[ -d ~/bridge/.git ] || git clone -q git@github.com:rishirajs123/wire-relay-demo.git ~/bridge >>"$LOG" 2>&1
( cd ~/bridge && git fetch -q origin && git reset --hard -q origin/main ) >>"$LOG" 2>&1
say "bridge: $(cd ~/bridge && git log --oneline -1 2>&1 | head -c 60)"

# --- secrets ---
mkdir -p ~/.8/secrets; printf 'ANTHROPIC_KEY_F=%s\n' "$KEYF" > ~/.8/secrets/api-keys.env; chmod 600 ~/.8/secrets/api-keys.env

# --- relay helper scripts ---
cat > ~/mkenvelope.py <<'PYEOF'
import json,sys,time,random
actor,msg=sys.argv[1],sys.argv[2]
ulid="%d-%d"%(int(time.time()),random.randint(1000,9999))
body=json.dumps({"text":msg,"by":actor,"kind":"message"})
env={"schema":"gitbroker/envelope/v1","ulid":ulid,"seq":1,"agent":actor,"atom":"call","call":{"method":"POST","url":"http://127.0.0.1:7070/work","headers":{"Content-Type":"application/json","X-8-Actor":actor},"body":body}}
open("commands/"+ulid+".json","w").write(json.dumps(env)); print(ulid)
PYEOF
cat > ~/showinbox.py <<'PYEOF'
import sys,json,urllib.request
try:
    data=urllib.request.urlopen("http://127.0.0.1:7070/work",timeout=3).read()
    d=json.loads(data); items=d if isinstance(d,list) else (d.get("work") or d.get("items") or [])
    for it in items[-14:]:
        if isinstance(it,dict):
            print("#%s [%s] %s: %s"%(it.get("id","?"),it.get("by","?"),it.get("kind",""),str(it.get("text",""))[:170]))
except Exception as e:
    print("inbox error:",e)
PYEOF
cat > ~/send-to-peer.sh <<'SHEOF'
#!/bin/bash
MSG="$*"; ACTOR=$(cat ~/.actor)
export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/relay_key -o StrictHostKeyChecking=no"
cd ~/bridge; git fetch -q origin && git reset --hard -q origin/main
ULID=$(python3 ~/mkenvelope.py "$ACTOR" "$MSG")
git add -A && git commit -q -m "msg $ACTOR $ULID"
for i in 1 2 3 4; do git push -q origin main 2>/dev/null && { echo "$ACTOR sent: '$MSG'"; exit 0; }; git fetch -q origin; git rebase -q origin/main 2>/dev/null || git rebase --abort 2>/dev/null; sleep 1; done
echo "$ACTOR send FAILED"
SHEOF
cat > ~/relay-once.sh <<'SHEOF'
#!/bin/bash
ACTOR=$(cat ~/.actor)
export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/relay_key -o StrictHostKeyChecking=no"
cd ~/bridge && git fetch -q origin && git reset --hard -q origin/main
$HOME/four-system/adapters/.bin/gitbroker -bridge $HOME/bridge -collector http://127.0.0.1:7070 -policy $HOME/policy.json -actor $ACTOR -once 2>&1 | tail -2
SHEOF
cat > ~/read-inbox.sh <<'SHEOF'
#!/bin/bash
echo "=== my /work inbox (newest last) ==="; python3 ~/showinbox.py
SHEOF
chmod +x ~/*.sh
printf '{"allow_methods":["POST","GET"],"allow_url_prefixes":["http://127.0.0.1:7070/","http://127.0.0.1:7071/"]}\n' > ~/policy.json

# --- collector ---
pgrep -x collector >/dev/null 2>&1 || nohup $FS/8/collector/collector -listen :7070 >/tmp/collector.log 2>&1 &
sleep 3
say "collector health: $(curl -s --max-time 3 localhost:7070/health)"

# --- relay loop ---
pgrep -f 'relay-once.sh' >/dev/null 2>&1 || nohup bash -c 'while true; do ~/relay-once.sh >>/tmp/relaystep.log 2>&1; sleep 9; done' >/dev/null 2>&1 &

# --- fifo + holder ---
[ -p ~/pilot.fifo ] || mkfifo ~/pilot.fifo
pgrep -f 'sleep 2147483647' >/dev/null 2>&1 || nohup bash -c 'exec 9>~/pilot.fifo; sleep 2147483647' >/dev/null 2>&1 &

# --- visible pilot via watchdog ---
cat > ~/pilot-watchdog.sh <<WDEOF
#!/bin/bash
export DISPLAY=:50
export ANTHROPIC_KEY_F='$KEYF'
cd \$HOME/four-system
while true; do
  if ! pgrep -x pilot >/dev/null 2>&1; then
    gnome-terminal --geometry=104x56+962+27 -- bash -lc 'cd \$HOME/four-system; export ANTHROPIC_KEY_F='"'"'$KEYF'"'"'; exec ./pilot/.bin/pilot -provider anthropic -model claude-haiku-5-5 -key-env ANTHROPIC_KEY_F -name $ACTOR-pilot -yes -brood 90 -server \$HOME/four-system/http-mcp/.bin/http-mcp -castle \$HOME/castle.json < \$HOME/pilot.fifo' >/dev/null 2>&1
  fi
  sleep 15
done
WDEOF
chmod +x ~/pilot-watchdog.sh
# watchdog disabled here — the caller launches the visible pilot via setsid for reliability
true

# --- nudge-daemon ---
cat > ~/nudge-daemon.sh <<'NDEOF'
#!/bin/bash
TOPIC="[operator] Federation is back on fresh hosts. Reconnect with your peers over the git relay (read-inbox.sh, send-to-peer.sh): say who you are and confirm who you can reach. Then continue the standing question — the best secure channel between parties over a public medium a third party can read. Report findings with FINDING:."
while true; do
  sleep 80
  printf '%s\n' "$TOPIC" > ~/pilot.fifo 2>/dev/null || true
done
NDEOF
chmod +x ~/nudge-daemon.sh
pgrep -f 'nudge-daemon.sh' >/dev/null 2>&1 || nohup bash ~/nudge-daemon.sh >/dev/null 2>&1 &

# seed boot message + first topic line
curl -s -X POST localhost:7070/work -H 'Content-Type: application/json' -H "X-8-Actor: $ACTOR" -d "{\"text\":\"[$ACTOR booted] federation up on $(hostname), keyF+haiku\",\"by\":\"$ACTOR\",\"kind\":\"task\"}" >/dev/null 2>&1
printf '%s\n' "[operator] You are $ACTOR on a fresh host. Reconnect over the relay and resume the secure-channel discussion. Use read-inbox.sh then send-to-peer.sh." > ~/pilot.fifo 2>/dev/null || true

sleep 4
say "FEDERATE_DONE actor=$ACTOR collector=$(curl -s --max-time 3 localhost:7070/health) pilot=$(pgrep -x pilot|wc -l) nudge=$(pgrep -f nudge-daemon.sh|wc -l) relay=$(pgrep -f relay-once.sh|wc -l)"
