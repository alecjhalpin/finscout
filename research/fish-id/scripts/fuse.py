"""BioCLIP 2: which view (crop, whole, both) and how much of the species-name text score to add. Chosen on training folds only, then tested once.
Writes emb-like predictions for the chosen variant and reports all variants."""
import re,sys,json,numpy as np,pandas as pd,warnings; warnings.filterwarnings('ignore')
src=open('scripts/fit_eval.py').read(); head,rest=src.split("name=sys.argv[1];",1)
exec(head)
from joblib import Parallel,delayed
z=np.load('emb2/bioclip2.npz',allow_pickle=True); w=np.load('emb2/bioclip2_trw.npz',allow_pickle=True); t=np.load('emb2/bc2_text.npz',allow_pickle=True); TX,TN=t['T'],t['names'].astype(str)
S=pd.read_csv('cat/evaluation_photos.csv').drop_duplicates('pid').set_index('pid')
c=z['view']=='crop'; pid=z['pid'][c]; Ec=z['E'][c]; W=dict(zip(z['pid'][~c],z['E'][~c]))|dict(zip(w['pid'],w['E'])); Ew=np.stack([W[p] for p in pid])
V={'crop':[Ec],'whole':[Ew],'both':[Ec,Ew]}; sp=np.array([str(x) for x in S.loc[pid,'sp']],dtype=object); st=np.array(list(S.loc[pid,'set']),dtype=object); ob=np.array([str(x) for x in S.loc[pid,'observer']],dtype=object)
REJ=['__nonfish__','__otherfish__']; fish=~np.isin(sp,REJ); y=np.where(fish,sp,'__reject__').astype(object); tr=st=='train'; te=~tr
cl=np.array(sorted(set(y[tr])),dtype=object); ix={k:i for i,k in enumerate(cl)}; yi=np.array([ix[v] for v in y[tr]]); ri=ix['__reject__']
TM=np.stack([TX[list(TN).index(k)] if k in set(map(str,TN)) else np.zeros(TX.shape[1]) for k in cl]).astype('f4')
def sm(x): e=np.exp(x-x.max(1,keepdims=True)); return e/e.sum(1,keepdims=True)
F=list(GroupKFold(4).split(yi,yi,ob[tr])); X={k:(np.concatenate(v,1)/np.sqrt(len(v))*10).astype('f4') for k,v in V.items()}; Z={k:(sum(v)/len(v)@TM.T) for k,v in V.items()}
for k in Z: s=Z[k]; s=s-np.delete(s,ri,1).mean(1,keepdims=True); s[:,ri]=0; Z[k]=s
def one(v,C,k):
    from threadpoolctl import threadpool_limits
    a,q=F[k]
    with threadpool_limits(1): h=LogisticRegression(C=C,max_iter=400).fit(X[v][tr][a],yi[a]); return h.classes_,h.decision_function(X[v][tr][q])
J=[(v,C,k) for v in V for C in(.1,.3,1) for k in range(4)]; out=Parallel(4)(delayed(one)(*j) for j in J); O={}
for (v,C,k),(cs,d) in zip(J,out): O.setdefault((v,C),np.full((len(yi),len(cl)),-20.))[np.ix_(F[k][1],cs)]=d
R=[]
for (v,C),o in O.items():
    for a in(0,10,20,40):
        L=o+a*Z[v][tr]; T=minimize_scalar(lambda t:-np.log(sm(L/t)[np.arange(len(yi)),yi]+1e-9).mean(),bounds=(.05,20),method='bounded'); R.append(dict(view=v,C=C,text=a,cv_top1=round(float((L.argmax(1)==yi).mean()),4),cv_nll=round(float(T.fun),4),T=float(T.x)))
R=pd.DataFrame(R).sort_values('cv_nll'); print(R.head(8).to_string()); best=R.iloc[0]
# one row per view: its own best by CV
for v in V:
    b=R[R.view==v].iloc[0]; h=LogisticRegression(C=b.C,max_iter=400).fit(X[v][tr],yi); L=h.decision_function(X[v][te])+b.text*Z[v][te]; np.savez(f'out/logits_{v}.npz',test=L/b['T'],oof=(O[(v,b.C)]+b.text*Z[v][tr])/b['T'],pid=pid[te],cl=np.array([str(c) for c in cl]),y=np.array([str(s) for s in sp[te]]),yo=yi); print(v,dict(b))
json.dump(dict(chosen=best.view,rows=R.to_dict('records')),open('out/fuse.json','w'),indent=1,default=float)
