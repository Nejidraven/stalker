extends SceneTree
var _t := 0.0
var _en: Node3D
var _hit := false
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
func _process(delta: float) -> bool:
	_t += delta
	if _en == null and _t > 1.0:
		_en = get_nodes_in_group("enemy")[0] as Node3D
	if _en == null:
		return false
	if not _hit and _t > 1.5:
		_hit = true
		_en.call("apply_hit", 400.0, _en.global_position + Vector3(0,1.3,0.25), Vector3(0,0,1))
		var sk: Skeleton3D = _en.get("_skeleton")
		if false: print("SK scale ", sk.global_transform.basis.get_scale(), " pos ", sk.global_position, " en ", _en.global_position)
		var n: Node = sk
		while n != null and n != root:
			if n is Node3D: print(n.name, " scale ", (n as Node3D).scale)
			n = n.get_parent()
	if _hit and _t<6.0:
		var sk2: Skeleton3D = _en.get("_skeleton")
		var hb := sk2.find_bone("Hips")
		var hp := sk2.get_bone_global_pose(hb)
		pass
		for c in sk2.get_children():
			if c is PhysicalBoneSimulator3D:
				for pb in c.get_children():
					if int(_t*4)!=int((_t-0.017)*4) and pb.name=="PB_Head": print("%.2f " % _t, pb.name, pb.global_position)
	if _t > 6.0: quit()
	return false
