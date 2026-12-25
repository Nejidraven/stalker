
import bpy, bmesh, math, collections
from mathutils import Vector

def sstep(a,b,x):
    if a==b: return 1.0 if x>=b else 0.0
    t=max(0.0,min(1.0,(x-a)/(b-a))); return t*t*(3-2*t)

def _seg(rig,n):
    b=rig.data.bones[n]; return Vector(b.head_local),Vector(b.tail_local)
def _dseg(p,a,b):
    ab=b-a; t=max(0,min(1,(p-a).dot(ab)/ab.length_squared)); return (p-(a+ab*t)).length
def _poly_param(p,pts):
    best=None; cum=0.0
    for a,b in zip(pts[:-1],pts[1:]):
        ab=b-a; l=ab.length; tt=(p-a).dot(ab)/(l*l); tc=max(0,min(1,tt)); q=a+ab*tc; d=(p-q).length
        L=cum+tc*l
        if tt<0 and cum==0.0: L=tt*l   # before start -> negative
        if best is None or d<best[0]: best=(d,L)
        cum+=l
    return best

def zone_weights(obj, rig, keep=frozenset(), BW=0.08):
    me=obj.data
    arm={}
    for s in ('L','R'):
        arm[s]=dict(
            segs=[_seg(rig,n+'.'+s) for n in ('UpperArm','LowerArm','Hand')],
            pts=[Vector(rig.data.bones['UpperArm.'+s].head_local),Vector(rig.data.bones['LowerArm.'+s].head_local),
                 Vector(rig.data.bones['Hand.'+s].head_local),Vector(rig.data.bones['Hand.'+s].tail_local)])
    tseg=(Vector((0,0,0.9)),Vector((0,0,1.5)))
    out={}
    for v in me.vertices:
        if v.index in keep: continue
        p=v.co; w=collections.defaultdict(float)
        s='L' if p.x>0 else 'R'
        da=min(_dseg(p,a,b) for a,b in arm[s]['segs']); dt=_dseg(p,*tseg)
        dfa=min(_dseg(p,a,b) for a,b in arm[s]['segs'][1:])
        r=(da/0.085)/max(dt/0.21,1e-6)
        is_arm = abs(p.x)>0.15 and 0.62<p.z<1.58 and da<0.15 and r<1.0 and (dfa<0.10 or p.z>1.12)
        if is_arm:
            d,L=_poly_param(p,arm[s]['pts'])
            l1=(arm[s]['pts'][1]-arm[s]['pts'][0]).length; l2=l1+(arm[s]['pts'][2]-arm[s]['pts'][1]).length
            a1=sstep(l1-BW,l1+BW,L); a2=sstep(l2-BW,l2+BW,L)
            up=(1-a1); lo=a1*(1-a2); hd=a1*a2
            sh=sstep(0.0,-0.12,L)*0.6
            dj=(p-arm[s]['pts'][0]).length
            c=sstep(0.16,0.05,dj)*0.85
            arm_share=1-c
            w['UpperArm.'+s]+=up*(1-sh)*arm_share; w['Shoulder.'+s]+=up*sh*arm_share
            w['LowerArm.'+s]+=lo*arm_share; w['Hand.'+s]+=hd*arm_share
            # torso share by height
            z=p.z
            tz={'Chest':sstep(1.242-BW,1.242+BW,z)*(1-sstep(1.494-BW,1.494+BW,z)),'Spine':(1-sstep(1.242-BW,1.242+BW,z))}
            for k,val in tz.items(): w[k]+=val*c
        else:
            z=p.z
            # spine chain by height
            hips_sp=sstep(1.008-BW,1.008+BW,z); sp_ch=sstep(1.242-BW,1.242+BW,z); ch_nk=sstep(1.494-0.06,1.494+0.06,z); nk_hd=sstep(1.62-0.04,1.62+0.04,z)
            chain={'Hips':1-hips_sp,'Spine':hips_sp*(1-sp_ch),'Chest':sp_ch*(1-ch_nk),'Neck':ch_nk*(1-nk_hd),'Head':nk_hd}
            leg=sstep(0.97,0.66,z)
            if leg>0:
                ul_ll=sstep(0.436-0.09,0.436+0.09,z)  # 1 above
                ll_ft=sstep(0.139-0.06,0.139+0.06,z)
                ul=ul_ll; ll=(1-ul_ll)*ll_ft; ft=(1-ul_ll)*(1-ll_ft)
                w['UpperLeg.'+s]+=leg*ul; w['LowerLeg.'+s]+=leg*ll; w['Foot.'+s]+=leg*ft
            dj=(p-arm[s]['pts'][0]).length
            kk=sstep(0.15,0.04,dj)*0.85 if (abs(p.x)>0.1 and z>1.3) else 0.0
            for k,val in chain.items(): w[k]+=val*(1-leg)*(1-kk)
            if kk>0: w['UpperArm.'+s]+=kk
        top=sorted(((k,x) for k,x in w.items() if x>0.01),key=lambda a:-a[1])[:4]
        t=sum(x for k,x in top) or 1.0
        out[v.index]={k:x/t for k,x in top}
    return out

