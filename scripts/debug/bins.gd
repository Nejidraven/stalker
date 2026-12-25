extends SceneTree
func _initialize() -> void:
	for w in ["ak74","machine_gun","shotgun"]:
		var r := load("res://resources/items/%s.tres" % w)
		var m := (load(r.model_path) as PackedScene).instantiate() as Node3D
		root.add_child(m)
		var bins := {}
		for mi in m.find_children("*","MeshInstance3D",true,false):
			var n := mi as MeshInstance3D
			var tf: Transform3D = m.global_transform.affine_inverse() * n.global_transform
			var mesh := n.mesh
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for v in vs:
					var p := tf * v
					var b := int(floor(p.z / 0.04))
					if not bins.has(b):
						bins[b] = [p.y, p.y, p.x, p.x]
					else:
						bins[b][0] = minf(bins[b][0], p.y); bins[b][1] = maxf(bins[b][1], p.y)
						bins[b][2] = minf(bins[b][2], p.x); bins[b][3] = maxf(bins[b][3], p.x)
		var keys := bins.keys(); keys.sort()
		var line: String = "BINS " + w + " "
		for k in keys:
			var b: Array = bins[k]
			line += "z%.2f:y[%.3f,%.3f]x[%.3f,%.3f] " % [k * 0.04, b[0], b[1], b[2], b[3]]
		print(line)
	quit()
