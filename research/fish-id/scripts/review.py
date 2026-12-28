import pandas as pd,cv2,numpy as np
d=pd.read_csv('cat/picks.csv');W=370;H=300;n=0
for i in range(0,len(d),30):
    c=np.full((6*H,5*W,3),255,np.uint8)
    for j,r in enumerate(d.iloc[i:i+30].itertuples()):
        im=cv2.imread(f'picks/{r.pid}.jpg'); y,x=j//5*H,j%5*W
        if im is None: continue
        h,w=im.shape[:2];q=min((W-6)/w,(H-24)/h);m=cv2.resize(im,(int(w*q),int(h*q)),interpolation=3);c[y+18:y+18+m.shape[0],x:x+m.shape[1]]=m
        cv2.putText(c,f'{i+j} {r.sp}',(x+2,y+13),0,.45,(0,0,200),1)
    cv2.imwrite(f'cat/rev{n:02d}.jpg',c,[1,85]);n+=1
print(n)
