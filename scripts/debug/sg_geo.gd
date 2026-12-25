extends SceneTree
var _t := 0.0
var _done := false
var _player: Node
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done:
		_done = true
		_player.call("_set_view", true, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w := load("res://resources/items/shotgun.tres") as Resource
		inv.call("dev_equip", &"primary", w)
		wc.call("equip", w)
	if _t >= 1.5:
		var holder: Node3D = wc_holder()
		for m in holder.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var ab: AABB = holder.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb() if false else AABB()
			var xf: Transform3D = holder.global_transform.affine_inverse() * mi.global_transform
			var a := mi.get_aabb()
			var mn := Vector3(1e9, 1e9, 1e9); var mx := Vector3(-1e9, -1e9, -1e9)
			for i in 8:
				var c: Vector3 = xf * a.get_endpoint(i)
				mn = mn.min(c); mx = mx.max(c)
			print("M ", holder.get_path_to(mi), " min=", mn, " max=", mx)
			if mi.name == "SG_export":
				print("XF basis=", xf.basis, " scale=", xf.basis.get_scale(), " origin=", xf.origin, " globalscale=", mi.global_transform.basis.get_scale())
				var tpm: Node3D = wc_tp()
				if tpm != null:
					var tmi := tpm.find_child("SG_export", true, false) as Node3D
					print("TPXF scale=", tmi.global_transform.basis.get_scale() if tmi != null else "none", " tpmodel_scale=", tpm.global_transform.basis.get_scale())
				var sl := {}
				for si in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(si)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					for v in vs:
						var p: Vector3 = xf * v
						var key := int(floor(p.z / 0.04))
						if not sl.has(key):
							sl[key] = [p.x, p.x, p.y, p.y, 0]
						var e: Array = sl[key]
						e[0] = minf(e[0], p.x); e[1] = maxf(e[1], p.x); e[2] = minf(e[2], p.y); e[3] = maxf(e[3], p.y); e[4] += 1
				var keys := sl.keys(); keys.sort()
				for k in keys:
					var e: Array = sl[k]
					print("Z %.2f x[%.3f,%.3f] y[%.3f,%.3f] n=%d" % [k * 0.04, e[0], e[1], e[2], e[3], e[4]])
		var sk: Skeleton3D = null
		var fa := _player.find_child("FpArms", true, false)
		print("HOLDER ", holder.get_path(), " pos=", holder.position)
		quit()
	return false
func wc_tp() -> Node3D:
	return _player.get_node("WeaponController").get("_tp_model")
func wc_holder() -> Node3D:
	return _player.get_node("WeaponController").call("get_holder")
