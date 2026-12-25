extends SceneTree
## Дрожь ходьбы: средний |3-я разность| (рывок) и |2-я| у костей. -- <passes...>
var _t := 0.0
var _done := false
var _player: Node
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")

func _process(delta: float) -> bool:
	_t += delta
	if _t < 1.0 or _done:
		return false
	_done = true
	var ap := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	var src: Node = (load("res://assets/anims_mixamo_walk.glb") as PackedScene).instantiate()
	var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lib := ap.get_animation_library("")
	var variants := {"raw": 0}
	for a in OS.get_cmdline_user_args():
		variants["p" + a] = int(a)
	for v in variants:
		var an := sap.get_animation("walk").duplicate() as Animation
		if int(variants[v]) > 0:
			AnimTweak.smooth_cycle(an, int(variants[v]))
		lib.add_animation("t_" + v, an)
		var res := []
		for bn in ["Head", "Hand.L", "Hand.R", "Hips", "Chest", "Shoulder.L", "LowerArm.L"]:
			var bi := sk.find_bone(bn)
			var n := int(an.length * 60.0)
			var pts := []
			for i in n:
				ap.play("t_" + v); ap.seek(float(i) / 60.0, true); ap.pause()
				pts.append(sk.get_bone_global_pose(bi).origin)
			var s3 := 0.0
			var s2 := 0.0
			for i in range(1, n - 2):
				var j: float = (pts[i + 2] - 3.0 * pts[i + 1] + 3.0 * pts[i] - pts[i - 1]).length() * 216000.0
				var ac: float = (pts[i + 1] - 2.0 * pts[i] + pts[i - 1]).length() * 3600.0
				s3 += j; s2 += ac
			res.append("%s a=%.1f j=%.0f" % [bn, s2 / float(n - 3), s3 / float(n - 3)])
		print("V ", v, " ", " | ".join(res))
	quit()
	return false
