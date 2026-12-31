#!/usr/bin/env python3
"""Model of train_strum.py to float16 bytes: <model.pkl> <out.bin> <threshold>."""
import sys,pickle,struct,numpy as np
cfg,p=pickle.load(open(sys.argv[1],'rb'))
p={k.replace('_0',''):v for k,v in p.items()}
with open(sys.argv[2],'wb') as f:
    f.write(b'ONS3'+struct.pack('<f',float(sys.argv[3])))
    for k in ("w1","b1","w2","b2","w3","b3","w5","b5","w4","b4"):
        f.write(np.asarray(p[k]).astype('<f2').tobytes())
