extends SceneTree
var _t := 0.0
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
func _dump(n: Node, ind: String) -> void:
	var extra := ""
	if n is MeshInstance3D:
		var m := n as MeshInstance3D
		extra = " mesh=%s surf=%d skin=%s skel=%s vis=%s aabb=%s" % [m.mesh.resource_path.get_file() if m.mesh else "-", m.mesh.get_surface_count() if m.mesh else 0, str(m.skin.get_bind_count()) if m.skin else "null", str(m.skeleton), str(m.visible), str(m.mesh.get_aabb().size) if m.mesh else ""]
	if n is Node3D and not (n is Skeleton3D and false):
		extra += " xf_scale=%s" % str((n as Node3D).scale)
	print(ind, n.name, " [", n.get_class(), "]", extra)
	if n is Skeleton3D:
		for c in n.get_children(): _dump(c, ind + "  ")
		return
	for c in n.get_children(): _dump(c, ind + "  ")
func _process(delta: float) -> bool:
	_t += delta
	if _t > 1.0:
		for d in get_nodes_in_group("enemy"):
			print("=== ", d.name)
			_dump(d, "")
		quit()
	return false
