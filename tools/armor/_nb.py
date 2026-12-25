
import sys; sys.path.insert(0,r'C:\Users\User\Documents\stalker-zone\tools\armor')
import bpy,bmesh,importlib,_zone
from mathutils import Vector
sstep=_zone.sstep
def axis_pts(o,xe,xw):
    vs=[v.co.copy() for v in o.data.vertices if v.co.x>0.1 and abs(v.co.z-1.46)<0.16]
    def cen(x):
        s=[v for v in vs if abs(v.x-x)<0.02]
        return Vector((x,sum(v.y for v in s)/len(s),sum(v.z for v in s)/len(s)))
    return cen(0.24),cen(xe),cen(xw)
def build(src,name,xe,xw,glove='MedNew'):
    importlib.reload(_zone)
    o=bpy.data.objects[src]; rig=bpy.data.objects['Stalker_Rig']
    x=bpy.data.objects.get(name)
    if x: bpy.data.objects.remove(x,do_unlink=True)
    m=o.copy(); m.data=o.data.copy(); m.name=name; bpy.context.scene.collection.objects.link(m)
    m.hide_viewport=False; m.hide_render=False; m.location=(0,0,0)
    me=m.data
    pts=axis_pts(o,xe,xw); print('Tpts',[tuple(round(c,3) for c in p) for p in pts])
    ST0,ET0,WT0=pts
    P={}
    for s in ('L','R'):
        P[s]=dict(S=Vector(rig.data.bones['UpperArm.'+s].head_local),E=Vector(rig.data.bones['LowerArm.'+s].head_local),W=Vector(rig.data.bones['LowerArm.'+s].tail_local))
    newco={}; W={}; delmask=set(); armw={}
    for v in me.vertices:
        p=v.co.copy(); sg=1 if p.x>=0 else -1; s='L' if sg>0 else 'R'
        mir=lambda q: Vector((q.x*sg,q.y,q.z))
        ST,ET,WT=mir(ST0),mir(ET0),mir(WT0)
        S,E,Wr=P[s]['S'],P[s]['E'],P[s]['W']
        dT1=(ET-ST); l1t=dT1.length; dT1.normalize(); dT2=(WT-ET); l2t=dT2.length; dT2.normalize()
        dR1=(E-S); l1r=dR1.length; dR1.normalize(); dR2=(Wr-E); l2r=dR2.length; dR2.normalize()
        R1=dT1.rotation_difference(dR1); R2=dT2.rotation_difference(dR2)
        u=(p-ST).dot(dT1); q1=(p-ST)-dT1*u
        u2=(p-ET).dot(dT2); q2=(p-ET)-dT2*u2
        n1=S+dR1*(u*l1r/l1t)+R1@q1
        n2=E+dR2*(u2*l2r/l2t)+R2@q2
        a1=sstep(-0.07,0.07,u2)
        ap=n1*(1-a1)+n2*a1
        rad=(q1.length if u2<=0 else q2.length)
        wa=sstep(0.15,0.09,rad)*sstep(0.12,0.28,abs(p.x))
        newco[v.index]=p*(1-wa)+ap*wa
        armw[v.index]=wa
        w={}
        if wa>0.001:
            w['UpperArm.'+s]=wa*(1-a1); w['LowerArm.'+s]=wa*a1
        if wa<0.999:
            for k,val in _zone._chain_torso(p,s,0.08).items(): w[k]=w.get(k,0)+val*(1-wa)
        top=sorted(((k,q) for k,q in w.items() if q>0.01),key=lambda a:-a[1])[:4]; t=sum(q for k,q in top) or 1
        W[v.index]={k:q/t for k,q in top}
        # hand region (beyond cuff)
        if wa>0.5 and u2>0:
            sw=(newco[v.index]-Wr).dot(dR2)
            if sw>-0.035: delmask.add(v.index)
    for i,c in newco.items(): me.vertices[i].co=c
    for g in rig.data.bones: m.vertex_groups.new(name=g.name)
    gi={g.name:g.index for g in m.vertex_groups}
    for i,w in W.items():
        for k,q in w.items(): m.vertex_groups[gi[k]].add([i],q,'REPLACE')
    bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    dl=bm.verts.layers.deform.verify()
    bmesh.ops.delete(bm,geom=[bm.verts[i] for i in delmask],context='VERTS')
    # remove loose bits
    bm.verts.ensure_lookup_table(); seen=set(); comps=[]
    for v in bm.verts:
        if v in seen: continue
        st=[v]; seen.add(v); c=[]
        while st:
            xx=st.pop(); c.append(xx)
            for e in xx.link_edges:
                q=e.other_vert(xx)
                if q not in seen: seen.add(q); st.append(q)
        comps.append(c)
    print('comps',[len(c) for c in comps])
    bmesh.ops.delete(bm,geom=[v for c in comps if len(c)<200 for v in c],context='VERTS')
    # graft gloves
    g=bpy.data.objects[glove]; gme=g.data
    me.materials.append(gme.materials[1]); mi=len(me.materials)-1
    gnames={gg.index:gg.name for gg in g.vertex_groups}
    gbm=bmesh.new(); gbm.from_mesh(gme); gdl=gbm.verts.layers.deform.verify(); gbm.faces.ensure_lookup_table()
    hand={v.index for v in gme.vertices if v.groups and gnames[max(v.groups,key=lambda a:a.weight).group].startswith(('Hand','Thumb','Index','Middle','Ring','Pinky'))}
    gf=[f for f in gbm.faces if all(v.index in hand for v in f.verts)]
    gv=sorted({v for f in gf for v in f.verts},key=lambda v:v.index); mp={}
    for v in gv:
        nv=bm.verts.new(v.co); mp[v]=nv
        for k,w in v[gdl].items(): nv[dl][gi[gnames[k]]]=w
    for f in gf:
        try:
            nf=bm.faces.new([mp[v] for v in f.verts]); nf.material_index=mi; nf.smooth=True
        except ValueError: pass
    bm.to_mesh(me); bm.free(); gbm.free(); me.update()
    m.parent=rig; m.matrix_parent_inverse=rig.matrix_world.inverted()
    md=m.modifiers.get('Armature') or m.modifiers.new('Armature','ARMATURE'); md.object=rig
    print(name,len(me.vertices),'deleted',len(delmask))
    return m