def apply_weights(obj,W,clear_all_non_keep=True):
    for i,ws in W.items():
        for g in list(obj.data.vertices[i].groups): obj.vertex_groups[g.group].remove([i])
        for k,x in ws.items():
            if k not in obj.vertex_groups: obj.vertex_groups.new(name=k)
            obj.vertex_groups[k].add([i],x,'REPLACE')

def merge_split(obj,dist=1e-5):
    bm=bmesh.new(); bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=dist)
    bm.to_mesh(obj.data); bm.free(); obj.data.update()

def zone_labels(obj,rig,keep=frozenset()):
    me=obj.data; lab={}
    arm={}
    for s in ('L','R'):
        arm[s]=[_seg(rig,n+'.'+s) for n in ('UpperArm','LowerArm','Hand')]
    tseg=(Vector((0,0,0.9)),Vector((0,0,1.5)))
    for v in me.vertices:
        p=v.co; s='L' if p.x>0 else 'R'
        if v.index in keep: lab[v.index]='H'+s; continue
        da=min(_dseg(p,a,b) for a,b in arm[s]); dt=_dseg(p,*tseg); dfa=min(_dseg(p,a,b) for a,b in arm[s][1:])
        r=(da/0.085)/max(dt/0.21,1e-6)
        dj=(p-Vector(rig.data.bones['UpperArm.'+s].head_local)).length
        if abs(p.x)>0.15 and 0.62<p.z<1.58 and da<0.15 and r<1.0 and dj>0.10 and (dfa<0.10 or p.z>1.12): lab[v.index]='A'+s
        elif p.z<0.80: lab[v.index]='G'+s
        else: lab[v.index]='T'
    return lab

def split_zones(obj,lab):
    bm=bmesh.new(); bm.from_mesh(obj.data); bm.edges.ensure_lookup_table()
    def grp(l): return 'T' if l=='T' else l
    ed=[]
    for e in bm.edges:
        a,b=lab[e.verts[0].index],lab[e.verts[1].index]
        if a==b: continue
        pair={a,b}
        if pair in ({'GL','T'},{'GR','T'}): continue
        if pair in ({'AL','HL'},{'AR','HR'}): continue
        ed.append(e)
    n=len(bm.verts)
    bmesh.ops.split_edges(bm,edges=ed)
    bm.to_mesh(obj.data); bm.free(); obj.data.update()
    return len(ed),len(obj.data.vertices)-n

