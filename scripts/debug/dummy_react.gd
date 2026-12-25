extends SceneTree
var _t := 0.0
var _out := "."
var _cam: Camera3D
var _done := []
var _d: Node3D
func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_cam = Camera3D.new()
	root.add_child(_cam)
func _process(delta: float) -> bool:
	_t += delta
	if _d == null:
		var l := get_nodes_in_group("enemy")
		if l.size() > 0:
			_d = l[0] as Node3D
	if _d != null and _t >= 1.0:
		_cam.global_position = _d.global_position + Vector3(0.0, 1.4, 4.5)
		_cam.look_at(_d.global_position + Vector3(0, 0.9, 0), Vector3.UP)
		_cam.fov = 40.0
		_cam.make_current()
	if _t >= 2.0 and not _done.has("f"):
		_done.append("f"); print("REACT ", _d.get("_react")); _d.get("_react").call("flinch", 1.0)
	for k in 4:
		if _t >= 1.9 + 0.1 * k and not _done.has("a" + str(k)):
			_done.append("a" + str(k)); root.get_texture().get_image().save_png("%s/a%d.png" % [_out, k])
	if _t > 2.8:
		quit()
	return false
