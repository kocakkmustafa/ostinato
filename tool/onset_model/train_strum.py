#!/usr/bin/env python3
"""Trains the wider note-beginning model (strummed playing added). Same data and
player split as train.py, plus GuitarSet's `audio_mono-pickup_mix.zip` of the
same takes. Players 03-05 are never read.

Needs: numpy, scipy, jax[cpu], optax. Set GUITARSET_DIR, PICKUP_DIR and WORK_DIR
(all outside the repository), then, as committed weights were made:
  python3 tool/onset_model/train_strum.py steps=18000 comp=0.6 label=merged c1=24 \
    c2=48 h=96 wd=0.05 warp=0.2 drop=0.1 mix=0.1 side=0.35 extra=1
  python3 tool/onset_model/export_strum.py $WORK_DIR/model.pkl weights.bin 0.25
  python3 tool/onset_model/write_dart.py weights.bin <onset_model_weights.g.dart>
"""
import sys, glob, os, time, pickle, numpy as np
sys.path.insert(1, os.path.dirname(os.path.abspath(__file__)))
GS, MIX, WORK = (os.environ[k] for k in ('GUITARSET_DIR', 'PICKUP_DIR', 'WORK_DIR'))
import jax, jax.numpy as jnp, optax, train as T
def merged(o,w=0.030):
    out=[]
    for t in o:
        if not out or t-out[-1] >= w: out.append(t)
    return out
C=WORK+'/feat.pkl'
if os.path.exists(C): data=pickle.load(open(C,'rb'))
else:
    data={os.path.basename(p):T.load(p) for p in sorted(glob.glob(GS+'/*_mic.wav')) if os.path.basename(p)[:2] in ('00','01','02')}
    pickle.dump(data,open(C,'wb'))
names=sorted(data); val=names[2::6]+[]; val=sorted(set(names[::7])); tr=[n for n in names if n not in val]
cfg=dict(c1=16,c2=32,h=64,ctx=1,comp=0.25,steps=8000,label='cur',pw=1.0,wd=0.0,mix=0.0,warp=0.0,drop=0.0,res=1,side=0.5,extra=0)
for a in sys.argv[1:]:
    k,v=a.split('='); cfg[k]=type(cfg[k])(v)
def target(n):
    e,tg,on,hop=data[n]
    if cfg['label']=='cur': return tg
    y=np.zeros(len(e),np.float32)
    for s in merged(on, 0.030):
        k=int(round(s/hop))
        for d,v in ((0,1.0),(-1,cfg['side']),(1,cfg['side'])):
            if 0<=k+d<len(y): y[k+d]=max(y[k+d],v)
    return y
if cfg['res']==2:
    C2=WORK+'/feat23.pkl'
    if os.path.exists(C2): short=pickle.load(open(C2,'rb'))
    else:
        T.FRAME_S=0.023; short={n:T.load(GS+'/'+n)[0] for n in names}; T.FRAME_S=0.046
        pickle.dump(short,open(C2,'wb'))
    for n in names:
        e,tg,on,hop=data[n]; m=min(len(e),len(short[n])); data[n]=(np.concatenate([e[:m],short[n][:m]],1),tg[:m],on,hop)
Y={n:target(n) for n in names}
c1,c2,h_=cfg['c1'],cfg['c2'],cfg['h']
def conv(h,w,b,dil):
    return jax.nn.relu(jax.lax.conv_general_dilated(h,w,(1,1),"SAME",rhs_dilation=(dil,1),dimension_numbers=("NCHW","OIHW","NCHW"))+b[:,None,None])
def pool(h): return jax.lax.reduce_window(h,-jnp.inf,jax.lax.max,(1,1,1,3),(1,1,1,3),"VALID")
def net(p,energy,key=None):
    s=jnp.log1p(T.SCALE*energy); d=jnp.maximum(s-jnp.concatenate([s[:,:1],s[:,:-1]],1),0)
    h=jnp.stack([s,d],1) if cfg['res']==1 else jnp.stack([s[...,:48],d[...,:48],s[...,48:],d[...,48:]],1)
    h=pool(conv(h,p['w1'],p['b1'],1)); h=pool(conv(h,p['w2'],p['b2'],2))
    B,C_,F,K=h.shape; h=h.transpose(0,2,1,3).reshape(B,F,C_*K)
    h=jax.nn.relu(h@p['w3'].T+p['b3'])
    if key is not None and cfg['drop']>0:
        h=h*jax.random.bernoulli(key,1-cfg['drop'],h.shape)/(1-cfg['drop'])
    for i,dil in zip(range(cfg['ctx']),(4,8,16)):
        a=jax.lax.conv_general_dilated(h.transpose(0,2,1),p['w5_%d'%i],(1,),"SAME",rhs_dilation=(dil,),dimension_numbers=("NCH","OIH","NCH")).transpose(0,2,1)
        h=h+jax.nn.relu(a+p['b5_%d'%i])
    return (h@p['w4'].T+p['b4'])[...,0]
def init(key):
    ks=jax.random.split(key,8)
    he=lambda k,s,f: jax.random.normal(k,s)*np.sqrt(2/f)
    p={'w1':he(ks[0],(c1,2*cfg['res'],3,7),42*cfg['res']),'b1':jnp.zeros(c1),'w2':he(ks[1],(c2,c1,3,3),9*c1),'b2':jnp.zeros(c2),
       'w3':he(ks[2],(h_,c2*5),c2*5),'b3':jnp.zeros(h_),'w4':he(ks[3],(1,h_),h_),'b4':jnp.zeros(1)}
    for i in range(cfg['ctx']):
        p['w5_%d'%i]=he(ks[4+i],(h_,h_,3),3*h_)*0.5; p['b5_%d'%i]=jnp.zeros(h_)
    return p
