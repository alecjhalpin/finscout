"""Head, look-alikes, rejection and calibration on held-out photos, same head and splits as evaluate.py.
python fit_eval.py NAME emb.npz[,emb2.npz...]"""
import sys,json,numpy as np,pandas as pd,warnings; warnings.filterwarnings('ignore')
from joblib import Parallel,delayed
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import GroupKFold
from sklearn.metrics import roc_auc_score
from scipy.optimize import minimize_scalar
name=sys.argv[1]; Z=[np.load(f,allow_pickle=True) for f in sys.argv[2].split(',')]; Cs=[float(c) for c in (sys.argv[3] if len(sys.argv)>3 else '.03,.3,3').split(',')]
S=pd.read_csv('cat/evaluation_photos.csv').drop_duplicates('pid').set_index('pid'); B=pd.read_csv('cat/boxes.csv').set_index('pid')
pid,view=Z[0]['pid'],Z[0]['view']; assert all((z['pid']==pid).all() for z in Z); E=np.concatenate([z['E'] for z in Z],1)/np.sqrt(len(Z))
sp=S.loc[pid,'sp'].astype(str).values.astype(object); st=S.loc[pid,'set'].values; ob=S.loc[pid,'observer'].astype(str).values
la,lo=S.loc[pid,'lat'].values,S.loc[pid,'lon'].values; ga=(la>30.3)&(la<35.1)&(lo>-85.7)&(lo<-80.7)
b=B.loc[pid]; area=((b.x1-b.x0)*(b.y1-b.y0)).values; det=b.score.values>=.25
REJ=['__nonfish__','__otherfish__']; fish=~np.isin(sp,REJ); y=np.where(fish,sp,'__reject__').astype(object); X=(E*10).astype('f4')
tr=st=='train'; te=(st=='test')&(view=='crop'); tw=(st=='test')&(view=='whole'); cl=np.unique(y[tr].astype(str)).astype(object); ix={c:i for i,c in enumerate(cl)}; yi=np.array([ix[v] for v in y[tr]]); ri=ix['__reject__']
def sm(x): e=np.exp(x-x.max(1,keepdims=True)); return e/e.sum(1,keepdims=True)
def fit(X,y,C): return LogisticRegression(C=C,max_iter=400).fit(X,y)
XT=X[tr]; F=list(GroupKFold(4).split(XT,yi,ob[tr]))
def one(C,a,q): 
    from threadpoolctl import threadpool_limits
    with threadpool_limits(1): h=fit(XT[a],yi[a],C); return h.classes_,h.decision_function(XT[q])
