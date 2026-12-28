import pandas as pd, numpy as np
a=pd.read_pickle('inat/open_photos.pkl'); r=np.random.RandomState(7)
a['r']=r.rand(len(a))
te=a[a.new].sort_values('r').drop_duplicates(['sp','observer']).groupby('sp').head(20)
tr=a[~a.new & ~a.observer.isin(te.observer)].sort_values(['ga','r'],ascending=[False,True]).drop_duplicates(['sp','observer']).groupby('sp').head(40)
n=pd.read_pickle('inat/neg_photos.pkl'); n['sp']='__nonfish__'; n['r']=r.rand(len(n)); n['new']=n.date.fillna('')>='2026-04-03'
nte=n[n.new].sort_values('r').head(400); ntr=n[~n.new].sort_values('r').head(700)
# fish species outside the catalogue (from an earlier partial scan of older photos): "unsupported fish" test and train
f=pd.read_csv('inat/ph_fish.tsv',sep='\t',header=None,names=['pu','pid','uuid','observer','ext','lic','w','h','pos'],on_bad_lines='skip',dtype=str).dropna()
f=f[f.lic.isin(['CC0','CC-BY'])&(f.pos=='0')]; f['pid']=pd.to_numeric(f.pid,errors='coerce').astype('int64')
sel=set(pd.read_pickle('inat/obs_sel.pkl').uuid)
f=f[~f.uuid.isin(sel)]
o=pd.read_csv('inat/obs_fish.tsv',sep='\t',header=None,usecols=[0,2,3,5,7],names=['uuid','x','lat','lon','a','taxon','q','date','z'][:0] or None)
o.columns=['uuid','lat','lon','taxon','date']; f=f.merge(o,on='uuid'); f=f[f.lat.between(24,49.5)&f.lon.between(-125,-66)]
f=f.sample(frac=1,random_state=3).groupby('taxon').head(4); f['observer']=f.observer.astype('int64')
f['sp']='__otherfish__'; tx=f.taxon.drop_duplicates().sample(frac=1,random_state=1); half=set(tx[:len(tx)//2])
fte=f[f.taxon.isin(half)].head(300); ftr=f[~f.taxon.isin(half)].head(600)
for d,s in((te,'test'),(nte,'test'),(fte,'test'),(tr,'train'),(ntr,'train'),(ftr,'train')): d['set']=s
c=['pid','ext','lic','observer','uuid','lat','lon','date','sp','set']
s=pd.concat([te,nte,fte,tr,ntr,ftr])[c].drop_duplicates('pid'); s.to_csv('inat/sets.csv',index=False)
print(s.groupby(['set',s.sp.where(s.sp.str.startswith('__'),'catalogue')]).size()); print('test species',te.sp.nunique(),'train species',tr.sp.nunique())
print('species with no open photo:',sorted(set(l.split(';')[0] for l in open('cat/list.txt'))-set(a.sp)))
