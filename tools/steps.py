import numpy as np, posekit as K, build as B, sys
from clips import C
for n,c in C.items():
    if n.endswith('_l') and n[:-2]+'_r' in C and n!='wrun_l': continue
    fr=B.times(n,30); f=30; W=[B.at(n,k)[0] for k in fr]; out={}
    for i in range(1,len(W)):
        a=np.degrees(2*np.arccos(np.clip(np.abs((W[i]*W[i-1]).sum(1)),0,1)))
        for j in np.where(a>55)[0]:
            nm=K.NAMES[j].replace('SKEL_','')
            if 'Finger' in nm or nm in('L_Hand','R_Hand','L_Foot','R_Foot') and False: continue
            d=np.degrees(np.arccos(np.clip(K.rot(W[i][j],K.X)@K.rot(W[i-1][j],K.X),-1,1)))
            out.setdefault(nm,[]).append('%.2f:%d/%d'%(i/f,a[j],d))
    if out: print(n,{k:v[:4] for k,v in out.items()})
