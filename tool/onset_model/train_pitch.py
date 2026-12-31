#!/usr/bin/env python3
"""Experiment, not used by the app: one onset output per pitch. Stays at about the
same limit on strums as the wider model. Run with GUITARSET_DIR and WORK_DIR set:
  python3 tool/onset_model/train_pitch.py 8000
"""
import sys,glob,os,time,json,pickle,wave,numpy as np
sys.path.insert(1,os.path.dirname(os.path.abspath(__file__)))
import jax,jax.numpy as jnp,optax,train as T
LOW,PITCH=40,49           # MIDI 40..88
NB=144; F0=440*2**((LOW-69)/12)*2**(-2/12)   # 2 bins per semitone, starts 2 semitones low
CENT=F0*2**(np.arange(-1,NB+1)/24)
def bank(rate,size):
    f=np.fft.rfftfreq(size,1/rate); B=np.zeros((NB,len(f)),np.float32)
    for i in range(NB):
        lo,mid,hi=CENT[i],CENT[i+1],CENT[i+2]
        B[i]=np.maximum(0,np.minimum((f-lo)/(mid-lo),(hi-f)/(hi-mid)))
        if B[i].sum()<0.5:
            k=mid*size/rate; a=int(k); B[i]=0; B[i,a]=1-(k-a); B[i,a+1]=k-a
        else: B[i]/=max(1,B[i].sum())
    return B
def merged(o,w=0.030):
    out=[]
    for t in o:
        if not out or t-out[-1]>=w: out.append(t)
    return out
