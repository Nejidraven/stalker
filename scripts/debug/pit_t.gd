extends SceneTree
## Прицел с наклоном камеры. -- <папка> <оружие> <pitch град> <crouch 0|1>
var _t := 0.0
var _player: Node
var _cam: Camera3D
var _done := []
var _probe: SkeletonModifier3D

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_cmdline_user_args()[0])
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	var wc: Node = _player.get_node("WeaponController")
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		_probe = SkeletonModifier3D.new()
		_probe.set_script(load("res://scripts/debug/probe.gd"))
		_player.get_node("Mesh").find_child("Skeleton3D", true, false).add_child(_probe)
		var w := load("res://resources/items/%s.tres" % a[1]) as Resource
		wc.get("_inventory").call("dev_equip", &"pistol" if a[1] == "pistol" else &"primary", w)
		wc.get("_inventory").call("dev_equip", &"armor", load("res://resources/items/armor_egregor_light.tres"))
		wc.call("equip", w)
	if _t >= 1.4:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		wc.set("dbg_force_aim", true)
		if a[3] == "1":
			Input.action_press("crouch")
		var arm: Node3D = _player.get("spring_arm")
		arm.rotation.x = deg_to_rad(float(a[2]))
		var p: Vector3 = _player.global_position
		var vr: Node3D = _player.get("visual")
		var fwd := -vr.global_transform.basis.z
		var right := vr.global_transform.basis.x
		var h := 1.3 if a[3] == "0" else 1.0
		if _t < 3.3:
			_cam.global_position = p + right * 2.4 + Vector3(0, h, 0)
		else:
			_cam.global_position = p - fwd * 2.4 + Vector3(0, h + 0.2, 0)
		_cam.look_at(p + Vector3(0, h - 0.1, 0), Vector3.UP)
		_cam.fov = 38.0
		_cam.make_current()
	if _t >= 3.2 and not _done.has("s"):
		_done.append("s")
		root.get_texture().get_image().save_png("%s/side.png" % a[0])
	if _t >= 3.8:
		root.get_texture().get_image().save_png("%s/back.png" % a[0])
		var ta: Object = _player.get("_torso_aim")
		var m: Node3D = ta.get("weapon_model")
		var bd := "-"
		if m != null and is_instance_valid(m):
			var vr2: Node3D = _player.get("visual")
			bd = str((vr2.global_transform.basis.inverse() * -m.global_transform.basis.z).snappedf(0.01))
		print("R pitch=", a[2], " ta_pitch=", snappedf(ta.get("_pitch"), 0.1), " barrel(local)=", bd, " ", _probe.get("txt"))
		quit()
	return false
