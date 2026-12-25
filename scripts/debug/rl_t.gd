extends SceneTree
## Кадры перезарядки от третьего лица. -- <папка> <оружие> <crouch 0|1>
var _t := 0.0
var _player: Node
var _wc: Node
var _cam: Camera3D
var _done := []
var _total := 0.0
var _shot := 0
var _pr: SkeletonModifier3D
var _min := 9.0
var _max := 0.0
var _n := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_cmdline_user_args()[0])
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false

func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	if _once("eq", 0.5):
		_player.call("_set_view", false, true)
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % a[1]) as Resource
		inv.call("dev_equip", &"primary", w)
		inv.call("dev_equip", &"armor", load("res://resources/items/armor_egregor_light.tres"))
		_wc.call("equip", w)
		var scr := GDScript.new()
		scr.source_code = "extends SkeletonModifier3D\nvar pl: Node\nvar d := -1.0\nfunc _process_modification() -> void:\n\tvar hr: Object = pl.get(\"_hand_reach\")\n\td = -1.0\n\tif hr != null and float(hr.get(\"w\")) > 0.97:\n\t\tvar sk := get_skeleton()\n\t\tvar held: Vector3 = sk.global_transform * (sk.get_bone_global_pose(sk.find_bone(\"Hand.L\")) * (hr.get(\"hold_off\") as Vector3))\n\t\td = held.distance_to(hr.get(\"target_world\"))\n"
		scr.reload()
		_pr = SkeletonModifier3D.new()
		_pr.set_script(scr)
		_pr.set("pl", _player)
		_player.get_node("Mesh").find_child("Skeleton3D", true, false).add_child(_pr)
		inv.call("dev_give", load("res://resources/items/%s.tres" % String(w.get("ammo_id"))), 60)
	if _t >= 1.4:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if a[2] == "1":
			Input.action_press("crouch")
		var p: Vector3 = _player.global_position
		var vr: Node3D = _player.get("visual")
		var fwd := -vr.global_transform.basis.z
		var right := vr.global_transform.basis.x
		_cam.global_position = p + fwd * 1.5 + right * (0.9 if a.size() < 4 else -0.9) + Vector3(0, 1.45 if a[2] == "0" else 1.1, 0)
		_cam.look_at(p + Vector3(0, 1.15 if a[2] == "0" else 0.8, 0), Vector3.UP)
		_cam.fov = 42.0
		_cam.make_current()
	if _once("r", 2.4):
		_wc.call("_start_reload")
		_total = float(_wc.get("_reload_total"))
		print("R total=", _total)
	if _total > 0.0:
		var dd := float(_pr.get("d"))
		if dd >= 0.0:
			_min = minf(_min, dd)
			_max = maxf(_max, dd)
			_n += 1
		var at := 2.4 + (_total + 0.5) * float(_shot) / 11.0
		if _shot < 12 and _t >= at:
			root.get_texture().get_image().save_png("%s/r%02d.png" % [a[0], _shot])
			_shot += 1
		if _shot >= 12 and _t > 8.0:
			print("R drum gap min=", _min, " max=", _max, " samples=", _n)
			quit()
	if _t > 14.0:
		quit()
	return false
