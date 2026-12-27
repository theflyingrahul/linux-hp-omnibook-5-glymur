from lib import *
import re,pickle
def fmt(f,a):
    i=0; out=""; pos=0
    for m in re.finditer(r"%([-0 #+]*\d*(?:\.\d+)?)(ll|l|h|hh|z)?([a-zA-Z%])",f):
        out+=f[pos:m.start()]; pos=m.end(); c=m.group(3)
        if c=="%": out+="%"; continue
        if c in "dixXuc" and m.group(2)=="ll":
            if i+1<len(a): v=a[i]|a[i+1]<<32; i+=2
            else: out+="?"; continue
        else:
            if i>=len(a): out+="?"; continue
            v=a[i]; i+=1
        if c=="s": out+=cs(v) or "<%x>"%v
        elif c in "di": out+=str(v-(1<<32) if (m.group(2)!="ll" and v>>31) else v)
        elif c=="u": out+=str(v)
        elif c=="f": out+="%x"%v
        else: out+="%x"%v
    return out+f[pos:]+("" if i>=len(a) else " | "+" ".join("%x"%x for x in a[i:]))
def entries(lo,hi):
    h=pickle.load(open("hits.pkl","rb")); r=[]
    for a,v in h:
        t=v/HZ-OFF
        if not lo<=t<=hi: continue
        hd=struct.unpack("<I",rdp(a-4,4) or b"\0"*4)[0]; n=hd>>16
        if hd&0xffff!=1 or not 16<=n<=160 or n%4: continue
        x=struct.unpack("<%dI"%((n-12)//4),rdp(a+8,n-12)); f=cs(x[0],400)
        r.append((v,pa2va(a),f if f else "RAW %x"%x[0],x[1:]))
    return sorted(set(r))
