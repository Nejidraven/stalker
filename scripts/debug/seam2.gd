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
	if _t < 1.0 or _done:
		return false
	_done = true
	var ap := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	var an: String = OS.get_cmdline_user_args()[0]
	var a := ap.get_animation(an)
	var L := a.length
	var bi := sk.find_bone("Head")
	var bh := sk.find_bone("Hand.L")
	var n := int(L * 60.0)
	var pts := []
	var hts := []
	for i in range(0, 2 * n + 4):
		var tt := fposmod(float(i) / 60.0, L)
		ap.play(an); ap.seek(tt, true); ap.pause()
		pts.append(sk.get_bone_global_pose(bi).origin)
		hts.append(sk.get_bone_global_pose(bh).origin)
	for i in range(1, pts.size() - 1):
		var ac: float = (pts[i + 1] - 2.0 * pts[i] + pts[i - 1]).length() * 3600.0
		var ah: float = (hts[i + 1] - 2.0 * hts[i] + hts[i - 1]).length() * 3600.0
		if i > n - 4 and i < n + 5 or i < 4:
			print("S i=%d t=%.3f head_acc=%.2f hand_acc=%.2f" % [i, fposmod(float(i) / 60.0, L), ac, ah])
	quit()
	return false
