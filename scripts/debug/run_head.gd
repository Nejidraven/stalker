extends SceneTree
var _out := "."
var _t := 0.0
var _sk: Skeleton3D
var _ap: AnimationPlayer
var _cam: Camera3D
var _n := 0
var _model := ""
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _model = a[1]
	DirAccess.make_dir_recursive_absolute(_out)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.5,0.55,0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.8,0.8,0.8)
	root.add_child(env)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-40, 30, 0); root.add_child(l)
	var m := (load(_model) as PackedScene).instantiate()
	root.add_child(m)
	_ap = m.find_child("AnimationPlayer", true, false)
	_sk = m.find_child("Skeleton3D", true, false)
	load("res://scripts/player/anim_tweak.gd").soften_walk(_ap)
	_ap.play(a[2]); _ap.speed_scale = 0.0
	_cam = Camera3D.new(); root.add_child(_cam); _cam.fov = 30
func _process(delta: float) -> bool:
	_t += delta
	if _t > 0.3 and _n < 8:
		_ap.seek(float(_n) * 0.16, true)
		_sk.force_update_all_bone_transforms() if _sk.has_method("force_update_all_bone_transforms") else null
	if _t > 0.5 + 0.25 * _n and _n < 8:
		var h := _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("Head")).origin
		_cam.global_position = h + Vector3(0.9, 0.05, 0.25)
		_cam.look_at(h + Vector3(0,-0.02,0), Vector3.UP)
		_cam.make_current()
		root.get_texture().get_image().save_png("%s/s%d.png" % [_out, _n])
		_n += 1
	if _n >= 8: quit()
	return false
