#!/usr/bin/env python3
"""Test an openly licensed image model on the same photos, splits and head as the Fishial test.

  python compare_backbone.py --photos photos.csv --boxes boxes.csv --img img --model timm:vit_small_patch14_dinov2.lvd142m --size 224 --out result.json
  python compare_backbone.py ... --model open_clip:hf-hub:imageomics/bioclip-2 --out result.json

Needs torch, timm, open_clip_torch, scikit-learn, scipy, pandas, pillow, and access to huggingface.co.
The number to beat is 0.627 top-1 on catalogue fish (Fishial features, same head).
"""
import argparse,json,warnings,numpy as np,pandas as pd,torch
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
from scipy.optimize import minimize_scalar
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import GroupKFold
from sklearn.metrics import roc_auc_score
warnings.filterwarnings('ignore')
a=argparse.ArgumentParser()
for k in('photos','boxes','img','model','out'): a.add_argument('--'+k,required=True)
a.add_argument('--size',type=int,default=224); a.add_argument('--limit',type=int,default=0); a.add_argument('--random-weights',action='store_true',help='smoke test only'); a.add_argument('--save-embeddings'); a.add_argument('--load-embeddings',help='npz with E and pid; skips the model'); a=a.parse_args()
torch.manual_seed(0); kind,name=a.model.split(':',1)
if kind=='timm':
    import timm; net=timm.create_model(name,pretrained=not a.random_weights,num_classes=0,img_size=a.size).eval(); mean,std=net.default_cfg['mean'],net.default_cfg['std']; f=net
else:
    import open_clip; net,_,pp=open_clip.create_model_and_transforms(name); net.eval(); f=net.encode_image; n=pp.transforms[-1]; mean,std=n.mean,n.std
dev='cuda' if torch.cuda.is_available() else 'cpu'; net.to(dev); mean=torch.tensor(mean).view(3,1,1); std=torch.tensor(std).view(3,1,1)
d=pd.read_csv(a.photos).merge(pd.read_csv(a.boxes),on='pid')
if a.limit: d=d.sample(a.limit,random_state=0)
def load(r):
    im=Image.open(f'{a.img}/{r.pid}.jpg').convert('RGB'); w,h=im.size; px,py=.03*(r.x1-r.x0),.03*(r.y1-r.y0)
    im=im.crop((int(max(0,r.x0-px)*w),int(max(0,r.y0-py)*h),int(min(1,r.x1+px)*w),int(min(1,r.y1+py)*h))); s=a.size/max(im.size); q=im.resize((max(1,round(im.width*s)),max(1,round(im.height*s))),Image.BICUBIC)
    c=Image.new('RGB',(a.size,a.size),(124,116,104)); c.paste(q,((a.size-q.width)//2,(a.size-q.height)//2)); return (torch.from_numpy(np.asarray(c).copy()).permute(2,0,1).float()/255-mean)/std
R=list(d.itertuples()); E=[]
if a.load_embeddings:
    z=np.load(a.load_embeddings); d=d[d.pid.isin(z['pid'])]; k={p:i for i,p in enumerate(z['pid'])}; E=[z['E'][[k[p] for p in d.pid]]]; R=[]
with ThreadPoolExecutor(8) as ex,torch.no_grad():
    for i in range(0,len(R),32): v=f(torch.stack(list(ex.map(load,R[i:i+32]))).to(dev)).float(); E.append((v/v.norm(dim=-1,keepdim=True)).cpu().numpy()); i%1600 or print(i,len(R),flush=True)
from threadpoolctl import threadpool_limits; torch.set_num_threads(1); threadpool_limits(1 if len(d)<3000 else 4) # torch and BLAS threads fight on small runs
E=np.concatenate(E); a.save_embeddings and np.savez(a.save_embeddings,E=E,pid=d.pid.values)
sp=np.array(d.sp.tolist(),dtype=object); fish=np.array([not s.startswith('__') for s in sp]); y=np.where(fish,sp,'__reject__').astype(object); tr=(d.set=='train').values; te=~tr; g=d.observer.values.astype(str)
X=E*10; cl=np.unique(y[tr].astype(str)).astype(object); ix={c:i for i,c in enumerate(cl)}; yi=np.array([ix[v] for v in y[tr]])
fit=lambda X,y,C: LogisticRegression(C=C,max_iter=400).fit(X,y)
def sm(x): e=np.exp(x-x.max(1,keepdims=True)); return e/e.sum(1,keepdims=True)
best=None
for C in(.03,.3,3):
    O=np.full((tr.sum(),len(cl)),-20.)
    for p,q in GroupKFold(4).split(X[tr],yi,g[tr]): h=fit(X[tr][p],yi[p],C); O[np.ix_(q,h.classes_)]=h.decision_function(X[tr][q])
    s=(O.argmax(1)==yi).mean(); print('C',C,'cv',round(s,3),flush=True)
    if best is None or s>best[0]: best=(s,C,O)
_,C,O=best; T=minimize_scalar(lambda t:-np.log(sm(O/t)[np.arange(len(yi)),yi]+1e-9).mean(),bounds=(.05,20),method='bounded').x
rj=ix['__reject__']; P=sm(O/T); P[:,rj]=0; p0=P.max(1); ok0=P.argmax(1)==yi; thr=next((t for t in np.arange(.05,1,.01) if (p0>=t).sum()>=30 and ok0[p0>=t].mean()>=.9),None)
P=sm(fit(X[tr],yi,C).decision_function(X[te])/T); P[:,rj]=0; o=np.argsort(-P,1)[:,:3]; t=sp[te]; F=fish[te]; t1=cl[o[:,0]]==t; t3=(cl[o]==t[:,None]).any(1); p=P.max(1)
r=dict(model=a.model,random_weights=a.random_weights,dim=int(E.shape[1]),C=C,temperature=float(T),test_fish=int(F.sum()),top1=float(t1[F].mean()),top3=float(t3[F].mean()))
for n in('__nonfish__','__otherfish__'):
    k=t==n
    if k.any(): r['auroc_vs_'+n.strip('_')]=float(roc_auc_score(np.r_[np.ones(F.sum()),np.zeros(k.sum())],np.r_[p[F],p[k]]))
if thr is not None:
    k=p>=thr; r['at_90']=dict(threshold=float(thr),answered=float(k[F].mean()),right_when_answered=float(t1[F&k].mean()),nonfish_named=float(k[t=='__nonfish__'].mean()),otherfish_named=float(k[t=='__otherfish__'].mean()))
json.dump(r,open(a.out,'w'),indent=1); print(json.dumps(r,indent=1))
