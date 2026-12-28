"""Metrics from saved logits (fuse.py). python report.py crop whole both"""
import sys,json,numpy as np,pandas as pd,warnings; warnings.filterwarnings('ignore')
from sklearn.metrics import roc_auc_score
S=pd.read_csv('cat/evaluation_photos.csv').drop_duplicates('pid').set_index('pid'); B=pd.read_csv('cat/boxes.csv').set_index('pid')
G=dict(eval(open('scripts/fit_eval.py').read().split("\nG=",1)[1].split("\n",1)[0]))
def sm(x): e=np.exp(x-x.max(1,keepdims=True)); return e/e.sum(1,keepdims=True)
def ci(ok,g): rng=np.random.default_rng(0); u,i=np.unique(g,return_inverse=True); s=np.bincount(i,ok.astype(float)); n=np.bincount(i); q=rng.integers(0,len(u),(1000,len(u))); return [round(float(v),3) for v in np.percentile(s[q].sum(1)/n[q].sum(1),[2.5,97.5])]
def ece(p,ok): k=np.minimum((p*10).astype(int),9); return round(float(sum(abs(ok[k==i].mean()-p[k==i].mean())*(k==i).mean() for i in range(10) if (k==i).any())),3)
out={}
for v in sys.argv[1:]:
    z=np.load(f'out/logits_{v}.npz',allow_pickle=True); cl=np.array([str(c) for c in z['cl']],dtype=object); y=np.array([str(c) for c in z['y']],dtype=object); pid=z['pid']; ri=list(cl).index('__reject__'); P=sm(z['test']); P[:,ri]=0; Q=sm(z['oof']); Q[:,ri]=0
    n=cl[P.argmax(1)]; p=P.max(1); ok=n==y; t3=(cl[np.argsort(-P,1)[:,:3]]==y[:,None]).any(1); g=np.array([str(x) for x in S.loc[pid,'observer']]); f=np.array([not s.startswith('__') for s in y]); b=B.loc[pid]; big=(((b.x1-b.x0)*(b.y1-b.y0)).values>=.1)&(b.score.values>=.25)
    la,lo=S.loc[pid,'lat'].values,S.loc[pid,'lon'].values; ga=(la>30.3)&(la<35.1)&(lo>-85.7)&(lo<-80.7)
    p0=Q.max(1); o0=Q.argmax(1)==z['yo']; TH={x:next((round(float(t),2) for t in np.arange(.05,1,.01) if (p0>=t).sum()>=30 and o0[p0>=t].mean()>=x),None) for x in(.8,.9,.95)}
    r=dict(n=int(f.sum()),top1=round(float(ok[f].mean()),3),top1_ci=ci(ok[f],g[f]),top3=round(float(t3[f].mean()),3),top3_ci=ci(t3[f],g[f]),mean_species=round(float(pd.Series(ok[f]).groupby(y[f]).mean().mean()),3),ece=ece(p[f],ok[f]),clear=dict(n=int((f&big).sum()),top1=round(float(ok[f&big].mean()),3),top3=round(float(t3[f&big].mean()),3)),georgia=dict(n=int((f&ga).sum()),top1=round(float(ok[f&ga].mean()),3),ci=ci(ok[f&ga],g[f&ga])))
    for k in('__nonfish__','__otherfish__'): r['auroc'+k]=round(float(roc_auc_score(np.r_[np.ones(f.sum()),np.zeros((y==k).sum())],np.r_[p[f],p[y==k]])),3)
    for x,t in TH.items():
        if t is None: continue
        a=p>=t; r[f'at_{x}']=dict(thr=t,answered=round(float(a[f].mean()),3),right=round(float(ok[a&f].mean()),3),right_ci=ci(ok[a&f],g[a&f]),right_all_photos=round(float(ok[a].mean()),3),nonfish=round(float(a[y=='__nonfish__'].mean()),4),otherfish=round(float(a[y=='__otherfish__'].mean()),4))
    r['groups']={}
    for gn,pre in G.items():
        q=f&np.array([any(s.startswith(k) for k in pre) for s in y]); a=q&(p>=TH[.9]); r['groups'][gn]=dict(n=int(q.sum()),top1=round(float(ok[q].mean()),2),answered=int(a.sum()),right=round(float(ok[a].mean()),2) if a.any() else None)
    out[v]=r; pd.DataFrame(dict(pid=pid,species=y,guess=n,p=p.round(4),ok=ok,within3=t3)).to_csv(f'out/pred_bc2_{v}.csv',index=False)
    print(v,json.dumps({k:x for k,x in r.items() if k!='groups'})); print('  ',{k:tuple(x.values()) for k,x in r['groups'].items()})
    w=pd.DataFrame(dict(y=y,n=n,p=p))[f&~ok].sort_values('p',ascending=False).head(8); print(w.to_string())
json.dump(out,open('out/bc2_report.json','w'),indent=1)
