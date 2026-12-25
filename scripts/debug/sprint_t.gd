extends SceneTree
var _t := 0.0
var _player: Node
var _wc: Node
var _done := []
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/ak74.tres") as Resource
		inv.call("dev_equip", &"primary", w)
		_wc.call("equip", w)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Input.action_press("move_forward")
		Input.action_press("sprint")
	if _t >= 1.5 and not _done.has("a"):
		_done.append("a")
		print("BEFORE aim: sprinting=", _player.call("is_sprinting"), " speed=", _player.call("get_move_speed"), " aiming=", _wc.get("_aiming"))
		Input.action_press("aim")
	if _t >= 1.5:
		var k := "p%d" % int(_t * 10)
		if not _done.has(k):
			_done.append(k)
			print("T %.1f sprinting=%s speed=%.2f aiming=%s" % [_t, str(_player.call("is_sprinting")), _player.call("get_move_speed"), str(_wc.get("_aiming"))])
	if _t >= 2.4 and not _done.has("rel"):
		_done.append("rel")
		Input.action_release("sprint")
		print("released sprint")
	if _t >= 2.8 and not _done.has("rp"):
		_done.append("rp")
		Input.action_press("sprint")
		print("re-pressed sprint")
	if _t > 3.4:
		quit()
	return false
