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
	if _t < 1.0 or _done: return false
	_done = true
	var ap := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
	var names := []
	for n in ap.get_animation_list():
		if not String(n).begins_with("fp_"):
			names.append("%s(%.2f,%d)" % [n, ap.get_animation(n).length, ap.get_animation(n).get_track_count()])
	print("N ", " ".join(names))
	var a := ap.get_animation("idle_rifle")
	var arms := []
	for t in a.get_track_count():
		arms.append(String(a.track_get_path(t)).get_slice(":", 1) + "/" + str(a.track_get_key_count(t)))
	print("T ", " ".join(arms))
	quit()
	return false
