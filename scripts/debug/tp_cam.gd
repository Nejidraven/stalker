extends SceneTree
## Отладка: вид из игровой камеры от третьего лица в прицеливании. -- <папка> <оружие> <torso 0|1>
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _on := true
var _player: Node
var _done := []

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]; _on = a[2] == "1"
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")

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
	var steps := [[2.0, 0.0, "c0"], [2.6, -20.0, "cup"], [3.2, 15.0, "cdn"]]
	for s in steps:
		if _t >= s[0] and not _done.has(s[2]):
			_done.append(s[2])
			sa.rotation.x = deg_to_rad(s[1])
		if _t >= s[0] + 0.45 and not _done.has(s[2] + "s"):
			_done.append(s[2] + "s")
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, s[2]])
			var ta: Node = _player.get("_torso_aim")
			var vis: Node3D = _player.get("visual")
			print("DBG ", s[2], " yaw=", ta.get("yaw_deg"), " pitch=", ta.get("_pitch"), " armw=", ta.get("arm_shift_w"), " delta=", ta.get("arm_delta"), " target=", ta.get("target"), " vis_rel=", rad_to_deg(wrapf(vis.rotation.y - _player.get_node("SpringArm3D").rotation.y, -PI, PI)))
	if _t > 4.0:
		quit()
	return false