if cfg['extra']:
    for n in list(tr):
        p=MIX+'/'+n.replace('_mic.wav','_mix.wav')
        link=WORK+'/'+n.replace('_mic.wav','_mixx_mic.wav')
        if not os.path.exists(link): os.symlink(p,link); os.symlink(GS+'/'+n.replace('_mic.wav','.jams'),link.replace('_mic.wav','.jams'))
        k=os.path.basename(link); data[k]=T.load(link); Y[k]=target(k); tr.append(k)
solo=[n for n in tr if '_solo_' in n]; comp=[n for n in tr if '_comp_' in n]
params=init(jax.random.PRNGKey(0))
opt=optax.adamw(optax.cosine_onecycle_schedule(cfg['steps'],4e-3),weight_decay=cfg['wd']); state=opt.init(params)
def loss(p,x,y,k):
    l=optax.sigmoid_binary_cross_entropy(net(p,x,k),y)
    return jnp.mean(l*(1+(cfg['pw']-1)*y))
@jax.jit
def step(p,st,x,y,k):
    v,g=jax.value_and_grad(loss)(p,x,y,k); u,st=opt.update(g,st,p); return optax.apply_updates(p,u),st,v
rng=np.random.default_rng(0); start=time.time(); CROP,BATCH,BANDS=300,16,48*cfg['res']
for it in range(cfg['steps']):
    xs,ys=[],[]
    for b in range(BATCH):
        pool_=comp if rng.random()<cfg['comp'] else solo
        n=pool_[rng.integers(len(pool_))]; energy=data[n][0]; tg=Y[n]
        rate_=1.0 if cfg['warp']==0 else 2**rng.uniform(-cfg['warp'],cfg['warp'])
        L=int(np.ceil(CROP*rate_))+1
        a=rng.integers(0,len(energy)-L); seg=energy[a:a+L]; sy=tg[a:a+L]
        if cfg['warp']>0:
            at=np.arange(CROP)*rate_; i0=at.astype(int); fr=(at-i0)[:,None].astype(np.float32)
            seg=seg[i0]*(1-fr)+seg[i0+1]*fr
            sy_=np.zeros(CROP,np.float32)
            for k in np.nonzero(sy>0)[0]:
                t=int(round(k/rate_))
                if t<CROP: sy_[t]=max(sy_[t],sy[k])
            sy=sy_
        else: seg=seg[:CROP]; sy=sy[:CROP]
        if rng.random()<cfg['mix']:
            n2=tr[rng.integers(len(tr))]; e2=data[n2][0]; a2=rng.integers(0,len(e2)-CROP); g2=10**rng.uniform(-0.5,0.0)
            seg=seg+g2*e2[a2:a2+CROP]; sy=np.maximum(sy,Y[n2][a2:a2+CROP])
        gain=10**rng.uniform(-1.2,0.5); floor=10**rng.uniform(-5.5,-2.5)
        noise=floor*rng.exponential(1.0,(CROP,BANDS))**0.5; tilt=10**(rng.uniform(-0.3,0.3)*np.tile(np.linspace(-1,1,48),cfg['res']))
        crop=seg; shift=rng.integers(-3,4)
        if shift:
            crop=np.concatenate([np.roll(crop[:,i:i+48],shift,axis=1) for i in range(0,BANDS,48)],1)
            for i in range(0,BANDS,48): crop[:,i:i+48][:,slice(0,shift) if shift>0 else slice(shift,None)]=0
        x=crop*gain*tilt+noise; y=sy.copy()
        if rng.random()<0.25:
            length=rng.integers(50,200); s=rng.integers(0,CROP-length); level=10**rng.uniform(-5.0,-2.0)
            x[s:s+length]=level*rng.exponential(1.0,(length,BANDS))**0.5
            before=max(0,s-rng.integers(20,60)) if rng.random()<0.5 else s
            x[before:s]=0; y[before:s+length]=0
        xs.append(x); ys.append(y)
    params,state,v=step(params,state,jnp.array(np.stack(xs),jnp.float32),jnp.array(np.stack(ys)),jax.random.PRNGKey(it+1))
    if it%500==0: print(it,float(v),int(time.time()-start),flush=True)
pickle.dump((cfg,jax.tree_util.tree_map(np.array,params)),open(WORK+'/model.pkl','wb'))
ap=jax.jit(net)
def peaks(q,thr,gap,w):
    found=[]
    for i in range(len(q)):
        if q[i]>thr and q[i]==q[max(0,i-w):i+w+1].max() and (not found or i-found[-1]>=gap): found.append(i)
    return found
probs={n:np.array(jax.nn.sigmoid(ap(params,jnp.array(data[n][0][None])))[0]) for n in names}
for part,sel in (('val',val),('train',tr)):
  for gap,w in ((3,2),(3,1),(2,1)):
    for thr in (0.15,0.2,0.25,0.3,0.35,0.4,0.45):
        out=[]
        for kind in ('comp','solo'):
            M=R=D=0
            for n in sel:
                if '_%s_'%kind not in n: continue
                _,_,o,hop=data[n]; ref=merged(o); f=np.array(peaks(probs[n],thr,gap,w))*hop
                M+=T.match(ref,f); R+=len(ref); D+=len(f)
            out.append('%s F %.3f miss %.1f'%(kind,2*M/(R+D),100*(1-M/R)))
        print('RES',part,gap,w,thr,*out,flush=True)
