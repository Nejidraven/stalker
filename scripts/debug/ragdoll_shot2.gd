extends SceneTree
var _t := 0.0
var _out := "."
var _player: Node
var _cam: Camera3D
var _en: Node3D
var _n := 0
func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)
func _process(delta: float) -> bool:
	_t += delta
	if _en == null and _t > 1.0:
		_en = get_nodes_in_group("enemy")[0] as Node3D
	if _en == null:
		return false
	var p := _en.global_position
	if _t > 2.6 and _t < 7.0:
		var sk: Skeleton3D = _en.get("_skeleton")
		for c in sk.get_children():
			if c is PhysicalBoneSimulator3D:
				p = (c.get_node("PB_Hips") as Node3D).global_position
		p.y = 0.0
	_cam.global_position = p + Vector3(-2.2, 1.6, 0.4)
	_cam.look_at(p + Vector3(0, 1.1, 0), Vector3.UP)
	_cam.make_current()
	var times := [1.2, 1.5, 1.9, 2.4, 3.2, 5.0, 7.5, 8.6]
	if _n < times.size() and _t >= times[_n]:
		if _n == 1:
			_en.call("apply_hit", 400.0, p + Vector3(0.0, 1.3, 0.25), Vector3(0, 0, 1))
		root.get_texture().get_image().save_png("%s/r_%02d.png" % [_out, _n])
		print("SHOT ", _n, " health=", _en.get("health"))
		_n += 1
	if _t > 9.0:
		quit()
	return false
