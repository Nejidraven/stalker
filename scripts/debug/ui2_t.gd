extends SceneTree
## Проверка интерфейса: другое разрешение, надписи в мире, КПК, закрытие инвентаря.
var _t := 0.0
var _player: Node
var _level: Node
var _done := []
var _dir := ""

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var wh := OS.get_cmdline_user_args()[1].split("x")
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	_level = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(_level)
	current_scene = _level
	_player = _level.get_node("Player")

func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false

func _shot(n: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [_dir, n])

func _process(delta: float) -> bool:
	_t += delta
	var inv: Object = _player.get_node("Inventory")
	var wc: Node = _player.get_node("WeaponController")
	var hud := _level.get_node("HUD")
	var ui := _level.get_node("InventoryUI")
	if _once("eq", 0.5):
		_player.call("_set_view", true, true)
		var w: Resource = load("res://resources/items/pistol.tres")
		inv.call("dev_equip", &"pistol", w)
		wc.call("equip", w)
		var e := _level.get_node("EnemyEgregor") as Node3D
		var fwd: Vector3 = -(_player as Node3D).get_node("Mesh").global_transform.basis.z
		e.global_position = (_player as Node3D).global_position + fwd * 6.0
		var drop := (load("res://scenes/items/item_pickup.tscn") as PackedScene).instantiate()
		drop.set("item", load("res://resources/items/medkit.tres"))
		drop.set("amount", 2)
		_level.add_child(drop)
		drop.global_position = (_player as Node3D).global_position + fwd * 3.0 + Vector3(1.2, -0.9, 0)
		drop.call_deferred("set_focused", true)
	if _once("dmg", 1.5):
		var e := _level.get_node("EnemyEgregor") as Node3D
		e.call("_show_damage", e.global_position + Vector3(0, 1.5, 0), 50.0, true)
		hud.call("_on_hit_confirmed", false)
	if _once("a", 1.62):
		_shot("world")
	if _once("o", 2.2):
		ui.call("_set_open", true)
	if _once("c", 2.6):
		print("SCRIPT hud hidden in inventory: ", not (hud as CanvasLayer).visible)
		ui.call("_set_open", false)
	if _once("p", 3.0):
		print("SCRIPT hud visible after close: ", (hud as CanvasLayer).visible)
		var ev := InputEventAction.new()
		ev.action = "pda"
		ev.pressed = true
		Input.parse_input_event(ev)
	if _once("p2", 6.0):
		_shot("pda")
		quit()
	return false
