"""Same crop, padding and normalisation as compare_backbone.py, but bf16 on CPU, and also the whole photo for test photos.
python embed_fast.py MODEL SIZE OUT.npz [--check N]   -> E (unit length), pid, view"""
import sys,time,numpy as np,pandas as pd,torch,os
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
model,size,out=sys.argv[1],int(sys.argv[2]),sys.argv[3]; chk=int(sys.argv[sys.argv.index('--check')+1]) if '--check' in sys.argv else 0
kind,name=model.split(':',1)
if kind=='timm':
    import timm; net=timm.create_model(name,pretrained=True,num_classes=0,img_size=size).eval(); mean,std=net.default_cfg['mean'],net.default_cfg['std']; f=net
else:
    import open_clip; net,_,pp=open_clip.create_model_and_transforms(name); net.eval(); f=net.encode_image; n=pp.transforms[-1]; mean,std=n.mean,n.std
print('params in image model',sum(p.numel() for p in (net.visual if kind!='timm' else net).parameters())/1e6,'M',flush=True)
mean=torch.tensor(mean).view(3,1,1); std=torch.tensor(std).view(3,1,1)
d=pd.read_csv('cat/evaluation_photos.csv').merge(pd.read_csv('cat/boxes.csv'),on='pid'); d=d[[os.path.exists(f'img/{p}.jpg') for p in d.pid]]
w=d[d.set=='test'].copy(); w[['x0','y0','x1','y1']]=[0,0,1,1]; d['view']='crop'; w['view']='whole'; d=pd.concat([d,w])
if chk: d=d.sample(chk,random_state=0)
def load(r):
    im=Image.open(f'img/{r.pid}.jpg').convert('RGB'); w,h=im.size; px,py=.03*(r.x1-r.x0),.03*(r.y1-r.y0)
    im=im.crop((int(max(0,r.x0-px)*w),int(max(0,r.y0-py)*h),int(min(1,r.x1+px)*w),int(min(1,r.y1+py)*h))); s=size/max(im.size); q=im.resize((max(1,round(im.width*s)),max(1,round(im.height*s))),Image.BICUBIC)
    c=Image.new('RGB',(size,size),(124,116,104)); c.paste(q,((size-q.width)//2,(size-q.height)//2)); return (torch.from_numpy(np.asarray(c).copy()).permute(2,0,1).float()/255-mean)/std
R=list(d.itertuples())
def run(bf):
    E=[]; t=time.time()
    with ThreadPoolExecutor(4) as ex,torch.inference_mode(),torch.autocast('cpu',torch.bfloat16,enabled=bf):
        nxt=None
        for i in range(0,len(R),32):
            b=nxt or [ex.submit(load,r) for r in R[i:i+32]]; nxt=[ex.submit(load,r) for r in R[i+32:i+64]] or None
            v=f(torch.stack([x.result() for x in b])).float(); E.append((v/v.norm(dim=-1,keepdim=True)).numpy())
            if i%1600==0: print(i,len(R),round(time.time()-t),'s',flush=True)
    print('bf16' if bf else 'fp32',len(R)/(time.time()-t),'img/s',flush=True); return np.concatenate(E)
E=run(True)
if chk: G=run(False); print('min cosine bf16 vs fp32',(E*G).sum(1).min())
else: np.savez(out,E=E,pid=d.pid.values,view=d.view.values.astype(str)); print('finished')
