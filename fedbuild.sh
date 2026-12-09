#!/bin/bash
# Build the four-system from source on a fresh lease (ubuntu or macos).
set -u
cd ~
LOG=/tmp/fedbuild.log; : > "$LOG"
say(){ echo "$(date -u +%H:%M:%SZ) $*" | tee -a "$LOG"; }
OS=$(uname); ARCH=linux-amd64; [ "$OS" = "Darwin" ] && ARCH=darwin-arm64
say "START os=$OS arch=$ARCH"
if [ ! -x ~/goroot/bin/go ]; then
  say "installing go1.25.1"
  curl -fsSL "https://go.dev/dl/go1.25.1.${ARCH}.tar.gz" -o /tmp/go.tgz 2>>"$LOG"
  rm -rf ~/goroot && mkdir -p ~/goroot && tar -C ~/goroot --strip-components=1 -xzf /tmp/go.tgz
fi
export PATH=~/goroot/bin:$PATH GOFLAGS=-mod=mod
say "go=$(go version 2>&1)"
mkdir -p ~/four-system && cd ~/four-system
for r in 8 http-mcp adapters; do
  [ -d "$r/.git" ] || git clone --depth 1 -b main "https://github.com/rrrishi123/$r.git" "$r" >>"$LOG" 2>&1
done
[ -d pilot/.git ] || git clone --depth 1 -b seer/anthropic-provider "https://github.com/rrrishi123/pilot.git" pilot >>"$LOG" 2>&1
say "cloned: $(ls -d */ 2>/dev/null | tr '\n' ' ')"
# collector
( cd 8 && [ -f build.sh ] && BUILD_SHA=$(git rev-parse --short HEAD) bash build.sh >>"$LOG" 2>&1 ) || true
[ -x 8/collector/collector ] || ( cd 8 && go build -o collector/collector ./collector >>"$LOG" 2>&1 )
# http-mcp
( cd http-mcp && { [ -f build.sh ] && bash build.sh || mkdir -p .bin && go build -o .bin/http-mcp ./...; } >>"$LOG" 2>&1 )
# adapters
( cd adapters && { [ -f build.sh ] && bash build.sh || { mkdir -p .bin && go build -o .bin/gitbroker ./cmd/gitbroker 2>/dev/null; go build -o .bin ./... ; }; } >>"$LOG" 2>&1 )
# pilot
( cd pilot && { [ -f build.sh ] && bash build.sh || { mkdir -p .bin && go build -o .bin/pilot ./... ; }; } >>"$LOG" 2>&1 )
say "BUILD_DONE collector=$([ -x 8/collector/collector ]&&echo y||echo n) httpmcp=$([ -x http-mcp/.bin/http-mcp ]&&echo y||echo n) gitbroker=$([ -x adapters/.bin/gitbroker ]&&echo y||echo n) pilot=$([ -x pilot/.bin/pilot ]&&echo y||echo n)"
