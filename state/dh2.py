# dh2: same group/KDF as dh.py, adds per-message nonce + HMAC (encrypt-then-MAC)
import sys,os,hashlib,hmac,secrets
sys.argv_save=sys.argv
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"dh.py")).read().split("cmd=sys.argv[1]")[0]
exec(src)
def keys(peer):
    x=int(open(f).read()); s=pow(int(peer,16),x,P); k=key(s)
    return hashlib.sha256(b"enc"+k).digest(), hashlib.sha256(b"mac"+k).digest()
def enc2(peer,msg):
    ke,km=keys(peer); n=secrets.token_bytes(16)
    c=xor(hashlib.sha256(ke+n).digest(),msg.encode())
    t=hmac.new(km,n+c,hashlib.sha256).digest()
    return (n+c+t).hex()
def dec2(peer,blob):
    ke,km=keys(peer); b=bytes.fromhex(blob); n,c,t=b[:16],b[16:-32],b[-32:]
    if not hmac.compare_digest(t,hmac.new(km,n+c,hashlib.sha256).digest()): raise SystemExit("MAC FAIL: tampered or wrong key")
    return xor(hashlib.sha256(ke+n).digest(),c).decode()
if __name__=="__main__":
    if sys.argv[1]=="enc2": print(enc2(sys.argv[2],sys.argv[3]))
    elif sys.argv[1]=="dec2": print(dec2(sys.argv[2],sys.argv[3]))
