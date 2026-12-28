"""Held-out evaluation. Test photos were taken after the model's release; observers do not overlap with the training photos."""
import json,numpy as np,pandas as pd,sys
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import GroupKFold
from sklearn.metrics import roc_auc_score
from scipy.optimize import minimize_scalar
pd.options.future.infer_string=False
import warnings; warnings.filterwarnings('ignore')
rng=np.random.default_rng(0); R={}
m=pd.read_pickle('emb/meta.pkl').reset_index(drop=True); m['sp']=pd.Series(np.array(m.sp.tolist(),dtype=object),dtype=object); z=np.load('emb/emb.npz'); E=z['E'].astype('f4'); L=z['L'].astype('f4'); assert len(m)==len(E)==len(L)
S=pd.read_csv('inat/sets.csv').drop_duplicates('pid').set_index('pid')
m['observer']=S.loc[m.pid,'observer'].values; la=S.loc[m.pid,'lat'].values; lo=S.loc[m.pid,'lon'].values
m['us']=(la>24)&(la<49.5)&(lo>-125)&(lo<-66); m['ga']=(la>30.3)&(la<35.1)&(lo>-85.7)&(lo<-80.7) # rough boxes
lab=json.load(open('fishial/labels.json')); lab=[lab[k] for k in sorted(lab,key=int)] if isinstance(lab,dict) else lab
nm=[x['label'] if isinstance(x,dict) else x for x in lab]; nm=[{'Micropterus nigricans':'Micropterus salmoides','Micropterus floridanus':'Micropterus salmoides','Carcharhinus perezii':'Carcharhinus perezi'}.get(n,n) for n in nm]
cat=[l.split(';')[0] for l in open('cat/list.txt')]; cov=set(cat)&set(nm)
REJ=['__nonfish__','__otherfish__']; isc=~m.sp.isin(REJ)
def sm(x): x=x-x.max(1,keepdims=True); e=np.exp(x); return e/e.sum(1,keepdims=True)
def group(P,names,order): # sum probabilities of labels that map to one name
    ix={n:i for i,n in enumerate(order)}; O=np.zeros((len(P),len(order)),'f4')
    for j,n in enumerate(names):
        if n in ix: O[:,ix[n]]+=P[:,j]
    return O
def ci(ok,g): # bootstrap over observers
    u,inv=np.unique(g.astype(str),return_inverse=True); s=np.bincount(inv,ok.astype(float)); n=np.bincount(inv); b=rng.integers(0,len(u),(1000,len(u))); v=s[b].sum(1)/n[b].sum(1); return [round(float(q),3) for q in np.percentile(v,[2.5,97.5])]
def acc(P,cl,y,g):
    cl=np.array(cl); o=np.argsort(-P,1)[:,:3]; t1=cl[o[:,0]]==y; t3=(cl[o]==y[:,None]).any(1); rec=pd.Series(t1).groupby(y).mean()
    return dict(n=len(y),species=int(len(rec)),top1=round(float(t1.mean()),3),top1_ci=ci(t1,g),top3=round(float(t3.mean()),3),top3_ci=ci(t3,g),mean_species_top1=round(float(rec.mean()),3))
def ece(conf,ok,b=10):
    k=np.minimum((conf*b).astype(int),b-1); return round(float(sum(abs(ok[k==i].mean()-conf[k==i].mean())*(k==i).mean() for i in range(b) if (k==i).any())),3)
uni=sorted(set(nm)); 
for v in('crop','whole'):
    q=(m.set=='test')&(m.view==v)&isc; d=m[q]; y=d.sp.values; g=d.observer.values; P=sm(L[q]); c=np.isin(y,list(cov))
    A=group(P,nm,uni); B=group(P,nm,cat)
    R[f'fishial_{v}_all866_supported_species']=acc(A[c],uni,y[c],g[c]); R[f'fishial_{v}_georgia_list_supported_species']=acc(B[c],cat,y[c],g[c]); R[f'fishial_{v}_georgia_list_all_species']=acc(B,cat,y,g)
    if v=='crop' and 'ga' in d and d.ga.sum()>20: k=c&d.ga.values.astype(bool); R['fishial_crop_georgia_photos_only']=acc(B[k],cat,y[k],g[k])
    if v=='crop' and 'us' in d: k=c&d.us.values.astype(bool); R['fishial_crop_us_photos_only']=acc(B[k],cat,y[k],g[k])
