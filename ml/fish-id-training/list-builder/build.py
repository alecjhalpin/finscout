"""Makes the training photo list from iNaturalist's open data. CC0, CC BY and public domain only."""
import pandas as pd, numpy as np, hashlib, sys
C=['uuid','observer','lat','lon','taxon','date']; M='meta/'
E=pd.read_csv('/mnt/project-files/finscout/fish-id/model/evaluation_photos.csv',dtype={'observer':'int64'})
fo=pd.read_csv(M+'obs_fish.tsv',sep='\t',header=None,names=C,on_bad_lines='skip'); ne=pd.read_csv(M+'obs_neg.tsv',sep='\t',header=None,names=C,on_bad_lines='skip'); print('obs',len(fo),len(ne))
need=set(fo.uuid)|set(ne.uuid); P=[]
for c in pd.read_csv(M+'ph_open.tsv.gz',sep='\t',header=None,names=['uuid','pid','observer','ext','lic','w','h','pos'],chunksize=4_000_000,on_bad_lines='skip'): P.append(c[c.uuid.isin(need)])
P=pd.concat(P).drop_duplicates('pid'); print('open photos',len(P))
tx=pd.read_csv(M+'fish_taxa.tsv',sep='\t',header=None,names=['id','anc','rank','name','active'],dtype=str)
fix={'Carcharhinus perezi':'Carcharhinus perezii','Micropterus salmoides':'Micropterus nigricans'}
root={}; miss=[]
for l in open(M+'list.txt'):
    n=l.split(';')[0]; r=tx[(tx.name==fix.get(n,n))&(tx['rank'].isin(['species','subspecies','hybrid','genushybrid']))]; r=r[r.active=='true'] if (r.active=='true').any() else r
    if len(r): root[int(r.iloc[0].id)]=n
    else: miss.append(n)
print('no taxon',miss)
# the Florida bass is often recorded under its own name and cannot be told apart in photos, so it is left out of the training set entirely
anc={int(i):[int(x) for x in a.split('/') if x.isdigit()]+[int(i)] for i,a in zip(tx.id,tx.anc)}
sp={i:next((root[x] for x in reversed(a) if x in root),None) for i,a in anc.items()}
gen={i:a for i,a in anc.items()}
print('Florida bass id',tx[tx.name.isin(['Micropterus salmoides','Micropterus floridanus','Micropterus nigricans'])].to_string())
P=P.merge(pd.concat([fo.assign(k='f'),ne.assign(k='n')])[['uuid','lat','lon','taxon','date','k']],on='uuid')
P['label']=[ '__nonfish__' if k=='n' else (sp.get(t) or '__otherfish__') for k,t in zip(P.k,P.taxon)]
P['ga']=(P.lat.between(30.3,35.1)&P.lon.between(-85.7,-80.7)).astype(int)
P.to_pickle(M+'all.pkl'); print(P[P.pos==0].groupby(P.label.where(P.label.str.startswith('__'),'catalogue')).size()); print(P.lic.value_counts())
