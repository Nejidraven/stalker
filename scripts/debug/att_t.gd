extends SceneTree
## Держится ли оружие в кистях: смещение кистей в системе оружия за ожидание, осмотр, переходы.
var _t := 0.0
var _player: Node
var _wc: Node
var _done := []
var _probe: SkeletonModifier3D
var _rec := {}

func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")

func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		_wc = _player.get_node("WeaponController")
		var w := load("res://resources/items/%s.tres" % a[0]) as Resource
		_wc.get("_inventory").call("dev_equip", &"primary", w)
		_wc.call("equip", w)
		var scr := GDScript.new()
		scr.source_code = "extends SkeletonModifier3D\nvar wc: Node\nvar r := Vector3.ZERO\nvar l := Vector3.ZERO\nfunc _process_modification() -> void:\n\tvar m: Node3D = wc.get(\"_tp_model\")\n\tif m == null:\n\t\treturn\n\tvar sk := get_skeleton()\n\tvar ch := sk.get_bone_global_pose(sk.find_bone(\"Chest\"))\n\tvar inv := (ch * m.transform).affine_inverse()\n\tr = inv * sk.get_bone_global_pose(sk.find_bone(\"Hand.R\")).origin\n\tl = inv * sk.get_bone_global_pose(sk.find_bone(\"Hand.L\")).origin\n"
		scr.reload()
		_probe = SkeletonModifier3D.new()
		_probe.set_script(scr)
		_probe.set("wc", _wc)
		_player.get_node("Mesh").find_child("Skeleton3D", true, false).add_child(_probe)
	if _t >= 1.4:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var phase := ""
	if _t > 2.0 and _t < 4.0:
		phase = "idle"
	if _t >= 4.0 and not _done.has("insp"):
		_done.append("insp")
		_player.set("_tp_idle_t", 1000.0)
	if _t > 4.0 and _t < 11.0:
		phase = "inspect"
	if _t >= 11.0 and _t < 12.5:
		_wc.set("dbg_force_aim", true)
		phase = "to_aim"
	if _t >= 12.5 and _t < 14.0:
		_wc.set("dbg_force_aim", false)
		phase = "from_aim"
	if _t >= 14.0 and _t < 16.0:
		Input.action_press("move_forward")
		phase = "walk"
	if phase != "":
		if not _rec.has(phase):
			_rec[phase] = [Vector3(9, 9, 9), Vector3(-9, -9, -9), Vector3(9, 9, 9), Vector3(-9, -9, -9)]
		var e: Array = _rec[phase]
		if not _rec.has(phase + "_w"):
			_rec[phase + "_w"] = [9.0, 9.0]
		var m: Array = _rec[phase + "_w"]
		m[0] = minf(m[0], float(_wc.get("_follow_w")))
		m[1] = minf(m[1], float(_wc.get("_lr_w")))
		var r: Vector3 = _probe.get("r")
		var l: Vector3 = _probe.get("l")
		e[0] = (e[0] as Vector3).min(r)
		e[1] = (e[1] as Vector3).max(r)
		e[2] = (e[2] as Vector3).min(l)
		e[3] = (e[3] as Vector3).max(l)
	if _t >= 16.0:
		for k: String in _rec:
			var e: Array = _rec[k]
			if e.size() == 2:
				print("R ", k, " min follow=", snappedf(e[0], 0.01), " min lr=", snappedf(e[1], 0.01))
				continue
			print("R ", k, " handR move=", snappedf((e[1] - e[0]).length() * 100.0, 0.1), "cm handL move=", snappedf((e[3] - e[2]).length() * 100.0, 0.1), "cm")
		quit()
	return false
