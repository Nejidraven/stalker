extends SceneTree
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _kind := 0
var _player: Node
var _wc: Node
var _n := -1
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]; _kind = int(a[2])
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _t >= 0.5 and _wc == null:
		_wc = _player.get_node("WeaponController")
		_player.call("_set_view", true, true)
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % _weapon) as Resource
		inv.call("dev_equip", &"pistol" if _weapon == "pistol" else &"primary", w)
		_wc.call("equip", w)
		_wc.set("_next_insp", 3.0)
	if _wc != null and _t >= 3.0:
		if float(_wc.get("_insp_p")) >= 0.0 and _n < 0:
			_wc.set("_insp_kind", _kind)
			_n = 0
		var step := int((_t - 3.0) / 0.6)
		if step != _n and step <= 12:
			_n = step
			root.get_texture().get_image().save_png("%s/s_%02d.png" % [_out, step])
			print("SHOT ", step, " p=", _wc.get("_insp_p"), " idle=", _wc.get("_idle_t"))
	if _t > 11.0:
		quit()
	return false
