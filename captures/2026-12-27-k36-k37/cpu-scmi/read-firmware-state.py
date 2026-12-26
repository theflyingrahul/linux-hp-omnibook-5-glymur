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
show('version',cmd(0)); show('attrs',cmd(1))
for d in (0,1):
    show('dom%d attributes'%d,cmd(3,d)); show('dom%d limits'%d,cmd(6,d)); show('dom%d level'%d,cmd(8,d))
    for m in (7,8): show('dom%d fastchannel msg%d'%(d,m),cmd(0xb,d,m))
    r=cmd(4,d,0); show('dom%d levels'%d,r)
for d,p,cpu in ((0,0,0),(1,6,6)):
    g=rd(p,'scaling_governor')
    try:
        wr(p,'scaling_governor','userspace')
        for f in (902400,rd(p,'scaling_max_freq')):
            wr(p,'scaling_setspeed',f); time.sleep(.3)
            print('dom',d,'asked',f,'firmware read',rd(p,'cpuinfo_cur_freq'),'real MHz',real(cpu)); show('  level by message',cmd(8,d)); show('  limits',cmd(6,d))
    finally: wr(p,'scaling_governor',g)
