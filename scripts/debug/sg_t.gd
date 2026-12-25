extends SceneTree
## Дробовик: перезарядка кадрами. -- <папка> <fp|tp>
var _t := 0.0
var _out := "."
var _fp := true
var _player: Node
var _wc: Node
var _cam: Camera3D
var _done := []
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _fp = a[1] == "fp"
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", _fp, true)
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/shotgun.tres") as Resource
		inv.call("dev_equip", &"primary", w)
		_wc.call("equip", w)
		inv.call("dev_give", load("res://resources/items/ammo_12.tres"), 60)
		_wc.get("_mags")[w.get("id")] = 0
		if OS.get_cmdline_user_args().size() > 2:
			var tg := OS.get_cmdline_user_args()[2].split(",")
			var mk := MeshInstance3D.new()
			var sp := SphereMesh.new(); sp.radius = 0.008; sp.height = 0.016
			mk.mesh = sp
			var mt := StandardMaterial3D.new(); mt.albedo_color = Color(1, 0, 1); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.no_depth_test = true
			mk.material_override = mt
			(_wc.call("get_holder") as Node3D).add_child(mk)
			mk.position = Vector3(float(tg[0]), float(tg[1]), float(tg[2]))
	if _t >= 1.3 and not _done.has("frz"):
		_done.append("frz")
		_player.set_process(false); _player.set_physics_process(false)
	if _t >= 1.5:
		_player.call("_update_animation")
		if not _fp:
			var p: Vector3 = _player.global_position
			var vr: Node3D = _player.get("visual")
			var fwd := -vr.global_transform.basis.z
			var right := vr.global_transform.basis.x
			_cam.global_position = p + fwd * 1.6 - right * 0.9 + Vector3(0, 1.45, 0)
			_cam.look_at(p + Vector3(0, 1.1, 0), Vector3.UP)
			_cam.fov = 35.0
			_cam.make_current()
	if _t >= 2.0 and not _done.has("rl"):
		_done.append("rl")
		_wc.call("_start_reload")
		print("RELOAD ", _wc.get("_reloading"), " total=", _wc.get("_sg_total"))
	if _t >= 2.0 and _wc != null and _fp:
		var sh: Array = _wc.get("_sg_shells")
		var hd: Node3D = _wc.call("get_holder")
		if sh.size() > 0 and sh[0] != null and is_instance_valid(sh[0]):
			var lp: Vector3 = hd.global_transform.affine_inverse() * (sh[0] as Node3D).global_position
			print("P u=%.3f in=%d shell_holder_local=(%.3f,%.3f,%.3f)" % [float(_wc.get("_sg_u")), int(_wc.get("_sg_k_in")), lp.x, lp.y, lp.z])
	for k in 16:
		var tk := 2.05 + 0.12 * k
		if _t >= tk and not _done.has("s%d" % k):
			_done.append("s%d" % k)
			root.get_texture().get_image().save_png("%s/s%02d.png" % [_out, k])
			print("SHOT ", k, " u=%.3f" % float(_wc.get("_sg_u")), " take=", _wc.get("_sg_k_take"), " in=", _wc.get("_sg_k_in"))
	if _t > 4.5:
		quit()
	return false
