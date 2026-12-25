
import bpy,numpy as np,sys
sys.path.insert(0,r'C:\Users\User\Documents\stalker-zone\tools\armor')
from mathutils import Vector
import _bridge,_uvt
def finish(name,fbxname,taper=0.87,transfer=True):
    ob=bpy.data.objects[name]; me=ob.data
    n0=len(me.polygons)
    r=_bridge.bridge(name); nb=sum(r); n=len(me.polygons)
    if transfer: _uvt.transfer(name,fbxname)
    uv=me.uv_layers.active.data
    bset=set(range(n-nb,n)); bverts=set(v for i in bset for v in me.polygons[i].vertices)
    vuv={}
    for p in me.polygons:
        if p.index in bset: continue
        for l in p.loop_indices:
            v=me.loops[l].vertex_index
            if v in bverts and v not in vuv: vuv[v]=Vector(uv[l].uv)
    for i in bset:
        for l in me.polygons[i].loop_indices:
            uv[l].uv=vuv.get(me.loops[l].vertex_index,Vector((0,0)))
    for side in(1,-1):
        vs=[v for v in bverts if side*me.vertices[v].co.x>0.3]
        if len(vs)<3:
            print('нет стыка манжеты на стороне',side); continue
        P=np.array([me.vertices[v].co[:] for v in vs]); c=P.mean(0)
        nrm=np.linalg.svd(P-c)[2][2]
        rad=np.linalg.norm((P-c)-np.outer((P-c)@nrm,nrm),axis=1); big=rad>(rad.max()+rad.min())/2
        cs=P[big].mean(0)
        for v,b in zip(vs,big):
            if b:
                d=np.array(me.vertices[v].co[:])-cs; dp=d-(d@nrm)*nrm
                me.vertices[v].co=Vector(cs+(d@nrm)*nrm+dp*taper)
    me.update(); return nb
