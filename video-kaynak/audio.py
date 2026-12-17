import numpy as np, wave
sr=44100; D=28.0; n=int(sr*D); t=np.arange(n)/sr
rng=np.random.default_rng(3)
out=np.zeros((n,2))
def lp(x,a):  # one-pole lowpass
    y=np.empty_like(x); s=0.0
    a=np.broadcast_to(np.asarray(a,float),x.shape)
    for i in range(len(x)): s+=a[i]*(x[i]-s); y[i]=s
    return y
def env_at(start,dur,att=0.01,rel=None):
    e=np.zeros(n); i0=int(start*sr); i1=min(n,int((start+dur)*sr)); k=np.arange(i1-i0)/sr
    rel=rel or dur*0.8; e[i0:i1]=np.minimum(1,k/att)*np.exp(-np.maximum(0,k-att)/(rel/4)); return e
# pad: chords every 3.5s
f=lambda m:440*2**((m-69)/12)
prog=[[57,60,64],[53,57,60],[48,52,55,60],[55,59,62],[57,60,64],[53,57,60],[48,52,55],[55,59,62,67]]
pad=np.zeros(n)
for ci,ch in enumerate(prog):
    s=ci*3.5; i0=int(s*sr); i1=min(n,int((s+3.6)*sr)); k=np.arange(i1-i0)/sr
    e=np.minimum(1,k/0.4)*np.minimum(1,(3.6-k)/0.5)
    for m in ch:
        for h,a in [(1,1),(2,.35),(3,.12)]:
            pad[i0:i1]+=a*e*np.sin(2*np.pi*f(m)*h*k*(1+0.002*np.sin(k*3)))
pad*=0.05
# plucky arp 8ths at 120bpm from t=3.5
arp=np.zeros(n); step=0.25
for j in range(int((D-3.6)/step)):
    s=3.5+j*step; ch=prog[int(s//3.5)%len(prog)]; m=ch[j%len(ch)]+12
    i0=int(s*sr); L=int(0.22*sr); k=np.arange(min(L,n-i0))/sr
    arp[i0:i0+len(k)]+=np.sin(2*np.pi*f(m)*k)*np.exp(-k*14)*0.06
# kick on beats
kick=np.zeros(n)
for j in range(int((D-3.5)/0.5)):
    s=3.5+j*0.5
    if s>25.2: break
    i0=int(s*sr); k=np.arange(int(0.25*sr))/sr; k=k[:n-i0]
    kick[i0:i0+len(k)]+=np.sin(2*np.pi*(50+90*np.exp(-k*30))*k)*np.exp(-k*12)*0.35
# whooshes
noise=rng.standard_normal(n)
wh=np.zeros(n)
for s,amp,dur in [(3.3,1.0,2.0),(6.0,.6,.9),(9.4,.6,.9),(12.6,.6,.9),(15.8,.6,1.0),(19.6,.7,1.0),(23.3,.9,1.8)]:
    i0=int(s*sr); L=int(dur*sr); k=np.arange(L)/L
    e=np.sin(np.pi*k)**2*amp
    seg=noise[i0:i0+L]*e
    wh[i0:i0+L]+=lp(seg,0.08+0.25*np.sin(np.pi*k))*0.9
# pops at labels
pop=np.zeros(n)
for s in [0.3,6.3,9.9,13.1,16.3,20.2,25.0]:
    i0=int(s*sr); k=np.arange(int(0.12*sr))/sr
    pop[i0:i0+len(k)]+=np.sin(2*np.pi*(900-400*k/0.12)*k)*np.exp(-k*40)*0.25
# street ambience 0-5
amb=lp(noise*0.5,0.02)*np.clip(1-(t-4)/1.5,0,1)*0.6
# water 16-19.5
wat=lp(rng.standard_normal(n),0.3)*np.clip(np.minimum((t-15.8)/0.6,(19.8-t)/0.6),0,1)*0.06
# metro rumble 19.5-24
rum=lp(lp(rng.standard_normal(n),0.01),0.05)*np.clip(np.minimum((t-19.4)/3.5,(24.5-t)/0.8),0,1)*6
rum+=np.sin(2*np.pi*42*t)*np.clip(np.minimum((t-19.4)/3.5,(24.5-t)/0.8),0,1)*0.15
# final hit
hit=np.zeros(n); i0=int(25.0*sr); k=np.arange(n-i0)/sr
for m in [45,57,64,69,72]: hit[i0:]+=np.sin(2*np.pi*f(m)*k)*np.exp(-k*0.9)*0.07
mono=pad+arp+kick+wh+pop+amb+wat+rum+hit
fade=np.clip((D-t)/1.2,0,1); mono*=fade
out[:,0]=mono+0.02*np.roll(arp,800); out[:,1]=mono+0.02*np.roll(arp,1400)
out/=np.max(np.abs(out))*1.12
w=wave.open('/tmp/claude-0/s/203402767002/scratchpad/audio.wav','wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(sr)
w.writeframes((out*32767).astype(np.int16).tobytes()); w.close(); print('ok')