def edge_stretch(obj,rig,acts,keep=frozenset(),minlen=0.006):
    import _wfix
    I=_wfix._idle2.I; I.init(); me=obj.data
    pairs=[(e.vertices[0],e.vertices[1],(me.vertices[e.vertices[0]].co-me.vertices[e.vertices[1]].co).length) for e in me.edges]
    pairs=[p for p in pairs if p[2]>minlen and p[0] not in keep and p[1] not in keep]
    worst={}
    for an in acts:
        rig.animation_data.action=bpy.data.actions[an]
        for fr in _wfix.sample_frames(an):
            bpy.context.scene.frame_set(fr); I.upd()
            ev=obj.evaluated_get(bpy.context.evaluated_depsgraph_get()); em=ev.to_mesh(); co=[v.co.copy() for v in em.vertices]
            for a,b,r0 in pairs:
                r=(co[a]-co[b]).length/r0; dev=max(r,1/max(r,1e-3))
                if dev>worst.get((a,b),0): worst[(a,b)]=dev
            ev.to_mesh_clear()
    return worst

def split_and_fix(obj,lab):
    bm=bmesh.new(); bm.from_mesh(obj.data); bm.verts.ensure_lookup_table(); bm.edges.ensure_lookup_table()
    ids={'T':0,'AL':1,'AR':2,'GL':3,'GR':4,'HL':5,'HR':6}
    lay=bm.verts.layers.int.new('zl'); dl=bm.verts.layers.deform.verify()
    for v in bm.verts: v[lay]=ids[lab[v.index]]
    inv={v:k for k,v in ids.items()}
    def mergeable(a,b):
        pr={inv[a],inv[b]}
        return pr in ({'GL','T'},{'GR','T'},{'AL','HL'},{'AR','HR'})
    ed=[e for e in bm.edges if e.verts[0][lay]!=e.verts[1][lay] and not mergeable(e.verts[0][lay],e.verts[1][lay])]
    bmesh.ops.split_edges(bm,edges=ed)
    fixed=0; shared=0
    for f in list(bm.faces):
        ls=[v[lay] for v in f.verts]
        if len(set(ls))==1: continue
        # majority label with merge-awareness
        cnt=collections.Counter(ls); maj=cnt.most_common(1)[0][0]
        majv=[v for v in f.verts if v[lay]==maj or mergeable(v[lay],maj)]
        for v in f.verts:
            if v in majv: continue
            if len(v.link_faces)>1:
                shared+=1
                lbl=v[lay]
                v=bmesh.utils.face_vert_separate(f,v); v[lay]=lbl
            acc=collections.defaultdict(float)
            for m in majv:
                for g,w in m[dl].items(): acc[g]+=w/len(majv)
            v[dl].clear()
            for g,w in acc.items(): v[dl][g]=w
            fixed+=1
    bm.to_mesh(obj.data); bm.free(); obj.data.update()
    return len(ed),fixed,shared


def _chain_torso(p,s,BW=0.08):
    z=p.z; w=collections.defaultdict(float)
    hips_sp=sstep(1.008-BW,1.008+BW,z); sp_ch=sstep(1.242-BW,1.242+BW,z); ch_nk=sstep(1.494-0.06,1.494+0.06,z); nk_hd=sstep(1.62-0.04,1.62+0.04,z)
    chain={'Hips':1-hips_sp,'Spine':hips_sp*(1-sp_ch),'Chest':sp_ch*(1-ch_nk),'Neck':ch_nk*(1-nk_hd),'Head':nk_hd}
    leg=sstep(0.97,0.66,z)
    if leg>0:
        ul_ll=sstep(0.436-0.09,0.436+0.09,z); ll_ft=sstep(0.139-0.06,0.139+0.06,z)
        w['UpperLeg.'+s]+=leg*ul_ll; w['LowerLeg.'+s]+=leg*(1-ul_ll)*ll_ft; w['Foot.'+s]+=leg*(1-ul_ll)*(1-ll_ft)
    for k,val in chain.items(): w[k]+=val*(1-leg)
    return w