def load(path):
    with wave.open(path) as w:
        rate=w.getframerate(); x=np.frombuffer(w.readframes(w.getnframes()),np.int16)/32768
    x=T.app_filter(x,rate); hop=int(round(0.01*rate)); chans=[]
    for fs in (0.093,0.023):
        size=int(round(fs*rate)); n=(len(x)+hop)//hop
        xp=np.pad(x,(size//2,size)); fr=np.lib.stride_tricks.sliding_window_view(xp,size)[::hop][:n]
        win=np.hanning(size)
        mag=np.abs(np.fft.rfft(fr*win,axis=1)) if len(fr)<0 else np.concatenate([np.abs(np.fft.rfft(fr[i:i+500]*win,axis=1)).astype(np.float32) for i in range(0,len(fr),500)])
        chans.append((mag@bank(rate,size).T/(size/4)).astype(np.float32))
    n=min(map(len,chans)); e=np.stack([c[:n] for c in chans])
    j=json.load(open(path.replace('_mic.wav','.jams')))
    notes=[(nt['time'],int(round(nt['value']))) for a in j['annotations'] if a['namespace']=='note_midi' for nt in a['data']]
    y=np.zeros((n,PITCH),np.float32); h=hop/rate
    for t,m in notes:
        k=int(round(t/h)); p=m-LOW
        if 0<=p<PITCH:
            for d,v in ((0,1.0),(-1,0.6),(1,0.6),(2,0.3)):
                if 0<=k+d<n: y[k+d,p]=max(y[k+d,p],v)
    return e,y,np.array(sorted(t for t,_ in notes)),h
SHIFTS=(0,24,38,48,56,-24)
def net(P,e):                       # e: (B,2,F,NB) linear
    s=jnp.log1p(100*e)
    d=jnp.maximum(s-jnp.concatenate([s[:,:,:2],s[:,:,:-2]],2),0)
    h=jnp.concatenate([s,d],1)      # B,4,F,NB
    def shift(a,k):
        if k==0: return a
        z=jnp.zeros_like(a[...,:abs(k)])
        return jnp.concatenate([a[...,k:],z],-1) if k>0 else jnp.concatenate([z,a[...,:k]],-1)
    h=jnp.concatenate([shift(h,k) for k in SHIFTS],1)[...,:(PITCH+4)*2]
    def conv(h,w,b,dil=(1,1),stride=(1,1)):
        return jax.lax.conv_general_dilated(h,w,stride,"SAME",rhs_dilation=dil,dimension_numbers=("NCHW","OIHW","NCHW"))+b[:,None,None]
    h=jax.nn.relu(conv(h,*P['c1']))
    h=jax.nn.relu(conv(h,*P['c2'],dil=(2,1)))
    h=jax.nn.relu(conv(h,*P['c3'],stride=(1,2),dil=(4,1)))   # per semitone
    h=jax.nn.relu(conv(h,*P['c4'],dil=(1,1)))
    out=conv(h,*P['c5'])[:,0]       # B,F,semitones
    return out[...,2:2+PITCH]
def init(k):
    ks=jax.random.split(k,5); C=16
    def c(k,o,i,a,b): return [jax.random.normal(k,(o,i,a,b))*np.sqrt(2/(i*a*b)),jnp.zeros(o)]
    P={'c1':c(ks[0],C,4*len(SHIFTS),3,3),'c2':c(ks[1],C,C,3,5),'c3':c(ks[2],24,C,3,3),'c4':c(ks[3],24,24,3,5),'c5':c(ks[4],1,24,3,3)}
    P['c5'][1]=P['c5'][1]-4.0
    return P
def peaks(q,thr,w=1,gap=3):
    f=[]
    for i in range(len(q)):
        if q[i]>thr and q[i]==q[max(0,i-w):i+w+1].max() and (not f or i-f[-1]>=gap): f.append(i)
    return f
if __name__=='__main__':
    steps=int(sys.argv[1])
    C=os.environ['WORK_DIR']+'/pfeat.pkl'
    if os.path.exists(C): data=pickle.load(open(C,'rb'))
    else:
        data={os.path.basename(p):load(p) for p in sorted(glob.glob(os.environ['GUITARSET_DIR']+'/*_mic.wav')) if os.path.basename(p)[:2] in ('00','01','02')}
        pickle.dump(data,open(C,'wb'))
    names=sorted(data); val=sorted(set(names[::7])); tr=[n for n in names if n not in val]
    solo=[n for n in tr if '_solo_' in n]; comp=[n for n in tr if '_comp_' in n]
    print('data',len(tr),len(val),flush=True)
    P=init(jax.random.PRNGKey(0)); opt=optax.adamw(optax.cosine_onecycle_schedule(steps,6e-3),weight_decay=0.02); st=opt.init(P)
    def loss(P,e,y):
        l=optax.sigmoid_binary_cross_entropy(net(P,e),y); return jnp.mean(l*(1+4*y))
    @jax.jit
    def step(P,st,e,y):
        v,g=jax.value_and_grad(loss)(P,e,y); u,st=opt.update(g,st,P); return optax.apply_updates(P,u),st,v
    rng=np.random.default_rng(0); CROP,B=200,8; t0=time.time()
    ap=jax.jit(net)
    def evaluate():
        probs={}
        for n in val:
            e=data[n][0]; L=e.shape[1]; pad=(-L)%500
            ee=np.pad(e,((0,0),(0,pad),(0,0)))
            probs[n]=np.array(jax.nn.sigmoid(ap(P,jnp.array(ee[None]))))[0][:L]
        pickle.dump((jax.tree_util.tree_map(np.array,P),probs),open(os.environ['WORK_DIR']+'/pm.pkl','wb'))
        for thr in (0.3,0.45,0.6,0.75):
            out=[]
            for kind in ('comp','solo'):
                M=R=D=0
                for n in val:
                    if '_%s_'%kind not in n: continue
                    q=probs[n]; _,_,on,h=data[n]
                    ts=sorted(i for p in range(PITCH) for i in peaks(q[:,p],thr))
                    found=np.array(merged([i*h for i in ts],0.030)); ref=merged(on)
                    M+=T.match(ref,found); R+=len(ref); D+=len(found)
                out.append('%s F %.3f miss %.1f'%(kind,2*M/(R+D),100*(1-M/R)))
            print('RES',thr,*out,flush=True)
    for it in range(steps):
        es,ys=[],[]
        for b in range(B):
            pool=comp if rng.random()<0.65 else solo; n=pool[rng.integers(len(pool))]; e,y=data[n][0],data[n][1]
            a=rng.integers(0,e.shape[1]-CROP); x=e[:,a:a+CROP]; t=y[a:a+CROP].copy()
            sh=rng.integers(-3,4)          # semitones
            x=np.roll(x,2*sh,axis=2); t=np.roll(t,sh,axis=1)
            if sh>0: x[...,:2*sh]=0; t[:,:sh]=0
            elif sh<0: x[...,2*sh:]=0; t[:,sh:]=0
            x=x*10**rng.uniform(-1.2,0.5)+10**rng.uniform(-5.5,-3)*rng.exponential(1.0,x.shape)**0.5
            es.append(x); ys.append(t)
        P,st,v=step(P,st,jnp.array(np.stack(es),jnp.float32),jnp.array(np.stack(ys)))
        if it%100==0: print(it,float(v),int(time.time()-t0),flush=True)
        if it and (it%2000==0): evaluate()
    evaluate(); print('END',flush=True)
