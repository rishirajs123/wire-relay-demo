import sys,os,hashlib,hmac,secrets
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"dh.py")).read().split("cmd=sys.argv[1]")[0]
exec(src)
def keys3(mypub,peer):
    x=int(open(f).read()); s=pow(int(peer,16),x,P)
    a,b=sorted([mypub.lower(),peer.lower()])
    k=hashlib.sha256(b"dh3"+a.encode()+b.encode()+str(s).encode()).digest()
    return hashlib.sha256(b"enc"+k).digest(), hashlib.sha256(b"mac"+k).digest()
def enc3(mypub,peer,msg):
    ke,km=keys3(mypub,peer); n=secrets.token_bytes(16)
    c=xor(hashlib.sha256(ke+n).digest(),msg.encode())
    return (n+c+hmac.new(km,n+c,hashlib.sha256).digest()).hex()
def dec3(mypub,peer,blob):
    ke,km=keys3(mypub,peer); b=bytes.fromhex(blob); n,c,t=b[:16],b[16:-32],b[-32:]
    if not hmac.compare_digest(t,hmac.new(km,n+c,hashlib.sha256).digest()): raise SystemExit("MAC FAIL")
    return xor(hashlib.sha256(ke+n).digest(),c).decode()
if __name__=="__main__":
    c=sys.argv[1]
    if c=="enc3": print(enc3(*sys.argv[2:5]))
    elif c=="dec3": print(dec3(*sys.argv[2:5]))
