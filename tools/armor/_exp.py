
import bpy,shutil,os
A='C:/Users/User/Documents/stalker-zone/assets/'
def export(glb,meshname,rename=None,anims=True):
    p=A+glb
    if os.path.exists(p) and not os.path.exists(p+'.bak_grip'): shutil.copy(p,p+'.bak_grip')
    o=bpy.data.objects[meshname]; rig=bpy.data.objects['Stalker_Rig']
    old=(o.name,o.hide_viewport,o.hide_render,o.hide_get())
    for x in bpy.data.objects: x.select_set(False)
    o.hide_viewport=False; o.hide_render=False; o.hide_set(False)
    if rename: o.name=rename
    o.select_set(True); rig.select_set(True); bpy.context.view_layer.objects.active=rig
    kw=dict(filepath=p,export_format='GLB',use_selection=True,export_yup=True,export_skins=True,export_animations=anims)
    if anims: kw['export_animation_mode']='ACTIONS'
    bpy.ops.export_scene.gltf(**kw)
    o.name=old[0]; o.hide_viewport=old[1]; o.hide_render=old[2]; o.hide_set(old[3])
    return os.path.getsize(p)
