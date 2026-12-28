"""BioCLIP 2 with no training: catalogue names as text, held-out crops. Also saves text features."""
import numpy as np,pandas as pd,torch,open_clip,json
z=np.load('emb2/bioclip2.npz',allow_pickle=True); S=pd.read_csv('cat/evaluation_photos.csv').drop_duplicates('pid').set_index('pid')
k=(z['view']=='crop'); pid=z['pid'][k]; E=z['E'][k]; st=S.loc[pid,'set'].values; sp=S.loc[pid,'sp'].astype(str).values
net,_,_=open_clip.create_model_and_transforms('hf-hub:imageomics/bioclip-2'); tok=open_clip.get_tokenizer('hf-hub:imageomics/bioclip-2'); net.eval()
L=[l.strip().split(';') for l in open('cat/list.txt')]; T=[]
AL={'Micropterus salmoides':['Micropterus salmoides','Micropterus nigricans']}
with torch.inference_mode():
    for n,c,_ in L:
        v=net.encode_text(tok([f'a photo of {m}.' for m in AL.get(n,[n])]+[f'a photo of {m} with common name {c}.' for m in AL.get(n,[n])])).float(); v=v/v.norm(dim=-1,keepdim=True); v=v.mean(0); T.append((v/v.norm()).numpy())
T=np.stack(T); names=np.array([n for n,_,_ in L]); np.savez('emb2/bc2_text.npz',T=T,names=names)
r={}; names=np.array([str(n) for n in names],dtype=object)
for v in('crop','whole'):
    k=z['view']==v; pid=z['pid'][k]; E=z['E'][k]; y=np.array([str(s) for s in S.loc[pid,'sp']],dtype=object); te=np.array(list(S.loc[pid,'set']),dtype=object)=='test'; m=te&np.array([not s.startswith('__') for s in y]); o=np.argsort(-(E[m]@T.T),1); r[v]=dict(n=int(m.sum()),top1=float((names[o[:,0]]==y[m]).mean()),top3=float((names[o[:,:3]]==y[m][:,None]).any(1).mean()))
print(r); json.dump(r,open('out/zeroshot.json','w'))
