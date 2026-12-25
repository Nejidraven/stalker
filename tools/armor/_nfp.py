
import bpy,bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
rig=bpy.data.objects['Stalker_Rig']
def build_fp(name,src_suit):
    base=bpy.data.objects['Arms_Mesh']
    x=bpy.data.objects.get(name)
    if x: bpy.data.objects.remove(x,do_unlink=True)
    m=base.copy(); m.data=base.data.copy(); m.name=name; bpy.context.scene.collection.objects.link(m)
    m.hide_set(False); m.hide_viewport=False; m.hide_render=False
    me=m.data
    suit=bpy.data.objects[src_suit]; sme=suit.data
    armor_mat=sme.materials[0]
    bm=bmesh.new(); bm.from_mesh(sme)
    bmesh.ops.triangulate(bm,faces=bm.faces[:])
    bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
    uvl=bm.loops.layers.uv[0]
    keep=[f for f in bm.faces if f.material_index==0 and abs(sum((v.co.x for v in f.verts))/3)>0.2]
    bvh=BVHTree.FromPolygons([v.co.copy() for v in bm.verts],[[v.index for v in f.verts] for f in keep])
    me.materials.append(armor_mat); mi=len(me.materials)-1
    uv0=me.uv_layers[0]
    vg={g.index:g.name for g in m.vertex_groups}
    hv={v.index for v in me.vertices if v.groups and vg[max(v.groups,key=lambda a:a.weight).group].startswith(('Hand','Thumb','Index','Middle','Ring','Pinky'))}
    cnt=0
    for p in me.polygons:
        c=Vector((0,0,0))
        for vi in p.vertices: c+=me.vertices[vi].co
        c/=len(p.vertices)
        s='L' if c.x>=0 else 'R'
        W=Vector(rig.data.bones['LowerArm.'+s].tail_local); E=Vector(rig.data.bones['LowerArm.'+s].head_local); d=(W-E).normalized()
        if not all(i in hv for i in p.vertices):
            p.material_index=mi; cnt+=1
            for li in p.loop_indices:
                co=me.vertices[me.loops[li].vertex_index].co
                loc,nrm,fi,dist=bvh.find_nearest(co)
                f=keep[fi]
                v0,v1,v2=[v.co.copy() for v in f.verts]; us=[l[uvl].uv.copy() for l in f.loops]
                e0=v1-v0; e1=v2-v0; e2=loc-v0
                d00=e0.dot(e0); d01=e0.dot(e1); d11=e1.dot(e1); d20=e2.dot(e0); d21=e2.dot(e1)
                den=d00*d11-d01*d01 or 1e-9
                bv=(d11*d20-d01*d21)/den; bw=(d00*d21-d01*d20)/den; bu=1-bv-bw
                uv0.data[li].uv=us[0]*bu+us[1]*bv+us[2]*bw
    for pl in me.polygons: pl.use_smooth=True
    me.update(); bm.free()
    print(name,'sleeve faces',cnt,'of',len(me.polygons))
    return m
