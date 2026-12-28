import pandas as pd,hashlib,json
I='inat/'
p=pd.read_csv(I+'ph_sel.tsv',sep='\t',header=None,names=['pu','pid','uuid','observer','ext','lic','w','h','pos'],usecols=['pid','uuid','observer','ext','lic','w','h','pos'])
print(p.lic.value_counts())
o=pd.read_pickle(I+'obs_sel.pkl')[['uuid','lat','lon','date','sp']]
ok=p[p.lic.isin(['CC0','CC-BY','PD'])&(p.pos==0)]
a=ok.merge(o,on='uuid'); a['ga']=a.lat.between(30.3,35.0)&a.lon.between(-85.6,-80.0); a['us']=a.lat.between(24,49.5)&a.lon.between(-125,-66)
a['split']=[ 'test' if int(hashlib.md5(str(x).encode()).hexdigest(),16)%4==0 else 'train' for x in a.observer]
a['new']=a.date.fillna('')>='2026-04-03'
a.to_pickle(I+'open_photos.pkl'); print(len(a),a.new.sum(),a[a.new].sp.nunique())
c=a.groupby('sp').agg(n=('pid','size'),test=('split',lambda s:(s=='test').sum()),ga=('ga','sum'))
print((c.n>=30).sum(),(c.test>=8).sum()); print(c[c.n<30].to_string())
n=pd.read_csv(I+'obs_neg.tsv',sep='\t',header=None,names=['uuid','obs','lat','lon','acc','taxon','q','date','an']); 
nn=ok.merge(n[['uuid','taxon','lat','lon','date']],on='uuid'); print('neg',len(nn)); nn.to_pickle(I+'neg_photos.pkl')
