extends SceneTree
var _t := 0.0
var _out := "."
var _cam: Camera3D
var _en: Node3D
var _n := 0
func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_cam = Camera3D.new()
	root.add_child(_cam)
func _process(delta: float) -> bool:
	_t += delta
	if _en == null and _t > 1.0:
		_en = get_nodes_in_group("enemy")[0] as Node3D
	if _en == null:
		return false
	if _t > 1.3 and _t < 1.4:
		var a: AnimationPlayer = _en.get("_anim")
		a.stop()
		(_en.get("_skeleton") as Skeleton3D).reset_bone_poses()
	var p := _en.global_position
	var offs := [Vector3(0.8, 0.45, 1.0), Vector3(-0.8, 0.45, 1.0), Vector3(0.9, 0.4, -0.9), Vector3(-0.9, 0.3, -0.9), Vector3(1.2, 0.2, 0.0)]
	if _n < offs.size() and _t >= 1.5 + 0.3 * _n:
		_cam.global_position = p + offs[_n]
		_cam.look_at(p + Vector3(0, 0.25, 0), Vector3.UP)
		_cam.fov = 40
		_cam.make_current()
	if _n < offs.size() and _t >= 1.7 + 0.3 * _n:
		root.get_texture().get_image().save_png("%s/boot_%d.png" % [_out, _n])
		_n += 1
	if _t > 4.0:
		quit()
	return false
