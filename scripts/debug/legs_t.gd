extends SceneTree
## Отладка: ноги в прицеливании. -- <папка> <оружие> <anim: aim|walk>
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _player: Node
var _cam: Camera3D
var _done := []

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _cam_at(off: Vector3, tgt: Vector3, fov := 40.0) -> void:
	var p: Vector3 = _player.global_position
	_cam.global_position = p + off
	var up := Vector3.UP if absf(off.normalized().y) < 0.95 else Vector3.FORWARD
	_cam.look_at(p + tgt, up)
	_cam.fov = fov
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
	var shots := [["top", Vector3(0, 3.2, 0.01), Vector3(0, 0.0, 0), 40.0], ["front", Vector3(0, 1.5, -2.2), Vector3(0, 1.3, 0), 40.0], ["lowleft", Vector3(2.4, 0.6, 0.3), Vector3(0, 0.6, 0), 45.0], ["back", Vector3(0, 1.0, 2.6), Vector3(0, 0.6, 0), 45.0]]
	for i in shots.size():
		var s: Array = shots[i]
		if _t >= 2.0 + 0.3 * i and not _done.has(s[0]):
			_done.append(s[0])
			_cam_at(s[1], s[2], s[3])
		if _t >= 2.15 + 0.3 * i and not _done.has(s[0] + "s"):
			_done.append(s[0] + "s")
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, s[0]])
	if _t > 4.0:
		quit()
	return false
