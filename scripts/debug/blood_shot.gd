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
	_cam.global_position = p + Vector3(1.6, 1.4, 2.6)
	_cam.look_at(p + Vector3(0, 1.1, 0), Vector3.UP)
	_cam.make_current()
	var shots := [[1.6, 1.3, 0.2], [1.9, 1.3, 0.2], [2.2, 1.5, 0.0], [2.6, 0.0, 0.0], [3.1, 0.0, 0.0], [3.7, 0.0, 0.0], [4.6, 0.0, 0.0]]
	if _n < shots.size() and _t >= shots[_n][0]:
		var s: Array = shots[_n]
		if _n == 0:
			_en.call("apply_hit", 30.0, p + Vector3(0.0, 1.3, 0.25), Vector3(0, 0, 1))
		elif _n == 1:
			_en.call("apply_hit", 30.0, p + Vector3(0.1, 1.0, 0.25), Vector3(0.3, 0, 0.9).normalized())
		elif _n == 2:
			_en.call("apply_hit", 40.0, p + Vector3(0.0, 1.62, 0.12), Vector3(0, 0.3, 0.9).normalized())
		root.get_texture().get_image().save_png("%s/b_%02d.png" % [_out, _n])
		print("SHOT ", _n, " health=", _en.get("health"))
		_n += 1
	if _t > 6.0:
		quit()
	return false