# trained head on frozen features
tr=(m.set=='train')&(m.view=='crop'); te=(m.set=='test')&(m.view=='crop'); tw=(m.set=='test')&(m.view=='whole')
feat=lambda k: np.c_[E[k]*10]
X=feat(tr); y=m.sp[tr].where(isc[tr],'__reject__').values; g=m.observer[tr].astype(str).values
cl=np.unique(y); best=None
def fit(X,y,C): return LogisticRegression(C=C,max_iter=400).fit(X,y)
folds=list(GroupKFold(4).split(X,y,g)); OOF={}
for C in(.03,.3,3):
    O=np.full((len(y),len(cl)),-20.,'f4')
    for a,b in folds:
        h=fit(X[a],y[a],C); O[np.ix_(b,np.searchsorted(cl,h.classes_))]=h.decision_function(X[b])
    s=(cl[O.argmax(1)]==y).mean(); OOF[C]=O; print('C',C,'cv top1',round(s,3),flush=True)
    if best is None or s>best[0]: best=(s,C)
C=best[1]; R['head_C']=C; R['head_cv_top1']=round(float(best[0]),3); O=OOF[C]; yi=np.searchsorted(cl,y)
T=minimize_scalar(lambda t:-np.log(sm(O/t)[np.arange(len(y)),yi]+1e-9).mean(),bounds=(.05,20),method='bounded').x; R['temperature']=round(float(T),3)
h=fit(X,y,C); ri=list(cl).index('__reject__')
Po=sm(O/T)
def dec(P): # best species and its probability, plus margin over second species
    Q=P.copy(); Q[:,ri]=-1; o=np.argsort(-Q,1); a=np.arange(len(P)); return cl[o[:,0]],Q[a,o[:,0]],Q[a,o[:,0]]-Q[a,o[:,1]]
n0,p0,_=dec(Po); ok0=n0==y
for tgt in(.8,.9,.95): # threshold set on training folds only
    t=next((t for t in np.arange(.05,1,.01) if (p0>=t).sum()>=30 and ok0[p0>=t].mean()>=tgt),None); R.setdefault('thresholds',{})[str(tgt)]=None if t is None else round(float(t),2)
def report(k,tag):
    P=sm(h.decision_function(feat(k))/T); d=m[k]; ys=d.sp.values; s=~np.isin(ys,REJ); sup=s&np.isin(ys,cl); Q=P.copy(); Q[:,ri]=0
    R[f'head_{tag}_species_seen_in_training']=acc(Q[sup],cl,ys[sup],d.observer.values[sup]); R[f'head_{tag}_all_species']=acc(Q[s],cl,ys[s],d.observer.values[s])
    n,p,mg=dec(P); ok=n==ys; R[f'head_{tag}_ece']=ece(p[s],ok[s]); 
    for nme in REJ: R[f'head_{tag}_auroc_vs_{nme}']=round(float(roc_auc_score(np.r_[np.ones(s.sum()),np.zeros((ys==nme).sum())],np.r_[p[s],p[ys==nme]])),3)
    for tg,t in R['thresholds'].items():
        if t is None: continue
        a=p>=t; R[f'head_{tag}_at_{tg}']=dict(threshold=t,answered_share=round(float(a[s].mean()),3),correct_when_answered_supported_fish=round(float(ok[a&s].mean()),3),correct_when_answered_all_photos=round(float(ok[a].mean()),3),nonfish_wrongly_named=round(float(a[ys=='__nonfish__'].mean()),3),other_fish_wrongly_named=round(float(a[ys=='__otherfish__'].mean()),3))
    return n,p,ys,s
