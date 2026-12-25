extends SceneTree
var t:=0.0
var pl:Node
func _initialize():
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	pl = level.get_node("Player")
func _process(d):
	t+=d
	if t>0.5 and t<0.6:
		var inv: Object = pl.get_node("WeaponController").get("_inventory")
		inv.call("dev_equip", &"armor", load("res://resources/items/armor_stalker_medium.tres"))
	if t>1.5:
		var sk := pl.get_node("Mesh").find_child("Skeleton3D", true, false)
		for c in sk.get_children():
			if c is MeshInstance3D:
				print(c.name," vis=",c.visible)
				for i in c.mesh.get_surface_count():
					print("  s",i,c.mesh.surface_get_material(i)," ovr=",c.get_surface_override_material(i)," act=",c.get_active_material(i))
		var fa := pl.get_node("FpArms")
		for c in fa.find_children("*","MeshInstance3D",true,false):
			print("FP ",c.name," vis=",c.visible)
			for i in c.mesh.get_surface_count():
				print("  s",i,c.mesh.surface_get_material(i)," ovr=",c.get_surface_override_material(i))
		quit()
	return false
