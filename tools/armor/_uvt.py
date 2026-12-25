
import bpy, bmesh, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import _uvx
S_FBX=1.944
def islands(bm,uvl):
    parent=list(range(len(bm.faces)))
    def find(a):
        while parent[a]!=a: parent[a]=parent[parent[a]]; a=parent[a]
        return a
    for e in bm.edges:
        fs=e.link_faces
        if len(fs)==2:
            a,b=fs; ok=True
            for v in e.verts:
                la=[l for l in a.loops if l.vert==v][0]; lb=[l for l in b.loops if l.vert==v][0]
                if (la[uvl].uv-lb[uvl].uv).length>1e-5: ok=False;break
            if ok: parent[find(a.index)]=find(b.index)
    return [find(f.index) for f in bm.faces]
def hand_vertex_ids(obj,side):
    vgn={g.index:g.name for g in obj.vertex_groups}; out=set()
    for v in obj.data.vertices:
        if not v.groups: continue
        g=max(v.groups,key=lambda a:a.weight); n=vgn[g.group]
        if n.startswith(_uvx.HANDG) and n.endswith('.'+side) and g.weight>0.5: out.add(v.index)
    return out
def transfer(target,fbx,cut=0.80,hand_x=0.865,write=True):
    fo=bpy.data.objects[fbx]; tobj=bpy.data.objects[target]
    fbm=bmesh.new(); fbm.from_mesh(fo.data); fbm.faces.ensure_lookup_table(); fbm.verts.ensure_lookup_table(); fuv=fbm.loops.layers.uv.active
    isl=islands(fbm,fuv); M=fo.matrix_world
    tbm=bmesh.new(); tbm.from_mesh(tobj.data); tbm.faces.ensure_lookup_table(); tbm.verts.ensure_lookup_table()
    tuv=tbm.loops.layers.uv.active
    stats={}
    for side,sg in (('L',1),('R',-1)):
        hid=hand_vertex_ids(tobj,side)
        # native hand verts for alignment
        nat_idx=[v.index for v in fbm.verts if sg*(M@v.co).x*S_FBX>hand_x]
        nat=np.array([ (M@fbm.verts[i].co)[:] for i in nat_idx])*S_FBX
        tgt=np.array([tobj.data.vertices[i].co[:] for i in sorted(hid)])
        s,R,t,err=_uvx.align(nat,tgt)
        # source triangles (faces with centroid beyond cut)
        tris=[]; 
        for f in fbm.faces:
            c=(M@f.calc_center_median())*S_FBX
            if sg*c.x<=cut: continue
            ls=list(f.loops)
            for k in range(1,len(ls)-1):
                tri=[ls[0],ls[k],ls[k+1]]
                pos=[Vector(tuple(s*(R@(np.array((M@l.vert.co)[:])*S_FBX))+t)) for l in tri]
                tris.append((pos,[l[fuv].uv.copy() for l in tri],isl[f.index]))
        # BVH per island and global
        allp=[p for tr in tris for p in tr[0]]
        gb=BVHTree.FromPolygons([tuple(p) for p in allp],[(3*i,3*i+1,3*i+2) for i in range(len(tris))])
        byis={}
        for i,tr in enumerate(tris): byis.setdefault(tr[2],[]).append(i)
        isb={}
        for k,ids in byis.items():
            vp=[tuple(p) for i in ids for p in tris[i][0]]
            isb[k]=(BVHTree.FromPolygons(vp,[(3*j,3*j+1,3*j+2) for j in range(len(ids))]),ids)
        nface=0
        for f in tbm.faces:
            if not all(v.index in hid for v in f.verts): continue
            c=f.calc_center_median()
            loc,nrm,ti,d=gb.find_nearest(c)
            if ti is None: continue
            k=tris[ti][2]; bvh,ids=isb[k]
            for l in f.loops:
                loc,nrm,j,d=bvh.find_nearest(l.vert.co)
                pos,uvs,_=tris[ids[j]]
                v0,v1,v2=pos; e0=v1-v0; e1=v2-v0; e2=loc-v0
                d00=e0.dot(e0); d01=e0.dot(e1); d11=e1.dot(e1); d20=e2.dot(e0); d21=e2.dot(e1)
                den=d00*d11-d01*d01 or 1e-9
                bv=(d11*d20-d01*d21)/den; bw=(d00*d21-d01*d20)/den; bu=1-bv-bw
                l[tuv].uv=uvs[0]*bu+uvs[1]*bv+uvs[2]*bw
            nface+=1
        stats[side]=(round(s,3),round(err,4),len(hid),nface,len(tris))
    if write:
        tbm.to_mesh(tobj.data); tobj.data.update()
    tbm.free(); fbm.free()
    return stats
