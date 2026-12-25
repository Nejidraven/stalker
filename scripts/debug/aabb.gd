extends SceneTree
func _initialize() -> void:
	for w in ["ak74","machine_gun","shotgun"]:
		var r := load("res://resources/items/%s.tres" % w)
		var mp: String = r.model_path
		var m := (load(mp) as PackedScene).instantiate() as Node3D
		root.add_child(m)
		var lo := Vector3(1e9,1e9,1e9); var hi := Vector3(-1e9,-1e9,-1e9)
		for mi in m.find_children("*","MeshInstance3D",true,false):
			var n := mi as MeshInstance3D
			var tf: Transform3D = m.global_transform.affine_inverse() * n.global_transform
			var bb := n.get_aabb()
			for c in 8:
				var p := tf * (bb.position + bb.size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1))
				lo = lo.min(p); hi = hi.max(p)
		print("AABB ", w, " ", mp, " lo=", lo, " hi=", hi)
	quit()
