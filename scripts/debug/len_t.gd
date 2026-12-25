extends SceneTree
var _t := 0.0
var _player: Node
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	if _t < 0.6:
		return false
	var ap := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
	for k in ["rifle","machine_gun","shotgun","pistol"]:
		for p in ["idle_","walk_","inspect_","run_"]:
			if ap.has_animation(p+k):
				var a := ap.get_animation(p+k)
				var n := 0
				for t in a.get_track_count():
					if String(a.track_get_path(t)).contains("Hand.R"):
						n = a.track_get_key_count(t)
				print("R ", p+k, " len=", snappedf(a.length,0.01), " keys=", n, " loop=", a.loop_mode)
	var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	var ch := sk.get_bone_global_pose(sk.find_bone("Chest"))
	for b in ["UpperArm.R","UpperArm.L"]:
		print("R ", b, " rest_local=", ch.affine_inverse() * sk.get_bone_global_pose(sk.find_bone(b)).origin)
	quit()
	return false
