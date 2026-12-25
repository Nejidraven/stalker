# Родные кисти модели (для NPC) вместо перчаток донора.
import bpy, bmesh, numpy as np
from mathutils import Vector, Matrix
from mathutils.kdtree import KDTree
import _uvx

def native(suit, src, xw, donor='MedNew', scale=0.9):
    o = bpy.data.objects[suit]; me = o.data
    s = bpy.data.objects[src]; d = bpy.data.objects[donor]
    names = {g.index: g.name for g in d.vertex_groups}
    stub = len(me.materials) - 1   # грань перчатки донора
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == stub], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    dl = bm.verts.layers.deform.verify(); uv = bm.loops.layers.uv.active
    gi = {g.name: g.index for g in o.vertex_groups}
    sbm = bmesh.new(); sbm.from_mesh(s.data); suv = sbm.loops.layers.uv.active
    for sg in (1, -1):
        dv = [v for v in d.data.vertices if v.co.x * sg > 0 and v.groups
              and names[max(v.groups, key=lambda a: a.weight).group].startswith(_uvx.HANDG)]
        kd = KDTree(len(dv))
        for i, v in enumerate(dv):
            kd.insert(v.co, i)
        kd.balance()
        faces = [f for f in sbm.faces if all(v.co.x * sg > xw - 0.035 and v.co.z > 1.2 for v in f.verts)]
        verts = sorted({v for f in faces for v in f.verts}, key=lambda v: v.index)
        # T-поза -> поза рига: пальцы вдоль -Z, большой палец вперёд (-Y), ладонь к телу
        L = 'L' if sg > 0 else 'R'
        wrist = Vector(bpy.data.objects['Stalker_Rig'].data.bones['LowerArm.' + L].tail_local)
        ring = [v.co for v in verts if abs(v.co.x * sg - xw) < 0.015] or [v.co for v in verts]
        base = Vector((xw * sg, (max(c.y for c in ring) + min(c.y for c in ring)) / 2,
                       (max(c.z for c in ring) + min(c.z for c in ring)) / 2))
        Rm = Matrix(((0, 0, sg), (0, 1, 0), (-sg, 0, 0)))
        src_len = max(v.co.x * sg for v in verts) - xw
        don_len = wrist.z - min(v.co.z for v in dv)
        print('hand', L, len(verts), 'длина', round(src_len, 3), 'донор', round(don_len, 3))
        mp = {}
        for v in verts:
            rel = Rm @ (v.co - base)
            nv = bm.verts.new(wrist + rel * scale); mp[v] = nv
            if v.co.x * sg <= xw:
                nv[dl][gi['LowerArm.' + L]] = 1.0
                continue
            w = {}
            # веса берём у донора по той же доле длины кисти: пальцы скелета короче
            for _, i, dist in kd.find_n(wrist + rel * (don_len / src_len), 3):
                q = 1.0 / max(dist, 1e-4)
                for g in dv[i].groups:
                    w[names[g.group]] = w.get(names[g.group], 0.0) + g.weight * q
            top = sorted(w.items(), key=lambda a: -a[1])[:4]; total = sum(a for _, a in top)
            for n, a in top:
                nv[dl][gi[n]] = a / total
        for f in faces:
            try:
                nf = bm.faces.new([mp[v] for v in f.verts])
            except ValueError:
                continue
            nf.smooth = True; nf.material_index = 0
            for a, b in zip(nf.loops, f.loops):
                a[uv].uv = b[suv].uv
    bm.to_mesh(me); bm.free(); sbm.free(); me.update()
