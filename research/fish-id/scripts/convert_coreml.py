#!/usr/bin/env python3
"""Convert the Fishial v0.10.2 classifier (TorchScript) to a Core ML .mlpackage and check it.

  python convert_coreml.py model.ts out.mlpackage [--check photo1.jpg photo2.jpg ...]

Conversion runs on Linux or macOS. --check compares Core ML with PyTorch and needs macOS.
Needs: torch==2.7.1 coremltools==9.0 numpy pillow
Do not ship the result: the licence of these weights has not been confirmed (see MODEL_EVALUATION.md).
"""
import argparse,hashlib,numpy as np,torch,coremltools as ct
from coremltools.converters.mil import Builder as mb
from coremltools.converters.mil.frontend.torch.ops import _get_inputs
from coremltools.converters.mil.frontend.torch.torch_op_registry import register_torch_op
@register_torch_op(torch_alias=['_upsample_bicubic2d_aa'])
def upsample_bicubic2d_aa(context,node):
    # Only used once, to resize the fixed position grid. The input is constant at a fixed image size, so compute it now.
    v=_get_inputs(context,node); x,size=v[0].val,v[1].val
    assert x is not None and size is not None,'position grid is not constant'
    r=torch.nn.functional.interpolate(torch.from_numpy(np.asarray(x)).float(),size=[int(i) for i in size],mode='bicubic',antialias=True,align_corners=bool(v[2].val))
    context.add(mb.const(val=r.numpy(),name=node.name))
H,W=154,434; MEAN=[.485,.456,.406]; STD=[.229,.224,.225]
class Wrap(torch.nn.Module):
    """Takes RGB scaled 0-1, applies ImageNet mean/std, returns the 768-number embedding and the 866 class scores."""
    def __init__(s,m):
        super().__init__(); s.m=m
        s.register_buffer('mean',torch.tensor(MEAN).view(1,3,1,1)); s.register_buffer('std',torch.tensor(STD).view(1,3,1,1))
    def forward(s,x):
        o=s.m((x-s.mean)/s.std); return o[0],o[1]
if __name__=='__main__':
    a=argparse.ArgumentParser(); a.add_argument('model'); a.add_argument('out'); a.add_argument('--check',nargs='*',default=[]); a=a.parse_args()
    print('model sha256',hashlib.sha256(open(a.model,'rb').read()).hexdigest())
    w=Wrap(torch.jit.load(a.model,map_location='cpu').eval()).eval(); x=torch.rand(1,3,H,W)
    with torch.no_grad(): t=torch.jit.trace(w,x,check_trace=False)
    m=ct.convert(t,inputs=[ct.ImageType(name='image',shape=(1,3,H,W),scale=1/255.,color_layout=ct.colorlayout.RGB)],outputs=[ct.TensorType(name='embedding'),ct.TensorType(name='scores')],convert_to='mlprogram',minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16)
    m.short_description='Fish classifier. Letterbox the fish crop to 434x154 (width x height) on grey (124,116,104).'
    m.save(a.out); print('saved',a.out)
    if a.check:
        from PIL import Image
        for p in a.check:
            im=Image.open(p).convert('RGB'); r=min(H/im.height,W/im.width); q=im.resize((max(1,round(im.width*r)),max(1,round(im.height*r)))); c=Image.new('RGB',(W,H),(124,116,104)); c.paste(q,((W-q.width)//2,(H-q.height)//2))
            with torch.no_grad(): e,s=w(torch.from_numpy(np.asarray(c).copy()).permute(2,0,1)[None].float()/255)
            o=m.predict({'image':c}); print(p,'embedding cosine',float((o['embedding'].ravel()*e.numpy().ravel()).sum()),'same top class',int(o['scores'].argmax())==int(s.argmax()))
