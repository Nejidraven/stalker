extends CanvasLayer
## Разговор с торговцем и торговля. Реплики лежат в resources/dialogs/trader.json.

const S := preload("res://scripts/ui/ui_style.gd")
const DIALOG := "res://resources/dialogs/trader.json"
const ITEM := "res://resources/items/%s.tres"
const AMMO_LOT := 10

var _trader: Node3D
var _player: Node3D
var _inv: Inventory
var _data: Dictionary = {}
var _node := ""
var _trading := false
var _root: Control
var _speech: Label
var _buttons: Array[Button] = []
var _status: Label
var _chars := 0.0
var _cam: Camera3D
var _old_cam: Camera3D
var _hud: CanvasLayer


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_data = JSON.parse_string(FileAccess.get_file_as_string(DIALOG))


func open(trader: Node3D, player: Node) -> void:
	if visible:
		return
	_trader = trader
	_player = player as Node3D
	_inv = player.get_node("Inventory") as Inventory
	visible = true
	for a: StringName in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud = get_tree().current_scene.get_node_or_null("HUD") as CanvasLayer
	if _hud != null:
		_hud.visible = false
	_old_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.fov = 48.0
	trader.add_child(_cam)
	_cam.position = Vector3(0.45, 1.72, 2.05)
	_cam.look_at(trader.to_global(Vector3(0.0, 1.3, 0.0)))
	_cam.make_current()
	_player.visible = false
	trader.anim.look_target = _cam.global_position
	_show_node(_data["start"])
	trader.met = true


func close() -> void:
	visible = false
	_trader.anim.talking = false
	_trader.anim.look_target = null
	_player.visible = true
	if _old_cam != null:
		_old_cam.make_current()
	_cam.queue_free()
	if _hud != null:
		_hud.visible = true
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE or key.keycode == KEY_TAB:
		if _trading:
			_show_node(_node)
		else:
			close()
	elif not _trading and key.keycode >= KEY_1 and key.keycode <= KEY_9:
		var i := key.keycode - KEY_1
		if i < _buttons.size():
			_buttons[i].pressed.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	if not _trading and is_instance_valid(_speech):
		_chars += delta * 45.0
		_speech.visible_characters = int(_chars)
		_trader.anim.talking = _chars < _speech.text.length()
	else:
		_trader.anim.talking = false


func _clear() -> void:
	if _root != null:
		_root.queue_free()
	_buttons.clear()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)


