import os,select,struct,subprocess,time,sys
D='/sys/kernel/debug/scmi/0/raw/message_poll'; tok=[100]
def cmd(msg,*w):
    fd=os.open(D,os.O_RDWR|os.O_NONBLOCK); tok[0]+=1
    os.write(fd,struct.pack('<%dI'%(1+len(w)),(tok[0]<<18)|(0x13<<10)|msg,*w))
    p=select.poll();p.register(fd,select.POLLIN)
    if not p.poll(1000): os.close(fd); return None
    d=os.read(fd,256); os.close(fd); n=len(d)//4
    return struct.unpack('<%dI'%n,d[:4*n])[1:]
def show(n,r): print(n,'no reply' if r is None else ('st %d '%struct.unpack('<i',struct.pack('<I',r[0]))[0]+' '.join('%x'%x for x in r[1:])),flush=True)
F='/sys/devices/system/cpu/cpufreq/policy%d/'
def rd(p,f): return open(F%p+f).read().strip()
def wr(p,f,v): open(F%p+f,'w').write(str(v))
def real(c):
    o=subprocess.run(['perf','stat','-x,','-C',str(c),'-e','cycles','--','taskset','-c',str(c),'timeout','0.5','sh','-c','while :; do :; done'],capture_output=True,text=True).stderr
    return round(int([l for l in o.splitlines() if 'cycles' in l][0].split(',')[0])/5e5)

def m(tag,p,cpu): time.sleep(.25); print('%-34s fw %7s real %d'%(tag,rd(p,'cpuinfo_cur_freq'),real(cpu)),flush=True)
def st(r): return 'none' if r is None else struct.unpack('<i',struct.pack('<I',r[0]))[0]
KH={0:{1:902400,9:2073600,18:3417600},1:{1:902400,7:2208000,17:4032000}}
G={p:rd(p,'scaling_governor') for p in (0,6)}
try:
    for p in (0,6): wr(p,'scaling_governor','userspace')
    print('--- A: fast channel, after the earlier messages')
    for d,p in ((0,0),(1,6)):
        for lv,f in KH[d].items(): wr(p,'scaling_setspeed',f); m('dom%d fast level %d'%(d,lv),p,p)
    print('--- B: messages')
    for d,p in ((0,0),(1,6)):
        for lv in list(KH[d])+[1]: r=cmd(7,d,lv); m('dom%d message level %d st %s'%(d,lv,st(r)),p,p)
    print('--- C: fast channel once more')
    for d,p in ((0,0),(1,6)):
        for lv,f in KH[d].items(): wr(p,'scaling_setspeed',f); m('dom%d fast level %d'%(d,lv),p,p)
    print('--- D: both clusters low by message, then measure')
    cmd(7,0,1); cmd(7,1,1); m('dom0',0,0); m('dom1',6,6); m('dom1 cpu11',6,11)
finally:
    cmd(7,0,18); cmd(7,1,17)
    for p in (0,6): wr(p,'scaling_governor',G[p])
