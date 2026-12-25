extends SceneTree
var _t := 0.0
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
func _process(delta: float) -> bool:
	_t += delta
	if _t > 1.0:
		for d in get_nodes_in_group("enemy"):
			var sk: Skeleton3D = d.get("_skeleton")
			print("ENEMY ", d.name, " bones=", sk.get_bone_count(), " sk_scale=", sk.global_transform.basis.get_scale(), " sk_pos=", sk.position, " parent=", sk.get_parent().name, " pscale=", (sk.get_parent() as Node3D).global_transform.basis.get_scale())
			var names := []
			for i in sk.get_bone_count(): names.append(sk.get_bone_name(i))
			print("NAMES ", names)
			for n in ["Hips","Spine","Chest","Neck","Head","UpperArm.L","LowerArm.L","Hand.L","UpperLeg.L","LowerLeg.L","Foot.L","Toes.L"]:
				var i := sk.find_bone(n)
				if i >= 0:
					var r := sk.get_bone_global_rest(i)
					print("  ", n, " rest_origin=", r.origin, " scale=", r.basis.get_scale(), " parent=", sk.get_bone_name(sk.get_bone_parent(i)))
				else:
					print("  MISSING ", n)
		quit()
	return false
