from lib import *
import re,pickle
pat=re.compile(rb"\x01\x00[\x10-\x60]\x00....[\x00-\x05]\x00\x00\x00....",re.S); h=[]
for a,o,s in dump:
    if not 0x8a60a000<=a<0x8b2a9000: continue
    seg=D[o:o+s]; i=0
    while True:
        m=pat.search(seg,i)
        if not m: break
        i=m.start()+1
        if m.start()%4==0: h.append((a+m.start()+4,struct.unpack_from("<Q",seg,m.start()+4)[0]))
pickle.dump(h,open("hits.pkl","wb"))
from ulog import *
for v,a,f,x in entries(-60,640):
    s=fmt(f,x).strip()
    if re.search(r"MMPM_|RM_AddRequest|RM_ReleaseRequest|RM_Reg|AUD_",s): print("%.6f %08x %s"%(v/HZ-OFF,a,s))
