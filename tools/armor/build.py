# Новая броня одним вызовом из Blender:
#   exec(open(r"...\tools\armor\build.py",encoding="utf-8").read())
#   build_armor(r"путь\armor.fbx", "heavy")
import bpy, sys
TOOLS = r"C:\Users\User\Documents\stalker-zone\tools\armor"
ASSETS = r"C:\Users\User\Documents\stalker-zone\assets"
sys.path.insert(0, TOOLS)
import _nb, _finish, _nfp, _uvt, _fixhead, _exp, _hands
HAND = ('Hand', 'Thumb', 'Index', 'Middle', 'Ring', 'Pinky')

def _hands_to(name, slot):
    o = bpy.data.objects[name]
    vg = {g.index: g.name for g in o.vertex_groups}
    h = {v.index for v in o.data.vertices if v.groups and vg[max(v.groups, key=lambda a: a.weight).group].startswith(HAND)}
    for p in o.data.polygons:
        if all(i in h for i in p.vertices):
            p.material_index = slot

def build_armor(fbx, name, xe=None, xw=None, export=True, overwrite=False, npc=False):
    """fbx: T-поза. xe, xw: x локтя и запястья, по умолчанию оценка по размаху рук."""
    out = [f"{ASSETS}\\enemy_{name}.glb", f"{ASSETS}\\armor_{name}_arms.glb"]
    import os
    if export and not overwrite and any(map(os.path.exists, out)):
        raise RuntimeError("такие glb уже есть, нужен overwrite=True")
    raw, src, suit, fp = (f"A_{name}_{s}" for s in ("fbx", "src", "suit", "fp"))
    for n in (raw, src, suit, fp):
        if n in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[n], do_unlink=True)
    sc = bpy.context.scene
    fps = sc.render.fps
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_scene.fbx(filepath=fbx)
    sc.render.fps = fps  # импорт FBX ставит 30
    r = [o for o in bpy.context.selected_objects if o.type == 'MESH'][0]
    r.name = raw
    s = r.copy(); s.data = r.data.copy(); s.name = src
    sc.collection.objects.link(s)
    bpy.ops.object.select_all(action='DESELECT')
    s.select_set(True); bpy.context.view_layer.objects.active = s
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    k = 1.868 / max(v.co.z for v in s.data.vertices)
    s.scale = (k, k, k)
    bpy.ops.object.transform_apply(scale=True)
    if xw is None:
        xw = round(max(v.co.x for v in s.data.vertices) - 0.19, 2)
    if xe is None:
        xe = round(xw - 0.26, 2)
    _nb.build(src, suit, xe, xw)
    if npc:
        _hands.native(suit, src, xw)  # свои кисти персонажа
    _finish.finish(suit, raw, transfer=not npc)
    for f in bpy.data.objects[suit].data.polygons:
        f.material_index = 0  # весь костюм, включая манжеты, на материале брони
    _fixhead.fixhead2(suit)
    _fixhead.fixtorso(suit)
    if npc:  # неигровой персонаж: только меш на общем скелете, анимации берутся из игры
        if export:
            _exp.A = ASSETS + "\\"
            _exp.export(f"npc_{name}.glb", suit, anims=False)
        for n in (raw, src, suit):
            bpy.data.objects[n].hide_set(True)
        print("npc", name, "xe", xe, "xw", xw, "faces", len(bpy.data.objects[suit].data.polygons))
        return
    _nfp.build_fp(fp, suit)
    _hands_to(fp, 1)
    _uvt.transfer(fp, raw)
    if export:
        _exp.A = ASSETS + "\\"
        _exp.export(f"enemy_{name}.glb", suit)
        _exp.export(f"armor_{name}_arms.glb", fp, anims=False)
    for n in (raw, src, suit, fp):
        bpy.data.objects[n].hide_set(True)
    print("xe", xe, "xw", xw, "suit faces", len(bpy.data.objects[suit].data.polygons))
