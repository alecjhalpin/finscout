"""DINOv2 with CLS + mean patch token at higher resolution. python embed_hi.py TIMM_NAME SIZE OUT.npz"""
import sys,re
s=open('scripts/embed_fast.py').read()
s=s.replace("f=net\n","f=lambda x:(lambda t:torch.cat([torch.nn.functional.normalize(t[:,0].float(),dim=-1),torch.nn.functional.normalize(t[:,net.num_prefix_tokens:].mean(1).float(),dim=-1)],-1))(net.forward_features(x))\n",1)
exec(compile(s,'embed_hi','exec'))
