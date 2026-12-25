extends SceneTree
## Отладка: торс за камерой. -- <папка> <оружие> <torso 0|1>
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _on := true
var _player: Node
var _cam: Camera3D
var _done := []

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]; _on = a[2] == "1"
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _err() -> String:
	var wc: Node = _player.get_node("WeaponController")
	var tp: Node3D = wc.get("_tp_model")
	var cam := get_root().get_viewport().get_camera_3d()
	var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	if tp == null: return "no tp"
	var cx := (cam if cam != _cam else _player.get_node("SpringArm3D").get_child(0)) as Camera3D
	var cxf := cx.global_transform
	var f := -cxf.basis.z
	var pt := cxf.origin + f * (cxf.origin.distance_to(sk.global_position) + 30.0)
	var cur := (-tp.global_transform.basis.z).normalized()
	var want := (pt - tp.global_transform.origin).normalized()
	var ta: Node = _player.get("_torso_aim")
	return "err=%.2f deg yaw=%.2f pitch=%.2f cur_pitch=%.1f want_pitch=%.1f" % [rad_to_deg(cur.angle_to(want)), float(ta.get("_yaw")), float(ta.get("_pitch")), rad_to_deg(asin(cur.y)), rad_to_deg(asin(want.y))]

func _look_side() -> void:
	var p: Vector3 = _player.global_position
	var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	var ch := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Chest")).origin
	# вид сбоку относительно направления камеры игрока
	var cx := _player.get_node("SpringArm3D").get_child(0) as Camera3D
	var right := cx.global_transform.basis.x
	_cam.global_position = ch + right * 2.4
	_cam.look_at(ch, Vector3.UP)
	_cam.fov = 40.0
	_cam.make_current()

func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % _weapon) as Resource
		inv.call("dev_equip", &"pistol" if _weapon == "pistol" else &"primary", w)
		wc.call("equip", w)
	if _t >= 0.6:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Input.action_press("aim")
		_player.get_node("WeaponController").set("dbg_force_aim", true)
		var ta: Node = _player.get("_torso_aim")
		if ta != null:
			ta.set("active", _on)
	var sa := _player.get_node("SpringArm3D")
	var steps := [[2.0, 0.0], [3.0, -25.0], [4.0, 20.0]]
	for s in steps:
		var k := "p%d" % int(s[0])
		if _t >= s[0] and not _done.has(k):
			_done.append(k)
			sa.rotation.x = deg_to_rad(s[1])
		if _t >= s[0] + 0.8 and not _done.has(k + "m"):
			_done.append(k + "m")
			print("MEAS ", s[1], " ", _err())
			_look_side()
		if _t >= s[0] + 0.9 and not _done.has(k + "s"):
			_done.append(k + "s")
			root.get_texture().get_image().save_png("%s/side_%d.png" % [_out, int(s[1])])
	if _t > 5.2:
		quit()
	return false
