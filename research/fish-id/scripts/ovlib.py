import openvino as ov,numpy as np,cv2
from concurrent.futures import ThreadPoolExecutor
C=ov.Core(); M=np.array([.485,.456,.406],np.float32);S=np.array([.229,.224,.225],np.float32);H,W=154,434
class Det:
    def __init__(s): s.m=C.compile_model('fishial/det.xml','CPU')
    def __call__(s,ims):
        X=[];R=[]
        for im in ims:
            h,w=im.shape[:2]; r=640/max(h,w); q=cv2.resize(im,(round(w*r),round(h*r))); c=np.full((640,640,3),114,np.uint8); y,x=(640-q.shape[0])//2,(640-q.shape[1])//2; c[y:y+q.shape[0],x:x+q.shape[1]]=q; X.append(c[:,:,::-1].transpose(2,0,1)); R.append((r,x,y,w,h))
        z=s.m(np.stack(X).astype(np.float32)/255)[0]; out=[]
        for p,(r,x,y,w,h) in zip(z,R):
            k=p[4]>=.05; b=p[:4,k].T; f=p[4,k]; res=[]
            if len(f):
                tl=b[:,:2]-b[:,2:]/2; ix=cv2.dnn.NMSBoxes(np.c_[tl,b[:,2:]].tolist(),f.tolist(),.05,.45)
                for i in np.array(ix).ravel(): res.append((max(0,(tl[i,0]-x)/r),max(0,(tl[i,1]-y)/r),min(w,(tl[i,0]+b[i,2]-x)/r),min(h,(tl[i,1]+b[i,3]-y)/r),float(f[i])))
            out.append(res)
        return out
def pad(im): # RGB in
    h,w=im.shape[:2]; r=min(H/h,W/w); nh,nw=max(1,round(h*r)),max(1,round(w*r)); c=np.full((H,W,3),(124,116,104),np.uint8)
    yy,x=(H-nh)//2,(W-nw)//2; c[yy:yy+nh,x:x+nw]=cv2.resize(im,(nw,nh),interpolation=cv2.INTER_AREA)
    return ((c.astype(np.float32)/255-M)/S).transpose(2,0,1)
def best(bs): return max((b for b in bs if b[4]>=.25),key=lambda b:(b[2]-b[0])*(b[3]-b[1])*b[4],default=None)
def crop(im,q):
    h,w=im.shape[:2]; px,py=.03*(q[2]-q[0]),.03*(q[3]-q[1]); return im[int(max(0,q[1]-py)):int(min(h,q[3]+py)),int(max(0,q[0]-px)):int(min(w,q[2]+px))]
