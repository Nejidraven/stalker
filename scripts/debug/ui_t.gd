extends SceneTree
## Скриншоты интерфейса. -- <папка>
var _t := 0.0
var _player: Node
var _level: Node
var _done := []
var _dir := ""

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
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

func _item(n: String) -> Resource:
	return load("res://resources/items/%s.tres" % n)

func _inv_ui() -> Node:
	for n: Node in _level.find_children("*", "CanvasLayer", true, false):
		var s := n.get_script() as Script
		if s != null and s.resource_path.ends_with("inventory_ui.gd"):
			return n
	return null

func _process(delta: float) -> bool:
	_t += delta
	var inv: Object = _player.get_node("Inventory")
	var wc: Node = _player.get_node("WeaponController")
	if _once("eq", 0.5):
		_player.call("_set_view", true, true)
		var w := _item("ak74")
		inv.call("dev_equip", &"primary", w)
		inv.call("dev_equip", &"pistol", _item("pistol"))
		inv.call("dev_equip", &"melee", _item("knife"))
		inv.call("dev_equip", &"armor", _item("armor_egregor_light"))
		wc.call("equip", w)
		inv.call("dev_give", _item("ammo_545"), 90)
		for n in ["medkit", "bandage", "antirad", "vodka", "canned_food", "ammo_9x18", "ammo_12", "artifact_jellyfish"]:
			inv.call("dev_give", _item(n), 3)
	if _once("h0", 1.8):
		_player.set("health", 100.0)
		_shot("hud_full")
	if _once("hurt", 2.0):
		_player.set("health", 28.0)
		_player.emit_signal("health_changed", 28.0, _player.get("max_health"))
		_player.set("stamina", 45.0)
		_player.emit_signal("stamina_changed", 45.0, _player.get("max_stamina"))
		_player.emit_signal("radiation_changed", 37.0, 100.0, 4.5)
		var p := _level.find_children("*", "Area3D", true, false).filter(func(n: Node) -> bool: return n.has_method("get_prompt"))
		var hud := _level.get_node("HUD")
		if not p.is_empty():
			hud.call("_on_focus_changed", p[0])
		hud.call("_on_item_added", _item("medkit"), 2)
		hud.call("_on_item_added", _item("ammo_545"), 30)
		hud.call("_on_item_rejected", _item("artifact_jellyfish"), "слишком тяжело")
	if _once("h1", 2.6):
		_shot("hud_hurt")
	if _once("rl", 3.0):
		wc.call("_start_reload")
	if _once("h2", 3.7):
		_shot("hud_reload")
	if _once("tp", 5.5):
		_player.call("_set_view", false, true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _once("h3", 6.3):
		_shot("hud_tp")
	if _once("open", 6.5):
		var ui := _inv_ui()
		if ui != null:
			ui.call("_set_open", true)
			ui.set("_selected_eq", &"primary")
			ui.call("_refresh")
	if _once("inv", 7.2):
		_shot("inventory")
	if _once("con", 7.4):
		var ui := _inv_ui()
		ui.call("_toggle_console")
	if _once("cons", 8.0):
		_shot("console")
		quit()
	return false
