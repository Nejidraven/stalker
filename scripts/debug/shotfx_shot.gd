extends SceneTree
var _t := 0.0
var _out := "."
var _player: Node
var _wc: Node
var _w := "ak74"
var _done := {}
var _pending := []
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	_w = a[1]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_player = level.get_node("Player")
func _shot(n: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, n])
func _at(t: float, key: String) -> bool:
	if _t >= t and not _done.has(key):
		_done[key] = true
		return true
	return false
func _process(delta: float) -> bool:
	_t += delta
	if _at(0.5, "eq"):
		_player.call("_set_view", true, true)
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w: Resource = load("res://resources/items/%s.tres" % _w) as Resource
		inv.call("dev_equip", &"pistol" if _w == "pistol" else &"primary", w)
		_wc.call("equip", w)
	if _at(3.0, "f1"):
		_wc.call("_fire_bullet")
		_wc.set("_flash_time", 0.35)
		_pending.append(["fp_a", 2])
		_pending.append(["fp_b", 4])
		_pending.append(["fp_c", 14])
		_pending.append(["fp_d", 40])
	if _at(4.0, "tp"):
		_player.call("_set_view", false, true)
	if _at(5.0, "f2"):
		_wc.call("_fire_bullet")
		_wc.set("_flash_time", 0.35)
		_pending.append(["tp_a", 2])
		_pending.append(["tp_b", 4])
		_pending.append(["tp_c", 20])
	for p in _pending:
		if p[1] <= 0:
			_shot(p[0])
		p[1] -= 1
	_pending = _pending.filter(func(p): return p[1] > -1)
	if _t > 6.5:
		quit()
	return false
