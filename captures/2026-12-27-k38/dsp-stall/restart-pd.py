# Ask the ADSP's service registry to restart one protection domain (as pdr_restart_pd() does)
import socket,struct,sys
path=sys.argv[1].encode()
s=socket.socket(socket.AF_QIPCRTR,socket.SOCK_DGRAM); me=s.getsockname(); s.settimeout(2)
s.sendto(struct.pack("<5I",10,0,0,0,0),(me[0],0xfffffffe)); dst=None
while True:
    d,a=s.recvfrom(4096); c,svc,ins,node,port=struct.unpack("<5I",d[:20])
    if not svc: break
    if svc==0x42 and node==5: dst=(node,port)
assert dst; q=socket.socket(socket.AF_QIPCRTR,socket.SOCK_DGRAM); q.settimeout(8)
tlv=struct.pack("<BH",1,len(path))+path
q.sendto(struct.pack("<BHHH",0,1,0x24,len(tlv))+tlv,dst); d,_=q.recvfrom(4096)
print("answer",d.hex()); i=7
while i<len(d):
    t,l=struct.unpack("<BH",d[i:i+3]); v=d[i+3:i+3+l]; i+=3+l
    if t==2: print("result %d error 0x%x"%struct.unpack("<HH",v))
