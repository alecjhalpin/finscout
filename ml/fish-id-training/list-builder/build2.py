import pandas as pd,numpy as np,hashlib
M='meta/'; P=pd.read_pickle(M+'all.pkl'); E=pd.read_csv('/mnt/project-files/finscout/fish-id/model/evaluation_photos.csv').drop_duplicates('pid'); T=E[E.set=='test'].copy()
tx=pd.read_csv(M+'fish_taxa.tsv',sep='\t',header=None,names=['id','anc','rank','name','active'],dtype=str); rk=dict(zip(tx.id.astype(int),tx['rank'])); an=dict(zip(tx.id.astype(int),tx.anc))
fo=pd.read_csv(M+'obs_fish.tsv',sep='\t',header=None,usecols=[0,4],names=None); ut=dict(zip(fo[0],fo[4]))
tt={ut.get(u) for u in T[T.sp=='__otherfish__'].uuid}; print('held-out other fish kinds',len(tt), 'unknown',None in tt)
r=np.random.RandomState(5); P['r']=r.rand(len(P)); tp=set(zip(T.sp,T.observer)); n0=len(P); P=P[~pd.Series([k in tp for k in zip(P.label,P.observer)],index=P.index)&~P.pid.isin(T.pid)&~P.uuid.isin(T.uuid)]; print('dropped for test photographers',n0-len(P))
h=lambda o:int(hashlib.md5(f'v{o}'.encode()).hexdigest(),16)%10==0
c=P[~P.label.str.startswith('__')].sort_values(['pos','r']).copy(); c['main']=c.pos==0
c=c[c.groupby(['label','observer']).cumcount()<25]
m=c[c.main]; m=m[m.sort_values(['ga','r'],ascending=[False,True]).groupby('label').cumcount().reindex(m.index)<2500]; nm=m.groupby('label').size()
x=c[~c.main&(c.pos<=3)&(c.label.map(nm).fillna(0)<400)]
c=pd.concat([m,x])
f=P[(P.label=='__otherfish__')&(P.pos==0)&~P.taxon.isin(tt)]; f=f[f.taxon.map(rk).isin(['species','subspecies'])&~f.taxon.map(lambda t:'/1303639/49589' in str(an.get(t)))]
na=f.lat.between(18,50)&f.lon.between(-100,-60); f=pd.concat([f[na].sort_values('r').groupby('taxon').head(12),f[~na].sort_values('r').groupby('taxon').head(3)]).sort_values('r'); print('other fish avail',len(f),f.taxon.nunique()); f=pd.concat([f[f.lat.between(18,50)&f.lon.between(-100,-60)].head(6500),f[~(f.lat.between(18,50)&f.lon.between(-100,-60))].head(4500)])
g=P[(P.label=='__nonfish__')&(P.pos==0)].sort_values('r').head(8000)
A=pd.concat([c,f,g]); A['set']=['val' if h(o) else 'train' for o in A.observer]; A=A[(A.set=='train')|(A.pos==0)]
v=A[A.set=='val'].sort_values('r'); A=A[(A.set=='train')|A.pid.isin(v.groupby('label').head(60 if True else 0).pid)|((A.set=='val')&A.label.str.startswith('__')&(A.r<.5))]
T['label']=T.sp; T['ga']=(T.lat.between(30.3,35.1)&T.lon.between(-85.7,-80.7)).astype(int)
Z=pd.concat([A[['pid','ext','label','set','observer','ga','lic','uuid']],T[['pid','ext','label','set','observer','ga','lic','uuid']]]).drop_duplicates('pid')
ids={o:i for i,o in enumerate(sorted(Z.observer.unique()))}; Z['g']=Z.observer.map(ids)
tr=Z[Z.set=='train']; assert not set(zip(tr.label,tr.observer))&tp and not set(Z[Z.set=='train'].observer)&set(Z[Z.set=='val'].observer) and not set(Z[Z.set!='test'].uuid)&set(T.uuid)
Z.assign(observer=Z.g).sort_values('pid')[['pid','ext','label','set','observer','ga']].to_csv('kit/photos.csv',index=False)
Z['source']='https://www.inaturalist.org/photos/'+Z.pid.astype(str); Z.assign(observer=Z.observer.astype(str).where(Z.lic!='CC0',''))[['pid','label','set','observer','lic','source']].rename(columns={'observer':'inaturalist_user_id'}).to_csv('credits.csv',index=False)
print(Z.groupby(['set',Z.label.where(Z.label.str.startswith('__'),'catalogue')]).size())
k=Z[(Z.set=='train')&~Z.label.str.startswith('__')].groupby('label').size(); print('species',len(k),{n:int((k>=n).sum()) for n in(5,10,30,100,300,1000)}); print(k[k<30].sort_values().to_string()); L={l.split(';')[0] for l in open(M+'list.txt')}; print('none',sorted(L-set(k.index)))

te=Z[(Z.set=='test')&~Z.label.str.startswith('__')]; print('test fish photos by photographers absent from training',(~te.observer.isin(set(tr.observer))).sum(),'of',len(te))