n,p,ys,s=report(te,'crop'); report(tw,'whole')
# Fishial native: max probability as a reject score, and detector as a non-fish gate
P=group(sm(L[te]),nm,cat); f=P.max(1); fn=np.array(cat)[P.argmax(1)]; d=m[te]
for nme in REJ: R[f'fishial_auroc_vs_{nme}']=round(float(roc_auc_score(np.r_[np.ones(s.sum()),np.zeros((ys==nme).sum())],np.r_[f[s],f[ys==nme]])),3)
R['fishial_ece_georgia_list']=ece(f[s],(fn==ys)[s])
R['detector_finds_fish']={k:round(float((d.det.values[ys==k]>=.25).mean()),3) for k in REJ}|{'catalogue_fish':round(float((d.det.values[s]>=.25).mean()),3)}
R['reject_test_counts']={k:int((ys==k).sum()) for k in REJ}
# per species + look-alike groups, both systems
rows=[]
for x in sorted(set(ys[s])):
    k=ys==x; ph=(n==x)&s; pf=(fn==x)&s; w=pd.Series(n[k&(n!=x)]).value_counts()
    rows.append(dict(species=x,test_photos=int(k.sum()),fishial_supported=x in cov,fishial_recall=round((fn[k]==x).mean(),2),fishial_precision=round((ys[pf]==x).mean(),2) if pf.any() else None,head_trained=x in cl,head_recall=round((n[k]==x).mean(),2),head_precision=round((ys[ph]==x).mean(),2) if ph.any() else None,head_most_confused_with=w.index[0] if len(w) else ''))
pd.DataFrame(rows).to_csv('out/per_species.csv',index=False)
G={'Black basses':['Micropterus'],'Sunfishes':['Lepomis'],'Crappies':['Pomoxis'],'Temperate basses':['Morone '],'Bullheads and catfishes':['Ameiurus','Ictalurus','Pylodictis'],'Pickerels and pikes':['Esox'],'Gars':['Lepisosteus'],'Sturgeons':['Acipenser'],'Bowfin and snakehead':['Amia ','Channa'],'King, Spanish and cero mackerel':['Scomberomorus'],'Flounders':['Paralichthys'],'Seatrouts':['Cynoscion'],'Kingfishes (whiting)':['Menticirrhus'],'Drums':['Sciaenops','Pogonias'],'Snappers':['Lutjanus','Rhomboplites'],'Groupers':['Epinephelus','Mycteroperca'],'Amberjacks':['Seriola'],'Requiem sharks':['Carcharhinus','Rhizoprionodon','Negaprion','Prionace','Galeocerdo'],'Hammerheads':['Sphyrna'],'Stingrays':['Hypanus']}
gr=[]
for k,pre in G.items():
    q=s&np.array([any(x.startswith(a.strip()) for a in pre) for x in ys])
    if q.sum(): gr.append(dict(group=k,species=len(set(ys[q])),test_photos=int(q.sum()),fishial_right=round((fn[q]==ys[q]).mean(),2),head_right=round((n[q]==ys[q]).mean(),2),head_wrong_within_group=round((np.array([any(x.startswith(a.strip()) for a in pre) for x in n[q]])&(n[q]!=ys[q])).mean(),2)))
gr=pd.DataFrame(gr); gr.to_csv('out/lookalike_groups.csv',index=False); print(gr.to_string())
R['counts']=dict(train_catalogue=int((isc&tr).sum()),train_reject=int((~isc&tr).sum()),test_catalogue=int(s.sum()),fishial_labels=len(nm),catalogue_species_supported_by_fishial=len(cov),head_classes=len(cl))
json.dump(R,open('out/metrics.json','w'),indent=1); print(json.dumps(R,indent=1))
np.savez('out/head.npz',coef=h.coef_,intercept=h.intercept_,classes=cl,T=T)
