
import sys; sys.path.insert(0,r'C:\Users\User\Documents\stalker-zone\tools\armor')
import bpy, bmesh, math, collections, json
import _idle2
I=_idle2.I
ACTS=['idle_rifle_loop','walk_rifle_loop','run_rifle_loop','idle_machine_gun_loop','idle_shotgun_loop','walk_shotgun_loop']
def sample_frames(a):
    n=bpy.data.actions[a].frame_range; return [int(n[0]),int((n[0]+n[1])/2),int(n[1])-1]
def stretch_map(obj,acts=ACTS,skip_mats=()):
    rig=I.rig; rest=obj.data; res=collections.defaultdict(float)
    pairs=[(e.vertices[0],e.vertices[1],(rest.vertices[e.vertices[0]].co-rest.vertices[e.vertices[1]].co).length) for e in rest.edges]
    pairs=[p for p in pairs if p[2]>0.006]
    for an in acts:
        rig.animation_data.action=bpy.data.actions[an]
        for fr in sample_frames(an):
            bpy.context.scene.frame_set(fr); I.upd()
            dg=bpy.context.evaluated_depsgraph_get(); ev=obj.evaluated_get(dg); me=ev.to_mesh()
            co=[v.co.copy() for v in me.vertices]
            for a,b,r0 in pairs:
                r=(co[a]-co[b]).length/r0
                dev=max(r,1/max(r,1e-3))
                if dev>res[a]: res[a]=dev
                if dev>res[b]: res[b]=dev
            ev.to_mesh_clear()
    return res
def hand_verts(obj):
    me=obj.data
    return set(v for p in me.polygons if p.material_index==1 for v in p.vertices)
def smooth_weights(obj,verts,iters=1,strength=0.6,max_inf=4):
    bm=bmesh.new(); bm.from_mesh(obj.data); bm.verts.ensure_lookup_table()
    names={g.index:g.name for g in obj.vertex_groups}
    W=[]
    for v in obj.data.vertices:
        W.append({g.group:g.weight for g in v.groups})
    for _ in range(iters):
        newW={}
        for vi in verts:
            nb=[e.other_vert(bm.verts[vi]).index for e in bm.verts[vi].link_edges]
            acc=collections.defaultdict(float)
            for g,w in W[vi].items(): acc[g]+=w*(1-strength)
            for n in nb:
                for g,w in W[n].items(): acc[g]+=w*strength/len(nb)
            top=sorted(acc.items(),key=lambda x:-x[1])[:max_inf]
            s=sum(w for _,w in top) or 1
            newW[vi]={g:w/s for g,w in top}
        for vi,wd in newW.items(): W[vi]=wd
    # write back
    for vi in verts:
        for g in obj.vertex_groups: 
            try: g.remove([vi])
            except: pass
        for gi,w in W[vi].items(): obj.vertex_groups[gi].add([vi],w,'REPLACE')
    bm.free()
def fix(obj,thresh=1.4,rounds=6,protect_hands=True,grow=1,strength=0.6):
    hv=hand_verts(obj) if protect_hands else set()
    bm=bmesh.new(); bm.from_mesh(obj.data); bm.verts.ensure_lookup_table()
    log=[]
    for r in range(rounds):
        sm=stretch_map(obj)
        bad=set(v for v,d in sm.items() if d>thresh and v not in hv)
        log.append((len(bad),round(max([d for v,d in sm.items() if v not in hv]),2)))
        if not bad: break
        S=set(bad)
        for _ in range(grow):
            S|=set(e.other_vert(bm.verts[v]).index for v in list(S) for e in bm.verts[v].link_edges)
        S-=hv
        smooth_weights(obj,S,iters=2,strength=strength)
    bm.free()
    return log

def cleanup_arms(obj):
    names={g.index:g.name for g in obj.vertex_groups}
    idx={n:i for i,n in names.items()}
    changed=0
    for v in obj.data.vertices:
        w={names[g.group]:g.weight for g in v.groups}
        if not w: continue
        for s in 'LR':
            arm=[n for n in w if n.endswith('.'+s) and (n.startswith(('UpperArm','LowerArm','Hand','Thumb','Index','Middle','Ring','Pinky','Shoulder')))]
            asum=sum(w[n] for n in arm)
            if asum<0.45: continue
            low=sum(w.get(n,0) for n in arm if n.startswith(('LowerArm','Hand','Thumb','Index','Middle','Ring','Pinky')))
            kill=['Spine','Hips','UpperLeg.L','UpperLeg.R','LowerLeg.L','LowerLeg.R','Foot.L','Foot.R','Toes.L','Toes.R']
            if low>=0.5: kill+=['Chest','Neck','Head']
            # чужая рука
            o='R' if s=='L' else 'L'
            kill+=[n for n in w if n.endswith('.'+o)]
            ch=False
            for n in kill:
                if n in w and w[n]>0: 
                    obj.vertex_groups[idx[n]].remove([v.index]); del w[n]; ch=True
            if ch:
                tot=sum(w.values()) or 1
                for n,x in w.items(): obj.vertex_groups[idx[n]].add([v.index],x/tot,'REPLACE')
                changed+=1
            break
    return changed

from mathutils import Vector
def _seg_dist(p,a,b):
    ab=b-a; t=max(0,min(1,(p-a).dot(ab)/max(ab.length_squared,1e-9))); return (p-(a+ab*t)).length
def reassign_mixed(obj,zmax=1.38,arm_r=0.075,torso_r=0.20,verbose=False):
    rig=bpy.data.objects['Stalker_Rig']; B=rig.data.bones
    H=lambda n: Vector(B[n].head_local)
    segs={'L':[(H('UpperArm.L'),H('LowerArm.L')),(H('LowerArm.L'),H('Hand.L')),(H('Hand.L'),Vector(B['Hand.L'].tail_local))],
          'R':[(H('UpperArm.R'),H('LowerArm.R')),(H('LowerArm.R'),H('Hand.R')),(H('Hand.R'),Vector(B['Hand.R'].tail_local))]}
    tors=[(H('Hips'),H('Spine')),(H('Spine'),H('Chest')),(H('Chest'),H('Neck'))]
    names={g.index:g.name for g in obj.vertex_groups}; idx={n:i for i,n in names.items()}
    ARMP=('UpperArm','LowerArm','Hand','Thumb','Index','Middle','Ring','Pinky','Shoulder')
    TORS=('Spine','Hips','Chest')
    n_arm=n_t=0
    for v in obj.data.vertices:
        if v.co.z>zmax: continue
        w={names[g.group]:g.weight for g in v.groups}
        s='L' if v.co.x>0 else 'R'
        a=sum(x for n,x in w.items() if n.endswith('.'+s) and n.startswith(ARMP))
        t=sum(x for n,x in w.items() if n in TORS)
        if a<0.1 or t<0.1: continue
        da=min(_seg_dist(v.co,x,y) for x,y in segs[s])/arm_r
        dt=min(_seg_dist(v.co,x,y) for x,y in tors)/torso_r
        if da<dt:
            kill=[n for n in w if n in TORS or n in ('Neck','Head')]; n_arm+=1
        else:
            kill=[n for n in w if n.endswith('.'+s) and n.startswith(ARMP)]; n_t+=1
        for n in kill:
            obj.vertex_groups[idx[n]].remove([v.index]); del w[n]
        tot=sum(w.values()) or 1
        for n,x in w.items(): obj.vertex_groups[idx[n]].add([v.index],x/tot,'REPLACE')
    return n_arm,n_t