def cont_weights(obj,rig,keep=frozenset(),BW=0.08):
    me=obj.data
    arm={}
    for s in ('L','R'):
        arm[s]=dict(segs=[_seg(rig,n+'.'+s) for n in ('UpperArm','LowerArm','Hand')],
            pts=[Vector(rig.data.bones['UpperArm.'+s].head_local),Vector(rig.data.bones['LowerArm.'+s].head_local),
                 Vector(rig.data.bones['Hand.'+s].head_local),Vector(rig.data.bones['Hand.'+s].tail_local)])
    tseg=(Vector((0,0,0.9)),Vector((0,0,1.5)))
    cache={}; out={}
    for v in me.vertices:
        if v.index in keep: continue
        p=v.co; key=(round(p.x,5),round(p.y,5),round(p.z,5))
        if key in cache: out[v.index]=cache[key]; continue
        s='L' if p.x>=0 else 'R'
        da=min(_dseg(p,a,b) for a,b in arm[s]['segs']); dt=_dseg(p,*tseg)
        dfa=min(_dseg(p,a,b) for a,b in arm[s]['segs'][1:])
        rr=(da/0.085)/max(dt/0.21,1e-6)
        a=1-sstep(0.75,1.25,rr)
        a*=sstep(0.10,0.20,abs(p.x))*sstep(0.58,0.66,p.z)*(1-sstep(1.56,1.62,p.z))*(1-sstep(0.12,0.17,da))
        if p.z<1.12: a*=(1-sstep(0.09,0.13,dfa))
        wt=_chain_torso(p,s,BW)
        w=collections.defaultdict(float)
        if a>0.001:
            pts=arm[s]['pts']
            d,L=_poly_param(p,pts)
            l1=(pts[1]-pts[0]).length; l2=l1+(pts[2]-pts[1]).length
            a1=sstep(l1-BW,l1+BW,L); a2=sstep(l2-BW,l2+BW,L)
            up=(1-a1); lo=a1*(1-a2); hd=a1*a2
            sh=sstep(0.0,-0.12,L)*0.6
            dj=(p-pts[0]).length; c=sstep(0.16,0.05,dj)*0.85
            wa=collections.defaultdict(float)
            wa['UpperArm.'+s]+=up*(1-sh); wa['Shoulder.'+s]+=up*sh; wa['LowerArm.'+s]+=lo; wa['Hand.'+s]+=hd
            for k,x in wa.items(): w[k]+=a*(1-c)*x
            for k,x in wt.items(): w[k]+=a*c*x
        else:
            dj=(p-arm[s]['pts'][0]).length
            kk=sstep(0.15,0.04,dj)*0.85 if (abs(p.x)>0.1 and p.z>1.3) else 0.0
            for k,x in wt.items(): w[k]+=x*(1-kk)
            if kk>0: w['UpperArm.'+s]+=kk
        if a>0.001 and a<1:
            for k,x in wt.items(): w[k]+=(1-a)*x
        top=sorted(((k,x) for k,x in w.items() if x>0.01),key=lambda q:-q[1])[:4]; t=sum(x for k,x in top) or 1.0
        out[v.index]=cache[key]={k:x/t for k,x in top}
    return out


def a_cont(p,rig,arm,tseg):
    s='L' if p.x>=0 else 'R'
    da=min(_dseg(p,a,b) for a,b in arm[s]['segs']); dt=_dseg(p,*tseg)
    dfa=min(_dseg(p,a,b) for a,b in arm[s]['segs'][1:])
    rr=(da/0.085)/max(dt/0.21,1e-6)
    a=1-sstep(0.75,1.25,rr)
    a*=sstep(0.10,0.20,abs(p.x))*sstep(0.58,0.66,p.z)*(1-sstep(1.56,1.62,p.z))*(1-sstep(0.12,0.17,da))
    if p.z<1.12: a*=(1-sstep(0.09,0.13,dfa))
    dj=(p-arm[s]['pts'][0]).length
    if dj<0.10: a=0.0
    return a

