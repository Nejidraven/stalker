extends SceneTree
## Настоящие события мыши в инвентаре: перетаскивание, двойной клик, клавиша G. -- <папка>
var _t := 0.0
var _player: Node
var _level: Node
var _step := 0
var _dir := ""
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _target := Vector2i.ZERO
var _fail := 0
var _last := Vector2.ZERO

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	_level = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(_level)
	current_scene = _level
	_player = _level.get_node("Player")

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fail += 1
	print("SCRIPT ", "PASS " if cond else "FAIL ", what)

func _item(n: String) -> Item:
	return load("res://resources/items/%s.tres" % n)

func _inv() -> Inventory:
	return _player.get_node("Inventory") as Inventory

func _find(id: String) -> int:
	var inv := _inv()
	for i in inv.slots.size():
		if not inv.slots[i].is_empty() and String((inv.slots[i]["item"] as Item).id) == id:
			return i
	return -1

func _button(index: int) -> Control:
	var grid: Control = _level.get_node("InventoryUI").get("_grid")
	for c in grid.get_children():
		if int(c.get_meta("bag_index")) == index:
			return c
	return null

func _mouse(pos: Vector2, pressed: bool, double: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.double_click = double
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.position = pos
	e.global_position = pos
	root.push_input(e)

func _move(pos: Vector2, mask: int) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = mask
	e.relative = pos - _last
	_last = pos
	root.push_input(e)

func _process(delta: float) -> bool:
	_t += delta
	if _t < 0.8:
		return false
	_step += 1
	if _step < 24:
		var gg: Control = _level.get_node("InventoryUI").get("_grid")
		print("SCRIPT step ", _step, " mark ", gg.get("_mark") if gg != null else null, " drag ", root.gui_is_dragging())
	var inv := _inv()
	var ui := _level.get_node("InventoryUI")
	match _step:
		1:
			for n in ["medkit", "knife", "vodka", "bandage"]:
				inv.dev_give(_item(n), 1)
			ui.call("_set_open", true)
		10:
			var k := _find("knife_tactical")
			var grid: Control = ui.get("_grid")
			_target = Vector2i(5, 4)
			_from = _button(k).get_global_rect().position + Vector2(20, 20)
			_to = grid.global_position + Vector2(_target * 50) + Vector2(20, 20)
			Input.warp_mouse(_from)
			_move(_from, 0)
		12:
			_mouse(_from, true)
		14:
			_move(_from.lerp(_to, 0.3), MOUSE_BUTTON_MASK_LEFT)
		16:
			_move(_to, MOUSE_BUTTON_MASK_LEFT)
			Input.warp_mouse(_to)
		17:
			_move(_to + Vector2(1, 1), MOUSE_BUTTON_MASK_LEFT)
			_move(_to + Vector2(2, 1), MOUSE_BUTTON_MASK_LEFT)
			var g: Control = ui.get("_grid")
			print("SCRIPT mark ", g.get("_mark"), " mouse ", g.get_global_mouse_position(), " to ", _to, " inside ", g.get_global_rect().has_point(g.get_global_mouse_position()))
		18:
			root.get_texture().get_image().save_png(_dir + "/dragging.png")
			_mouse(_to, false)
		24:
			var k := _find("knife_tactical")
			_ok(inv.slots[k]["pos"] == _target, "mouse drag moved knife to %s" % str(inv.slots[k]["pos"]))
			_player.set("health", 40.0)
			_from = _button(_find("medkit")).get_global_rect().get_center()
			Input.warp_mouse(_from)
			_move(_from, 0)
		26:
			_mouse(_from, true, true)
		27:
			_mouse(_from, false)
		34:
			_ok(float(_player.get("health")) == 90.0 and _find("medkit") < 0, "double click uses medkit")
			_from = _button(_find("vodka")).get_global_rect().get_center()
			Input.warp_mouse(_from)
			_move(_from, 0)
		36:
			var e := InputEventAction.new()
			e.action = "drop_item"
			e.pressed = true
			root.push_input(e)
		44:
			_ok(_find("vodka") < 0, "G drops hovered item")
			_from = _button(_find("bandage")).get_global_rect().get_center()
			_to = Vector2(12, 360)
			Input.warp_mouse(_from)
			_move(_from, 0)
		46:
			_mouse(_from, true)
		48:
			_move(_from.lerp(_to, 0.4), MOUSE_BUTTON_MASK_LEFT)
		50:
			_move(_to, MOUSE_BUTTON_MASK_LEFT)
			Input.warp_mouse(_to)
		52:
			_mouse(_to, false)
		58:
			_ok(_find("bandage") < 0, "drag outside window drops item")
			print("SCRIPT failures: ", _fail)
			quit()
	return false
