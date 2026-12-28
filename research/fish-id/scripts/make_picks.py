"""picks.csv (chosen by eye) -> resized JPEGs + picks.json with per-image credit."""
import pandas as pd,cv2,json,os,sys
OUT=sys.argv[1]; os.makedirs(OUT+'/images',exist_ok=True)
d=pd.read_csv('cat/picks.csv')
DROP=[13,28,60,90,92,113,126,194,196,225,237,239,262,267,270,302,315,365,381,429,430,443,447,453,455,463,475,479]
FIRST=[426,457,480,383,437]                       # best view, shown first
d['o']=d.k; d.loc[FIRST,'o']=-1; d=d.drop(index=DROP).sort_values(['sp','o'],kind='stable')
cn={l.split(';')[0]:l.split(';')[1] for l in open('cat/list.txt')}
U={'CC0':('CC0-1.0','https://creativecommons.org/publicdomain/zero/1.0/'),'CC-BY':('CC-BY-4.0','https://creativecommons.org/licenses/by/4.0/')}
P={};tot=0
for sp,g in d.groupby('sp',sort=False):
    P[sp]=[]
    for j,r in enumerate(g.itertuples()):
        im=cv2.imread(f'picks/{r.pid}.jpg'); h,w=im.shape[:2]; q=min(1,1000/max(h,w)); im=cv2.resize(im,(round(w*q),round(h*q)),interpolation=cv2.INTER_AREA)
        f=f"images/{sp.lower().replace(' ','-')}-{r.pid}.jpg"; cv2.imwrite(f'{OUT}/{f}',im,[cv2.IMWRITE_JPEG_QUALITY,78,cv2.IMWRITE_JPEG_OPTIMIZE,1,cv2.IMWRITE_JPEG_PROGRESSIVE,1]); tot+=os.path.getsize(f'{OUT}/{f}')
        nm=r.name if isinstance(r.name,str) and r.name.strip() else r.login; l,u=U[r.lic]
        P[sp].append(dict(file=f,caption=cn[sp],creator=f'{nm} (iNaturalist: {r.login})' if nm!=r.login else f'{r.login} (iNaturalist)',licence=l,licenceURL=u,sourceURL=f'https://www.inaturalist.org/photos/{r.pid}',modifications='Resized and re-encoded; embedded metadata removed',isPrimary=j==0))
json.dump(P,open('cat/picks.json','w'),ensure_ascii=False); print(len(P),'species',sum(map(len,P.values())),'images',tot/1e6,'MB'); print('none:',[s for s in cn if s not in P])
