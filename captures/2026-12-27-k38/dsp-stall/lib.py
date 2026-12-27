import struct,bisect
def segs(p):
    b=open(p,"rb").read(); assert b[:4]==b"\x7fELF" and b[4]==1
    off,=struct.unpack_from("<I",b,28); n,=struct.unpack_from("<H",b,44); r=[]
    for i in range(n): r.append(struct.unpack_from("<8I",b,off+32*i))
    return b,r
D,ds=segs("adsp.elf"); F,fs=segs("fw.mbn")
dump=sorted((p[3],p[1],p[4]) for p in ds if p[0]==1)  # phys, off, size
base=dump[0][0]
def rdp(pa,n):
    out=b""
    while n>0:
        for a,o,s in dump:
            if a<=pa<a+s: k=min(n,a+s-pa); out+=D[o+pa-a:o+pa-a+k]; pa+=k; n-=k; break
        else: return out
    return out
vm=[(p[2],p[3],p[5]) for p in fs if p[0]==1 and p[5]]
def va2pa(v):
    for a,p,s in vm:
        if a<=v<a+s: return p+v-a
def pa2va(x):
    for a,p,s in vm:
        if p<=x<p+s: return a+x-p
def rd(v,n):
    p=va2pa(v); return rdp(p,n) if p is not None else b""
def w(v): 
    b=rd(v,4); return struct.unpack("<I",b)[0] if len(b)==4 else None
def cs(v,n=200):
    b=rd(v,n); e=b.find(b"\0")
    if e<3: return None
    b=b[:e]; return b.decode() if all(32<=c<127 or c in(9,10) for c in b) else None
OFF=51.712; HZ=19.2e6
