extends SceneTree
## Отладка: кадры после возврата из КПК (holster -> equip). -- <папка> <оружие> <fp 0|1>
var _t := 0.0
var _player: Node
var _wc: Node
var _done := []
func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_cmdline_user_args()[0])
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false
func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	if _once("eq", 0.5):
		_player.call("_set_view", a[2] == "1", true)
		_wc = _player.get_node("WeaponController")
		var w := load("res://resources/items/%s.tres" % a[1]) as Resource
		_wc.get("_inventory").call("dev_equip", &"primary", w)
		_wc.call("equip", w)
	if _once("h", 2.0):
		_wc.call("holster")
	if _once("e", 3.0):
		_wc.call("equip", load("res://resources/items/%s.tres" % a[1]))
	var at := [3.25, 3.36, 3.42, 3.48, 3.56, 3.9]
	for i in at.size():
		if _once("s%d" % i, at[i]):
			root.get_texture().get_image().save_png("%s/h%d.png" % [a[0], i])
	if _t > 4.1:
		quit()
	return false
