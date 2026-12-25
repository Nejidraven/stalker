extends SceneTree
## Перекрестие при смене вида с зажатым прицелом.
var _t := 0.0
var _player: Node
var _done := []
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false
func _cross() -> String:
	for n in root.find_children("*", "Control", true, false):
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path.ends_with("crosshair.gd"):
			return str((n as Control).is_visible_in_tree())
	return "?"
func _say(s: String) -> void:
	var wc: Node = _player.get_node("WeaponController")
	print("X ", s, " fp=", _player.call("is_first_person"), " aim=", wc.get("_aiming"), " crosshair=", _cross())
func _process(delta: float) -> bool:
	_t += delta
	if _once("eq", 0.5):
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var w := load("res://resources/items/ak74.tres") as Resource
		wc.get("_inventory").call("dev_equip", &"primary", w)
		wc.call("equip", w)
	if _once("a0", 1.5):
		_say("3л без прицела")
	if _t >= 1.6:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_player.get_node("WeaponController").set("dbg_force_aim", true)
	if _once("a1", 2.0):
		_say("3л прицел")
		_player.call("_set_view", true)
	if _once("a2", 2.6):
		_say("перешли в 1л с прицелом")
		_player.call("_set_view", false)
	if _once("a3", 3.2):
		_say("обратно в 3л с прицелом")
		quit()
	return false
