import sys; sys.path.insert(0,'scripts')
from ovlib import *; import pandas as pd
d=Det(); cl=C.compile_model('fishial/cls.xml','CPU',{'PERFORMANCE_HINT':'LATENCY','INFERENCE_PRECISION_HINT':sys.argv[1] if len(sys.argv)>1 else 'f32'})
s=pd.read_csv('inat/sets.csv').sort_values('set',kind='stable'); rows=[];E=[];L=[]
def save(): pd.DataFrame(rows).to_pickle('emb/meta.pkl'); np.savez('emb/emb.npz',E=np.concatenate(E),L=np.concatenate(L))
for i in range(0,len(s) if len(sys.argv)<3 else int(sys.argv[2]),16):
    b=[(r,cv2.imread(f'img/{r.pid}.jpg')) for r in s.iloc[i:i+16].itertuples()]; b=[q for q in b if q[1] is not None]; X=[]
    for (r,im),bs in zip(b,d([q[1] for q in b])):
        rgb=im[:,:,::-1]; q=best(bs); m=dict(pid=r.pid,sp=r.sp,set=r.set,det=max([z[4] for z in bs],default=0.),ndet=sum(z[4]>=.25 for z in bs),area=float((q[2]-q[0])*(q[3]-q[1])/(im.shape[0]*im.shape[1])) if q else 0.)
        rows.append(dict(m,view='crop')); X.append(pad(crop(rgb,q) if q else rgb))
        if r.set=='test': rows.append(dict(m,view='whole')); X.append(pad(rgb))
    o=cl(np.stack(X)); E.append(o[0].copy()); L.append(o[1].astype('f2'))
    if i%160==0: print(i,len(s),flush=True)
    if i%1600==1584: save()
save(); print('finished')
