
import bpy,bmesh,numpy as np
from mathutils import Vector
def bridge(name):
    ob=bpy.data.objects[name]; me=ob.data
    bm=bmesh.new(); bm.from_mesh(me); bm.edges.ensure_lookup_table()
    be=[e for e in bm.edges if e.is_boundary]
    # group boundary edges into loops
    seen=set(); loops=[]
    for e in be:
        if e in seen: continue
        stack=[e]; comp=[]
        while stack:
            x=stack.pop()
            if x in seen: continue
            seen.add(x); comp.append(x)
            for v in x.verts:
                for ee in v.link_edges:
                    if ee.is_boundary and ee not in seen: stack.append(ee)
        loops.append(comp)
    info=[]
    for comp in loops:
        vs={v for e in comp for v in e.verts}
        c=sum((v.co for v in vs),Vector())/len(vs)
        r=np.mean([(v.co-c).length for v in vs])
        info.append((comp,c,r,len(comp)))
    res=[]
    for side in (1,-1):
        cand=[i for i in info if side*i[1].x>0.3 and i[3]>=10]
        cand.sort(key=lambda i:-i[2]); cand=cand[:2]
        print(name,side,[(i[3],round(i[2],3),tuple(round(a,3) for a in i[1])) for i in cand])
        if len(cand)<2: continue
        edges=cand[0][0]+cand[1][0]
        r=bmesh.ops.bridge_loops(bm,edges=edges)
        res.append(len(r['faces']))
    bm.to_mesh(me); bm.free(); me.update()
    return res