func _label(parent: Node, text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	S.font_to(l, font, size, color)
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, size: int, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	S.font_to(b, S.body(), size, S.BONE)
	for st: Array in [["normal", "button"], ["hover", "button_hover"], ["pressed", "button_down"], ["disabled", "button_off"]]:
		b.add_theme_stylebox_override(st[0], S.box(st[1], 6, 12.0, 6.0))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _panel(rect: Rect2) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", S.flat(Color(S.DARK, 0.93), S.LINE, 2, 18.0))
	p.position = rect.position
	p.size = rect.size
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	return v


func _show_node(id: String) -> void:
	_trading = false
	_node = id
	var n: Dictionary = _data["nodes"][id]
	_clear()
	var view := get_viewport().get_visible_rect().size
	var options: Array = n["options"]
	var h := 130.0 + options.size() * 44.0
	var v := _panel(Rect2((view.x - 860.0) * 0.5, view.y - h - 24.0, 860.0, h))
	_label(v, _trader.trader_name, S.head(600), 22, S.AMBER)
	_speech = _label(v, n.get("again", n["text"]) if _trader.met else n["text"], S.body(), 20, S.BONE)
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech.custom_minimum_size = Vector2(820, 52)
	_speech.visible_characters = 0
	_chars = 0.0
	for i in options.size():
		var o: Dictionary = options[i]
		_buttons.append(_button(v, "%d.  %s" % [i + 1, o["t"]], 19, _choose.bind(o)))


func _choose(o: Dictionary) -> void:
	match String(o.get("action", "")):
		"end":
			close()
		"trade":
			_show_trade()
		_:
			_show_node(o["to"])


func _lot(item: Item) -> int:
	return AMMO_LOT if item.category == Item.Category.AMMO else 1


func _sell_price(item: Item, count: int) -> int:
	return int(item.price * count / 2.0)


func _show_trade(message: String = "", good: bool = true) -> void:
	_trading = true
	var scroll := Vector2i.ZERO
	var old := _root.find_children("*", "ScrollContainer", true, false) if _root != null else []
	if old.size() == 2:
		scroll = Vector2i((old[0] as ScrollContainer).scroll_vertical, (old[1] as ScrollContainer).scroll_vertical)
	_clear()
	var view := get_viewport().get_visible_rect().size
	var v := _panel(Rect2((view.x - 1100.0) * 0.5, 40.0, 1100.0, view.y - 80.0))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 28)
	v.add_child(top)
	_label(top, "Торговля", S.head(600), 26, S.AMBER).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(top, "%d руб." % _inv.money, S.head(600), 24, S.BONE)
	_label(top, "%.1f / %.0f кг" % [_inv.get_total_weight(), _inv.max_weight], S.body(), 20, S.MUTED)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	v.add_child(cols)
	var lists: Array[VBoxContainer] = []
	var scrolls: Array[ScrollContainer] = []
	for title: String in ["Товар торговца", "Твой рюкзак"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		_label(col, title, S.head(500), 18, S.MUTED)
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(sc)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		lists.append(list)
		scrolls.append(sc)
	for id: String in _trader.stock:
		var count: int = _trader.stock[id]
		if count <= 0:
			continue
		var item := load(ITEM % id) as Item
		var lot := mini(_lot(item), count)
		var b := _row(lists[0], item, count, item.price * lot, buy.bind(id))
		b.disabled = _inv.money < item.price * lot
	for i in _inv.slots.size():
		if _inv.is_slot_empty(i):
			continue
		var item := _inv.slots[i]["item"] as Item
		var count := int(_inv.slots[i]["count"])
		if item.price > 0:
			_row(lists[1], item, count, _sell_price(item, mini(_lot(item), count)), sell.bind(i))
	_status = _label(v, message, S.body(), 19, S.GOOD if good else S.BAD)
	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_label(bottom, "ЛКМ — 1 шт. (патроны по 10), Shift+ЛКМ — всё сразу, Esc — назад", S.body(), 17, S.MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(bottom, "Назад", 19, _show_node.bind(_node))
	await get_tree().process_frame
	for i in 2:
		if is_instance_valid(scrolls[i]):
			scrolls[i].scroll_vertical = scroll[i]


func _row(list: VBoxContainer, item: Item, count: int, price: int, action: Callable) -> Button:
	var text := item.display_name + ("  ×%d" % count if count > 1 else "")
	var b := _button(list, text, 18, action)
	b.icon = item.icon
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 56)
	b.custom_minimum_size = Vector2(0, 50)
	b.clip_text = true
	var p := _label(b, "%d руб." % price, S.head(600), 18, S.AMBER)
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.offset_right = -14.0
	return b


func buy(id: String, all: bool = Input.is_key_pressed(KEY_SHIFT)) -> void:
	var item := load(ITEM % id) as Item
	var have: int = _trader.stock.get(id, 0)
	var n := have if all else mini(_lot(item), have)
	if item.price > 0:
		n = mini(n, _inv.money / item.price)
	if n <= 0:
		_show_trade("Не хватает денег", false)
		return
	var weight_left := _inv.max_weight - _inv.get_total_weight()
	if item.weight * n > weight_left:
		_show_trade("Слишком тяжело", false)
		return
	if not _inv.add_item(item, n):
		_show_trade("Нет места в рюкзаке", false)
		return
	_inv.money -= item.price * n
	_trader.stock[id] = have - n
	_show_trade("Куплено: %s ×%d" % [item.display_name, n])


func sell(index: int, all: bool = Input.is_key_pressed(KEY_SHIFT)) -> void:
	if _inv.is_slot_empty(index):
		return
	var item := _inv.slots[index]["item"] as Item
	var count := int(_inv.slots[index]["count"])
	var n := count if all else mini(_lot(item), count)
	var sum := _sell_price(item, n)
	n = _inv.remove_from_slot(index, n)
	_inv.money += sum
	var id := String(item.id)
	_trader.stock[id] = int(_trader.stock.get(id, 0)) + n
	_show_trade("Продано: %s ×%d за %d руб." % [item.display_name, n, sum])