def cut_and_cap(obj,rig,keep_mat=1,verbose=True):
    me=obj.data
    arm={}
    for s in ('L','R'):
        arm[s]=dict(segs=[_seg(rig,n+'.'+s) for n in ('UpperArm','LowerArm','Hand')],
            pts=[Vector(rig.data.bones['UpperArm.'+s].head_local),Vector(rig.data.bones['LowerArm.'+s].head_local),
                 Vector(rig.data.bones['Hand.'+s].head_local),Vector(rig.data.bones['Hand.'+s].tail_local)])
    tseg=(Vector((0,0,0.9)),Vector((0,0,1.5)))
    bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
    glove=set()
    for f in bm.faces:
        if f.material_index==keep_mat:
            for v in f.verts: glove.add(v.index)
    # merge coincident non-glove verts (UV seam duplicates) so shells are topologically continuous
    ng=[v for v in bm.verts if v.index not in glove]
    bmesh.ops.remove_doubles(bm,verts=ng,dist=1e-5)
    bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
    glove2=set()
    for f in bm.faces:
        if f.material_index==keep_mat:
            for v in f.verts: glove2.add(v)
    cls={}
    for v in bm.verts:
        p=v.co
        if v in glove2: cls[v]='A'+('L' if p.x>=0 else 'R'); continue
        if a_cont(p,rig,arm,tseg)>0.5: cls[v]='A'+('L' if p.x>=0 else 'R')
        elif p.z<0.80 and abs(p.x)>0.004: cls[v]='G'+('L' if p.x>=0 else 'R')
        else: cls[v]='T'
    def ok(a,b):
        if a==b: return True
        return {a,b} in ({'GL','T'},{'GR','T'})
    bridge=[f for f in bm.faces if not all(ok(cls[f.verts[0]],cls[v]) for v in f.verts)]
    # also cut faces whose verts connect different same-side classes
    vdel=set(v for f in bridge for v in f.verts)
    bmesh.ops.delete(bm,geom=bridge,context='FACES_ONLY')
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
    bm.edges.ensure_lookup_table()
    bedges=[e for e in bm.edges if len(e.link_faces)==1 and e.verts[0] in vdel and e.verts[1] in vdel and e.verts[0].is_valid and e.verts[1].is_valid]
    res=bmesh.ops.holes_fill(bm,edges=bedges,sides=4000)
    newf=res['faces']
    for f in newf: f.smooth=True
    # classes of surviving verts for weighting
    clsmap={v.index:cls[v] for v in bm.verts if v in cls}
    bm.to_mesh(me); bm.free(); me.update()
    if verbose: print('bridge faces',len(bridge),'boundary edges',len(bedges),'cap faces',len(newf))
    return clsmap

def class_weights(obj,rig,clsmap,keep):
    me=obj.data; W={}
    arm={}
    for s in ('L','R'):
        arm[s]=dict(pts=[Vector(rig.data.bones['UpperArm.'+s].head_local),Vector(rig.data.bones['LowerArm.'+s].head_local),
                 Vector(rig.data.bones['Hand.'+s].head_local),Vector(rig.data.bones['Hand.'+s].tail_local)])
    BW=0.08
    for v in me.vertices:
        if v.index in keep: continue
        p=v.co; s='L' if p.x>=0 else 'R'; c=clsmap.get(v.index,'T'); w=collections.defaultdict(float)
        if c.startswith('A'):
            pts=arm[s]['pts']; d,L=_poly_param(p,pts)
            l1=(pts[1]-pts[0]).length; l2=l1+(pts[2]-pts[1]).length
            a1=sstep(l1-BW,l1+BW,L); a2=sstep(l2-BW,l2+BW,L); sh=sstep(0.0,-0.12,L)*0.6
            w['UpperArm.'+s]+=(1-a1)*(1-sh); w['Shoulder.'+s]+=(1-a1)*sh; w['LowerArm.'+s]+=a1*(1-a2); w['Hand.'+s]+=a1*a2
        else:
            for k,x in _chain_torso(p,s,BW).items(): w[k]+=x
            dj=(p-arm[s]['pts'][0]).length
            if abs(p.x)>0.1 and p.z>1.3 and dj<0.15:
                kk=sstep(0.15,0.10,dj)*0.85
                for k in list(w): w[k]*=(1-kk)
                w['UpperArm.'+s]+=kk
        top=sorted(((k,x) for k,x in w.items() if x>0.01),key=lambda q:-q[1])[:4]; t=sum(x for k,x in top) or 1.0
        W[v.index]={k:x/t for k,x in top}
    return W
