import sys; sys.path.insert(0,'scripts')
from ovlib import *; import pandas as pd
d=Det(); s=pd.read_csv('inat/sets.csv'); R=[]
for i in range(0,len(s),16):
    b=[(p,cv2.imread(f'img/{p}.jpg')) for p in s.pid.iloc[i:i+16]]; b=[q for q in b if q[1] is not None]
    for (p,im),bs in zip(b,d([q[1] for q in b])):
        q=best(bs); h,w=im.shape[:2]; R.append((p,)+(tuple(round(float(v),4) for v in(q[0]/w,q[1]/h,q[2]/w,q[3]/h,q[4])) if q else (0,0,1,1,0)))
    if i%800==0: print(i,flush=True)
pd.DataFrame(R,columns=['pid','x0','y0','x1','y1','score']).to_csv('out/boxes.csv',index=False); print('finished')
