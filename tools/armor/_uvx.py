
import bpy, numpy as np, bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
HANDG=('Hand','Index','Middle','Ring','Pinky','Thumb')
def umeyama(src,dst,scale=True):
    mu_s=src.mean(0); mu_d=dst.mean(0); S=src-mu_s; D=dst-mu_d
    cov=D.T@S/len(src); U,sv,Vt=np.linalg.svd(cov)
    d=np.ones(3); 
    if np.linalg.det(U)*np.linalg.det(Vt)<0: d[2]=-1
    R=U@np.diag(d)@Vt
    s=(sv*d).sum()/ (S**2).sum()*len(src) if scale else 1.0
    t=mu_d-s*R@mu_s
    return s,R,t
def nn(a,b):
    # для каждой точки a ближайшая в b
    d=((a[:,None,:]-b[None,:,:])**2).sum(2); i=d.argmin(1); return i,np.sqrt(d[np.arange(len(a)),i])
def icp(src,dst,R0,s0,t0,it=40):
    s,R,t=s0,R0,t0
    for _ in range(it):
        p=(s*(R@src.T)).T+t
        i,dd=nn(p,dst); j,_=nn(dst,p)
        # двусторонние пары
        A=np.concatenate([src,src[j]]); B=np.concatenate([dst[i],dst])
        s,R,t=umeyama(A,B)
    p=(s*(R@src.T)).T+t
    i,dd=nn(p,dst); j,d2=nn(dst,p)
    return s,R,t,(dd.mean()+d2.mean())/2
def pca_frame(P):
    c=P.mean(0); u,sv,vt=np.linalg.svd(P-c,full_matrices=False)
    if np.linalg.det(vt)<0: vt[2]=-vt[2]
    return c,vt,sv
def align(src,dst):
    cs,Vs,_=pca_frame(src); cd,Vd,_=pca_frame(dst)
    best=None
    for sg in ((1,1,1),(1,-1,-1),(-1,1,-1),(-1,-1,1)):
        Rin=(Vd.T@np.diag(sg)@Vs)    # src axes -> dst axes
        if np.linalg.det(Rin)<0: continue
        s0=1.0; t0=cd-s0*Rin@cs
        s,R,t,err=icp(src,dst,Rin,s0,t0)
        if best is None or err<best[3]: best=(s,R,t,err)
    return best
