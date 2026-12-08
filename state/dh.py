import sys,os,hashlib,secrets
P=int("FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74020BBEA63B139B22514A08798E3404DDEF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7EDEE386BFB5A899FA5AE9F24117C4B1FE649286651ECE45B3DC2007CB8A163BF0598DA48361C55D39A69163FA8FD24CF5F83655D23DCA3AD961C62F356208552BB9ED529077096966D670C354E4ABC9804F1746C08CA237327FFFFFFFFFFFFFFFF",16)
G=2
f=os.path.expanduser("~/dh/secret")
def key(s): return hashlib.sha256(str(s).encode()).digest()
def ks(k,n):
    o=b"";c=0
    while len(o)<n: o+=hashlib.sha256(k+c.to_bytes(8,'big')).digest();c+=1
    return o[:n]
def xor(k,d): return bytes(a^b for a,b in zip(d,ks(k,len(d))))
cmd=sys.argv[1]
if cmd=="pub":
    if not os.path.exists(f): open(f,"w").write(str(secrets.randbits(256)|1<<255))
    x=int(open(f).read()); print(hex(pow(G,x,P))[2:])
elif cmd=="enc":  # enc <peer_pub_hex> <msg>
    x=int(open(f).read()); s=pow(int(sys.argv[2],16),x,P); k=key(s)
    print(xor(k,sys.argv[3].encode()).hex())
elif cmd=="dec":
    x=int(open(f).read()); s=pow(int(sys.argv[2],16),x,P); k=key(s)
    print(xor(key(s),bytes.fromhex(sys.argv[3])).decode())
elif cmd=="fp":
    x=int(open(f).read()); s=pow(int(sys.argv[2],16),x,P); print(hashlib.sha256(key(s)).hexdigest()[:16])