import os
J=[(C,k) for C in Cs for k in range(4)]; out=Parallel(int(os.environ.get('NJ',4)))(delayed(one)(C,*F[k]) for C,k in J); O={C:np.full((len(yi),len(cl)),-20.) for C in Cs}
for (C,k),(c,v) in zip(J,out): O[C][np.ix_(F[k][1],c)]=v
cv={C:float((o.argmax(1)==yi).mean()) for C,o in O.items()}; C=max(cv,key=cv.get); O=O[C]; print('cv',cv,flush=True)
T=minimize_scalar(lambda t:-np.log(sm(O/t)[np.arange(len(yi)),yi]+1e-9).mean(),bounds=(.05,20),method='bounded').x
def dec(P): P=P.copy(); P[:,ri]=0; return P,P.argmax(1),P.max(1)
_,n0,p0=dec(sm(O/T)); ok0=n0==yi; TH={}
for g in(.8,.9,.95): TH[g]=next((round(float(t),2) for t in np.arange(.05,1,.01) if (p0>=t).sum()>=30 and ok0[p0>=t].mean()>=g),None)
h=fit(XT,yi,C); rng=np.random.default_rng(0)
def ci(ok,g): u,i=np.unique(g,return_inverse=True); s=np.bincount(i,ok.astype(float)); n=np.bincount(i); q=rng.integers(0,len(u),(1000,len(u))); return [round(float(v),3) for v in np.percentile(s[q].sum(1)/n[q].sum(1),[2.5,97.5])]
def ece(p,ok): k=np.minimum((p*10).astype(int),9); return float(sum(abs(ok[k==i].mean()-p[k==i].mean())*(k==i).mean() for i in range(10) if (k==i).any()))
G={'Black basses':['Micropterus'],'Sunfishes':['Lepomis'],'Catfishes and bullheads':['Ameiurus','Ictalurus','Pylodictis'],'Pickerels and pikes':['Esox'],'Gars':['Lepisosteus'],'Temperate basses':['Morone '],'Requiem sharks':['Carcharhinus','Rhizoprionodon','Negaprion','Prionace','Galeocerdo'],'Snappers':['Lutjanus','Rhomboplites'],'Stingrays':['Hypanus'],'Kingfishes (whiting)':['Menticirrhus'],'Red and black drum':['Sciaenops','Pogonias'],'Flounders':['Paralichthys'],'Seatrouts':['Cynoscion'],'Hammerheads':['Sphyrna'],'Sturgeons':['Acipenser'],'King, Spanish and cero mackerel':['Scomberomorus']}
R=dict(name=name,C=C,cv=cv,T=float(T),thresholds={str(k):v for k,v in TH.items()})
def rep(k):
    L=h.decision_function(X[k])/T; P,n,p=dec(sm(L)); t=sp[k]; f=fish[k]; nm=cl[n]; ok=nm==t; o=np.argsort(-P,1)[:,:3]; t3=(cl[o]==t[:,None]).any(1); g=ob[k]
    r=dict(n=int(f.sum()),top1=round(float(ok[f].mean()),3),top1_ci=ci(ok[f],g[f]),top3=round(float(t3[f].mean()),3),top3_ci=ci(t3[f],g[f]),mean_species=round(float(pd.Series(ok[f]).groupby(t[f]).mean().mean()),3),ece=round(ece(p[f],ok[f]),3),ece_all_photos=round(ece(p,ok),3))
    q=f&(area[k]>=.1)&det[k]; r['clear']=dict(n=int(q.sum()),top1=round(float(ok[q].mean()),3),top3=round(float(t3[q].mean()),3)); q=f&ga[k]; r['georgia']=dict(n=int(q.sum()),top1=round(float(ok[q].mean()),3),ci=ci(ok[q],g[q]))
    for z in REJ: r['auroc_'+z.strip('_')]=round(float(roc_auc_score(np.r_[np.ones(f.sum()),np.zeros((t==z).sum())],np.r_[p[f],p[t==z]])),3)
    for gname,th in TH.items():
        if th is None: continue
        a=p>=th; r[f'at_{gname}']=dict(thr=th,answered=round(float(a[f].mean()),3),right=round(float(ok[a&f].mean()),3),right_ci=ci(ok[a&f],g[a&f]),right_all_photos=round(float(ok[a].mean()),3),nonfish=round(float(a[t=='__nonfish__'].mean()),4),otherfish=round(float(a[t=='__otherfish__'].mean()),4))
    r['groups']={}
    for gn,pre in G.items():
        q=f&np.array([any(x.startswith(z) for z in pre) for x in t]); a=q&(p>=(TH[.9] or 1)); r['groups'][gn]=dict(n=int(q.sum()),top1=round(float(ok[q].mean()),2),answered=int(a.sum()),right_when_answered=round(float(ok[a].mean()),2) if a.any() else None)
    return r,dict(pid=pid[k],sp=t,pred=nm,p=p,ok=ok,t3=t3)
R['crop'],D=rep(te); R['whole'],_=rep(tw)
json.dump(R,open(f'out/r_{name}.json','w'),indent=1); pd.DataFrame(D).to_csv(f'out/pred_{name}.csv',index=False); np.savez(f'out/head_{name}.npz',coef=h.coef_,intercept=h.intercept_,classes=cl.astype(str),T=T)
print(json.dumps({k:v for k,v in R['crop'].items() if k!='groups'})); print('whole',R['whole']['top1'],R['whole']['top3'])
