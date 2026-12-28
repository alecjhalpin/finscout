import json,numpy as np,pandas as pd
m=pd.read_pickle('emb/meta.pkl').reset_index(drop=True);z=np.load('emb/emb.npz')['E'];h=np.load('out/head.npz',allow_pickle=True);cl=h['classes'].astype(str)
k=((m.set=='test')&(m.view=='crop')&~m.sp.str.startswith('__')).values;d=m[k];y=np.array(d.sp.tolist(),dtype=object);cl=cl.astype(object)
x=(z[k]*10@h['coef'].T+h['intercept'])/h['T'];x-=x.max(1,keepdims=True);P=np.exp(x);P/=P.sum(1,keepdims=True);r=list(cl).index('__reject__');P[:,r]=0
o=np.argsort(-P,1)[:,:3];t1=cl[o[:,0]]==y;t3=(cl[o]==y[:,None]).any(1);p=P.max(1)
def f(q,n): print(n,int(q.sum()),'top1',round(t1[q].mean(),3),'top3',round(t3[q].mean(),3),'answered@.6',round((p[q]>=.6).mean(),3),'right when answered',round(t1[q&(p>=.6)].mean(),3))
a=d.area.values;n=d.ndet.values; f(a>=0,'all'); f((a>=.1)&(n==1),'one clear fish, >=10% of frame'); f((a<.1)|(n!=1),'rest')
W=json.load(open('out/species.json'));fw={t['scientificName']:t['waterClasses'] for t in W['taxa']};w=np.array(['freshwater' in fw[s] for s in y]);f(w,'fresh');f(~w,'salt')
cp=cl[o[:,0]];
from collections import Counter
print(Counter((a,b) for a,b in zip(y,cp) if a!=b).most_common(25))
bad=[(y[i],cp[i],round(p[i],2)) for i in np.argsort(-p) if not t1[i]][:25];print(bad)
