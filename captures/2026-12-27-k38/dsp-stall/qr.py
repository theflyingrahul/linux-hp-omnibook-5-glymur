import socket,struct,time
def lookup():
    s=socket.socket(socket.AF_QIPCRTR,socket.SOCK_DGRAM); me=s.getsockname()
    s.sendto(struct.pack("<5I",10,0,0,0,0),(me[0],0xfffffffe)); s.settimeout(1); out=[]
    try:
        while True:
            d,a=s.recvfrom(4096); c,svc,ins,node,port=struct.unpack("<5I",d[:20])
            if not svc: break
            out.append((node,port,svc,ins))
    except socket.timeout: pass
    return me[0],out
me,l=lookup(); print("local node",me)
for x in sorted(l): print("node %d port %d service %d (0x%x) instance 0x%x"%(x[0],x[1],x[2],x[2],x[3]))
# An empty QMI request with an unknown message id: a live service answers with an error
for node,port,svc,ins in sorted(l):
    if node==me: continue
    s=socket.socket(socket.AF_QIPCRTR,socket.SOCK_DGRAM); s.settimeout(1.5); t=time.time()
    try:
        s.sendto(struct.pack("<BHHH",0,1,0x7ff0,0),(node,port)); d,a=s.recvfrom(4096); r="answers in %.1f ms: %s"%((time.time()-t)*1e3,d.hex())
    except socket.timeout: r="NO ANSWER"
    except OSError as e: r=str(e)
    print("  -> node %d service 0x%x: %s"%(node,svc,r))
