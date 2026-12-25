extends SceneTree
## Гладкость ходьбы: вторая разность положений костей при 60 кадр/с. -- <interp 0 linear|1 cubic>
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
	var mode := int(OS.get_cmdline_user_args()[0])
	var ap := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	for an in ["walk", "walk_rifle", "walk_pistol", "aim_walk_rifle", "run_rifle", "run", "walk_shotgun", "aim_walk_pistol"]:
		if not ap.has_animation(an):
			print("NO ", an); continue
		var a := ap.get_animation(an)
		if mode == 1:
			for tr in a.get_track_count():
				if a.track_get_type(tr) in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
					a.track_set_interpolation_type(tr, Animation.INTERPOLATION_CUBIC)
		var res := []
		for bn in ["Head", "Hand.L", "Hand.R", "Hips", "Chest", "Foot.L"]:
			var bi := sk.find_bone(bn)
			var pts := []
			var n := int(a.length * 60.0)
			for i in n:
				ap.play(an); ap.seek(float(i) / 60.0, true)
				ap.pause()
				pts.append(sk.get_bone_global_pose(bi).origin)
			var sum := 0.0; var mx := 0.0
			for i in range(1, n - 1):
				var acc: float = (pts[i + 1] - 2.0 * pts[i] + pts[i - 1]).length() * 3600.0
				sum += acc; mx = maxf(mx, acc)
			res.append("%s mean=%.2f max=%.2f" % [bn, sum / float(n - 2), mx])
		print("A ", an, " len=%.2f " % a.length, " | ".join(res))
	quit()
	return false
