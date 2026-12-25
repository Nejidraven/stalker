extends SceneTree
var _t := 0.0
var _player: Node
var _en: Node
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	if _t > 2.0:
		_en = get_nodes_in_group("enemy")[0]
		var psk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		var esk := _en.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var pa: AnimationPlayer = _player.get("_anim")
		var ea := _en.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		print("PANIM ", pa.current_animation, " ", pa.current_animation_position, " EANIM ", ea.current_animation, " ", ea.current_animation_position)
		print("BONES ", psk.get_bone_count(), " ", esk.get_bone_count())
		for b in ["Hips", "UpperLeg.L", "Foot.R", "UpperArm.L", "LowerArm.L", "Head", "Index2.L"]:
			var pi := psk.find_bone(b)
			var ei := esk.find_bone(b)
			print("POSE ", b, " P=", psk.get_bone_pose_rotation(pi), " E=", esk.get_bone_pose_rotation(ei) if ei >= 0 else "none", " rest P=", psk.get_bone_rest(pi).basis.get_rotation_quaternion(), " rest E=", esk.get_bone_rest(ei).basis.get_rotation_quaternion() if ei >= 0 else "none")
		var lib := ea.get_animation_library("")
		print("EANIMS ", lib.get_animation_list().size(), " idle tracks ", lib.get_animation("idle_loop").get_track_count(), " loop ", lib.get_animation("idle_loop").loop_mode)
		print("PANIMS ", pa.get_animation("idle").get_track_count() if pa.has_animation("idle") else -1)
		quit()
	return false
