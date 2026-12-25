extends CanvasLayer
## Экран инвентаря (клавиша Tab).
## Потёртые оливково-тёмные панели и янтарный акцент (общий стиль: ui_style.gd),
## рюкзак-сетка, где предметы занимают разное число клеток, слева снаряжение, артефакты
## и характеристики, шкала веса, автосортировка.
## Управление: клик выбирает предмет, перетаскивание перемещает его по ячейкам и в слоты
## снаряжения (оружие в слоте сразу берётся в руки), за пределы окна или клавиша G выбрасывают,
## Shift+клик быстро отправляет предмет в подходящий слот (или обратно в рюкзак).
## Интерфейс собирается из Control-узлов в коде. Пока открыт, игра стоит на паузе.

const PICKUP_SCENE: PackedScene = preload("res://scenes/items/item_pickup.tscn")

const S := preload("res://scripts/ui/ui_style.gd")

const COL_DIM := Color(0.022, 0.024, 0.016, 0.88)
const COL_TEXT := S.BONE
const COL_MUTED := S.MUTED
const COL_ACCENT := S.AMBER
const COL_OK := S.GOOD
const COL_WARN := S.AMBER
const COL_BAD := S.BLOOD
const COL_LINE_SOFT := Color(S.LINE, 0.45)
## Ширина рамки у текстур интерфейса
const BOX_MARGIN := {"panel": 30, "section": 16, "cell": 12, "cell_empty": 12, "cell_hover": 12,
	"cell_sel": 12, "button": 10, "button_hover": 10, "button_down": 10, "button_off": 10}

const Grid := preload("res://scripts/ui/inventory_grid.gd")

const CELL := 50
const DRAG_TYPE := "inventory_slot"

## Названия слотов снаряжения: клавиша быстрого выбора оружия в скобках
const EQUIP_TITLES := {
	&"primary": "ОСНОВНОЕ ОРУЖИЕ [2]",
	&"pistol": "ПИСТОЛЕТ [1]",
	&"melee": "НОЖ [3]",
	&"armor": "БРОНЯ",
	&"artifact1": "",
	&"artifact2": "",
	&"artifact3": "",
}
const EQUIP_KEYS := {&"primary": "[2]", &"pistol": "[1]", &"melee": "[3]"}

## Характеристики: ключ, название
const STATS: Array = [
	["health", "Здоровье"],
	["radiation_dose", "Лучевая болезнь"],
	["damage", "Защита от урона"],
	["radiation", "Защита от радиации"],
	["radiation_heal", "Вывод радиации"],
	["health_regen", "Восстановление здоровья"],
	["stamina_regen", "Восстановление выносливости"],
]

const ITEMS_DIR := "res://resources/items"

var _inventory: Inventory
var _player: Node
var _open: bool = false
var _selected: int = -1                  # выбранная ячейка рюкзака
var _selected_eq: StringName = &""       # или выбранный слот снаряжения
var _equip_box: VBoxContainer
var _art_row: HBoxContainer
var _stat_values: Dictionary = {}
var _crops: Dictionary = {}             # обрезанные по содержимому иконки

var _console_on: bool = false            # консоль разработчика (клавиша ё)
var _title_label: Label
var _details_panel: Control
var _console_panel: Control

var _root: Control
var _grid: Grid
var _weight_bar: ProgressBar
var _weight_fill: StyleBoxFlat
var _weight_label: Label
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_meta: Label
var _detail_desc: Label
var _use_button: Button
var _drop_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # работает, пока игра на паузе
	layer = 10
	_build_ui()
	visible = false
	call_deferred("_connect_player")


func _connect_player() -> void:
	_player = get_tree().get_first_node_in_group("player")
	if _player == null:
		push_warning("InventoryUI: игрок не найден (группа 'player')")
		return
	_inventory = _player.get_node_or_null("Inventory") as Inventory
	if _inventory == null:
		push_warning("InventoryUI: у игрока нет узла Inventory")
		return
	_inventory.changed.connect(_on_inventory_changed)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		_set_open(not _open)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dev_console"):
		_toggle_console()
		get_viewport().set_input_as_handled()
	elif _open and event.is_action_pressed("ui_cancel"):
		_set_open(false)
		get_viewport().set_input_as_handled()
	elif _open and event.is_action_pressed("drop_item"):
		_drop_under_cursor()
		get_viewport().set_input_as_handled()


func _set_open(value: bool) -> void:
	if value == _open:
		return
	if value and _inventory == null:
		return
	_open = value
	visible = value
	var hud := get_tree().current_scene.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = not value
	get_tree().paused = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED
	# Shift+клик по предметам: отпускание Shift в паузе/в меню могло не дойти до игры, и бег оставался зажатым
	Input.action_release("sprint")
	if not value:
		_console_on = false
		_apply_console()
	if value:
		_refresh()


## Клавиша «ё»: открывает инвентарь с консолью разработчика (список всех предметов).
## Если инвентарь уже открыт, консоль включается и выключается.
func _toggle_console() -> void:
	if _inventory == null:
		return
	_console_on = not _console_on if _open else true
	_apply_console()
	_set_open(true)


func _apply_console() -> void:
	_details_panel.visible = not _console_on
	_console_panel.visible = _console_on
	_title_label.text = "ИНВЕНТАРЬ · КОНСОЛЬ РАЗРАБОТЧИКА" if _console_on else "ИНВЕНТАРЬ"


func _on_inventory_changed() -> void:
	# Откладываем перерисовку: изменение может прийти прямо посреди перетаскивания,
	# и нельзя удалять ячейки, пока Godot ещё обрабатывает отпускание мыши.
	if _open:
		_refresh.call_deferred()


# --- Построение интерфейса -----------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	# Всё, что отпущено мимо окна инвентаря, выбрасывается на землю
	_root.set_drag_forwarding(Callable(), _outside_can_drop, _outside_drop)
	_root.theme = _make_theme()
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var main := PanelContainer.new()
	main.custom_minimum_size = Vector2(1240, 696)
	# STOP нужен, чтобы отпускание предмета над окном (мимо ячеек) не считалось «за окном»
	main.mouse_filter = Control.MOUSE_FILTER_STOP
	main.add_theme_stylebox_override("panel", _box("panel"))
	center.add_child(main)

	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	main.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	vbox.add_child(_build_header())
	vbox.add_child(_line())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	vbox.add_child(body)
	body.add_child(_build_equipment_panel())
	body.add_child(_build_backpack_panel())
	_details_panel = _build_details_panel()
	body.add_child(_details_panel)
	_console_panel = _build_console_panel()
	_console_panel.visible = false
	body.add_child(_console_panel)

	vbox.add_child(_line())
	vbox.add_child(_build_footer())


func _build_header() -> Control:
	var row := HBoxContainer.new()
	_title_label = _label("ИНВЕНТАРЬ", 28, COL_ACCENT)
	row.add_child(_title_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var hint := _label("TAB / ESC — закрыть", 14, COL_MUTED)
	hint.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(hint)
	return row


func _build_equipment_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(330, 0)
	panel.add_theme_stylebox_override("panel", _box("section", 12))

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	v.add_child(_section("СНАРЯЖЕНИЕ"))

	# Содержимое слотов перестраивается в _refresh_equipment()
	_equip_box = VBoxContainer.new()
	_equip_box.add_theme_constant_override("separation", 6)
	v.add_child(_equip_box)

	v.add_child(_section("АРТЕФАКТЫ"))
	_art_row = HBoxContainer.new()
	_art_row.add_theme_constant_override("separation", 6)
	v.add_child(_art_row)

	v.add_child(_section("ХАРАКТЕРИСТИКИ"))
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", 8)
	table.add_theme_constant_override("v_separation", 0)
	v.add_child(table)
	for stat: Array in STATS:
		var title := _label(stat[1], 13, COL_MUTED)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		table.add_child(title)
		var value := RichTextLabel.new()
		value.bbcode_enabled = true
		value.fit_content = true
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.scroll_active = false
		value.custom_minimum_size = Vector2(110, 0)
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		value.add_theme_font_override("normal_font", S.head(500, 1))
		value.add_theme_font_size_override("normal_font_size", 13)
		value.add_theme_color_override("default_color", COL_TEXT)
		table.add_child(value)
		_stat_values[stat[0]] = value
	return panel


func _build_backpack_panel() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _box("section", 12))

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var title := _section("РЮКЗАК")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var sort := _make_button("Сортировать")
	sort.custom_minimum_size = Vector2(130, 28)
	sort.pressed.connect(_on_sort_pressed)
	top.add_child(sort)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	var holder := CenterContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(holder)
	_grid = Grid.new()
	_grid.columns = Inventory.GRID_W
	_grid.cell = CELL
	_grid.set_drag_forwarding(Callable(), _grid_can_drop, _grid_drop)
	holder.add_child(_grid)
	return panel


func _build_details_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(270, 0)
	panel.add_theme_stylebox_override("panel", _box("section", 12))

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_section("ПРЕДМЕТ"))

	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(0, 140)
	icon_frame.add_theme_stylebox_override("panel", _box("cell", 8))
	v.add_child(icon_frame)
	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_frame.add_child(_detail_icon)

	_detail_name = _label("Выберите предмет", 20, COL_ACCENT)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_detail_name)

	_detail_meta = _label("", 14, COL_TEXT)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_detail_meta)

	_detail_desc = _label("", 14, COL_MUTED)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_detail_desc)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	v.add_child(buttons)
	_use_button = _make_button("Использовать")
	_use_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_use_button.pressed.connect(_on_use_pressed)
	buttons.add_child(_use_button)
	_drop_button = _make_button("Выбросить [G]")
	_drop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drop_button.pressed.connect(_on_drop_pressed)
	buttons.add_child(_drop_button)
	return panel


## Консоль разработчика: все предметы игры. Их можно перетащить в рюкзак или слот
## снаряжения (каждый раз выдаётся полная стопка), двойной клик кладёт стопку в рюкзак.
func _build_console_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(270, 0)
	panel.add_theme_stylebox_override("panel", _box("section", 12))

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	v.add_child(_section("КОНСОЛЬ · ВСЕ ПРЕДМЕТЫ"))
	var hint := _label("Перетащите предмет в рюкзак или слот. Двойной клик: стопка в рюкзак.", 12, COL_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	for item in _load_catalog():
		list.add_child(_make_catalog_row(item))
	return panel


## Все предметы из папки ресурсов, по категории и названию.
func _load_catalog() -> Array[Item]:
	var items: Array[Item] = []
	for file_name in DirAccess.get_files_at(ITEMS_DIR):
		var clean := file_name.trim_suffix(".remap")   # в собранной игре ресурсы переименованы
		if not clean.ends_with(".tres"):
			continue
		var res := load(ITEMS_DIR + "/" + clean) as Item
		if res != null:
			items.append(res)
	items.sort_custom(func(a: Item, b: Item) -> bool:
		if a.category != b.category:
			return a.category < b.category
		return a.display_name < b.display_name
	)
	return items


func _make_catalog_row(item: Item) -> Control:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 54)
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.icon = _icon(item)
	btn.expand_icon = true
	btn.add_theme_constant_override("icon_max_width", 44)
	btn.add_theme_font_override("font", S.body())
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.text = " " + item.display_name
	btn.clip_text = true
	btn.tooltip_text = "%s\n%s\n%.2f кг" % [item.display_name, item.category_name(), item.weight]
	btn.add_theme_stylebox_override("normal", _box("cell", 5))
	btn.add_theme_stylebox_override("hover", _box("cell_hover", 5))
	btn.add_theme_stylebox_override("pressed", _box("cell_sel", 5))
	btn.set_drag_forwarding(_catalog_drag.bind(item, btn), Callable(), Callable())
	btn.gui_input.connect(_on_catalog_gui_input.bind(item))
	return btn


func _on_catalog_gui_input(event: InputEvent, item: Item) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
		_inventory.dev_give(item, item.max_stack)


func _catalog_drag(_at: Vector2, item: Item, source: Control) -> Variant:
	var grab := (item.grid_size - Vector2i.ONE) / 2
	_start_drag_preview(item, source, Vector2(grab * CELL) + Vector2(CELL, CELL) * 0.5)
	return {"type": DRAG_TYPE, "from": "catalog", "item": item, "grab": grab}


func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label("ВЕС", 14, COL_MUTED))

	_weight_bar = ProgressBar.new()
	_weight_bar.custom_minimum_size = Vector2(380, 16)
	_weight_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_weight_bar.show_percentage = false
	_weight_bar.add_theme_stylebox_override("background", S.flat(Color(0.03, 0.03, 0.022), COL_LINE_SOFT, 1))
	_weight_fill = S.flat(COL_OK)
	_weight_bar.add_theme_stylebox_override("fill", _weight_fill)
	_weight_bar.draw.connect(_draw_weight_ticks)
	row.add_child(_weight_bar)

	_weight_label = _label("0.0 / 50.0 кг", 16, COL_TEXT)
	row.add_child(_weight_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var hint := _label("Перетащить: переместить · G: выбросить · Shift+клик: в слот и обратно · двойной клик: использовать", 13, COL_MUTED)
	row.add_child(hint)
	return row


# --- Обновление содержимого -----------------------------------------------

func _refresh() -> void:
	if _inventory == null:
		return
	if _selected >= _inventory.slots.size() or _inventory.is_slot_empty(_selected):
		_selected = -1
	if _selected_eq != &"" and _inventory.get_equipped(_selected_eq) == null:
		_selected_eq = &""

	_grid.rows = _inventory.grid_h
	_grid.custom_minimum_size = Vector2(Inventory.GRID_W, _inventory.grid_h) * CELL + Vector2.ONE
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for i in range(_inventory.slots.size()):
		if not _inventory.is_slot_empty(i):
			_grid.add_child(_make_item(i))
	_grid.queue_redraw()

	_refresh_equipment()
	_refresh_details()
	_refresh_stats()
	_refresh_weight()


## Перестраивает слоты: основное оружие сверху, под ним броня, пистолет и нож, затем артефакты.
func _refresh_equipment() -> void:
	for box: Control in [_equip_box, _art_row]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()

	_equip_box.add_child(_make_equip_slot(Inventory.SLOT_PRIMARY, Vector2(306, 82)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_equip_box.add_child(row)
	row.add_child(_make_equip_slot(Inventory.SLOT_ARMOR, Vector2(134, 134)))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side)
	side.add_child(_make_equip_slot(Inventory.SLOT_PISTOL, Vector2(166, 64)))
	side.add_child(_make_equip_slot(Inventory.SLOT_MELEE, Vector2(166, 64)))
	for slot_name in Inventory.ARTIFACT_SLOTS:
		_art_row.add_child(_make_equip_slot(slot_name, Vector2(98, 56)))


## Слот снаряжения: пустая рамка (принимает подходящий предмет) или кнопка с предметом.
func _make_equip_slot(slot_name: StringName, min_size: Vector2) -> Control:
	var item := _inventory.get_equipped(slot_name)
	var can_drop := _equip_can_drop.bind(slot_name)
	var drop := _equip_drop.bind(slot_name)

	if item == null:
		var frame := PanelContainer.new()
		frame.custom_minimum_size = min_size
		frame.add_theme_stylebox_override("panel", _box("cell_empty"))
		var title := _label(EQUIP_TITLES[slot_name], 11, COL_MUTED)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(title)
		frame.set_meta("equip_slot", slot_name)
		frame.set_drag_forwarding(Callable(), can_drop, drop)
		return frame

	var btn := _item_button(item, slot_name == _selected_eq, min_size)
	btn.tooltip_text = "%s\n%.2f кг" % [item.display_name, item.weight]
	btn.pressed.connect(_on_equip_pressed.bind(slot_name))
	btn.gui_input.connect(_on_equip_gui_input.bind(slot_name))
	btn.set_meta("equip_slot", slot_name)
	btn.set_drag_forwarding(_equip_drag.bind(slot_name, btn), can_drop, drop)

	if EQUIP_KEYS.has(slot_name):
		var key_label := _label(EQUIP_KEYS[slot_name], 12, COL_ACCENT)
		key_label.position = Vector2(6, 2)
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(key_label)
	return btn


func _item_button(item: Item, selected: bool, min_size: Vector2) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = min_size
	btn.size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _box("cell_sel" if selected else "cell", 5))
	btn.add_theme_stylebox_override("hover", _box("cell_hover", 5))
	btn.add_theme_stylebox_override("pressed", _box("cell_sel", 5))
	# картинка отдельным узлом: так она всегда по центру своих клеток, в любой пропорции
	var picture := TextureRect.new()
	picture.texture = _icon(item)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_left = 5.0
	picture.offset_top = 5.0
	picture.offset_right = -5.0
	picture.offset_bottom = -5.0
	btn.add_child(picture)
	return btn


## Предмет в сетке рюкзака: занимает столько клеток, сколько указано в grid_size.
func _make_item(index: int) -> Control:
	var slot: Dictionary = _inventory.slots[index]
	var item: Item = slot["item"]
	var count: int = slot["count"]

	var btn := _item_button(item, index == _selected, Vector2(item.grid_size * CELL) - Vector2.ONE)
	btn.position = Vector2((slot["pos"] as Vector2i) * CELL) + Vector2.ONE
	btn.tooltip_text = "%s\n%.2f кг" % [item.display_name, item.weight * count]
	btn.pressed.connect(_on_cell_pressed.bind(index))
	btn.gui_input.connect(_on_item_gui_input.bind(index))
	# Предмет можно тащить, а на него можно бросить другой (слияние или обмен)
	btn.set_drag_forwarding(_cell_drag.bind(index, btn), _item_can_drop.bind(btn), _item_drop.bind(btn))
	btn.set_meta("bag_index", index)

	if count > 1:
		var count_label := _label("%d" % count, 14, COL_TEXT)
		count_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		count_label.offset_right = -4
		count_label.offset_bottom = -1
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_label.add_theme_color_override("font_outline_color", Color.BLACK)
		count_label.add_theme_constant_override("outline_size", 4)
		btn.add_child(count_label)
	return btn


## Иконка без прозрачных полей, чтобы большой предмет занимал свои клетки.
func _icon(item: Item) -> Texture2D:
	if item.icon == null:
		return null
	if not _crops.has(item.id):
		var img := item.icon.get_image()
		if img.is_compressed():
			img.decompress()
		var crop := AtlasTexture.new()
		crop.atlas = item.icon
		crop.region = Rect2(img.get_used_rect())
		_crops[item.id] = crop
	return _crops[item.id]


## Характеристики персонажа; если выбран предмет в рюкзаке, показывает, что изменится.
func _refresh_stats() -> void:
	var now := _inventory.get_modifiers()
	var next := now
	var health: float = _player.get("health")
	var max_health: float = _player.get("max_health")
	var dose: float = _player.get("radiation")
	var next_health := health
	var next_dose := dose
	var item: Item = null
	if _selected >= 0 and not _inventory.is_slot_empty(_selected):
		item = _inventory.slots[_selected]["item"]
	if item is Armor or item is Artifact:
		next = _inventory.get_modifiers({_inventory.target_slot_for(item): item})
	elif item != null:
		next_health = minf(health + item.heal_amount, max_health)
		next_dose = maxf(dose - item.radiation_reduce, 0.0)

	_set_stat("health", health, next_health, "%d" % roundi(health), "%d" % roundi(next_health), true, " / %d" % roundi(max_health))
	_set_stat("radiation_dose", dose, next_dose, "%d" % roundi(dose), "%d" % roundi(next_dose), false)
	for key: String in ["damage", "radiation"]:
		_set_stat(key, now[key], next[key], "%d %%" % roundi(now[key] * 100.0), "%d %%" % roundi(next[key] * 100.0), true)
	var base_regen: float = _player.get("regen_rate")
	_set_stat("radiation_heal", now["radiation_heal"], next["radiation_heal"],
		"%.1f /с" % now["radiation_heal"], "%.1f /с" % next["radiation_heal"], true)
	_set_stat("health_regen", now["health_regen"], next["health_regen"],
		"%.1f /с" % now["health_regen"], "%.1f /с" % next["health_regen"], true)
	_set_stat("stamina_regen", now["stamina_regen"], next["stamina_regen"],
		"%.1f /с" % (base_regen + float(now["stamina_regen"])), "%.1f /с" % (base_regen + float(next["stamina_regen"])), true)


func _set_stat(key: String, value: float, next: float, text: String, next_text: String, more_is_good: bool, tail: String = "") -> void:
	var label: RichTextLabel = _stat_values[key]
	var out := text
	if not is_equal_approx(value, next):
		var good := (next > value) == more_is_good
		out += "  → [color=#%s]%s[/color]" % [(S.GOOD if good else S.BAD).to_html(false), next_text]
	label.text = "[right]%s%s[/right]" % [out, tail]


func _refresh_details() -> void:
	var item: Item = null
	var count := 1
	var equipped := _selected_eq != &""
	if equipped:
		item = _inventory.get_equipped(_selected_eq)
	elif not _inventory.is_slot_empty(_selected):
		var slot: Dictionary = _inventory.slots[_selected]
		item = slot["item"]
		count = slot["count"]
	if item == null:
		_detail_icon.texture = null
		_detail_name.text = "Выберите предмет"
		_detail_meta.text = ""
		_detail_desc.text = ""
		_use_button.text = "Использовать"
		_use_button.disabled = true
		_drop_button.disabled = true
		return
	_detail_icon.texture = _icon(item)
	_detail_name.text = item.display_name
	var meta := "%s  ·  %.2f кг" % [item.category_name(), item.weight]
	if count > 1:
		meta += "  ×  %d  =  %.2f кг" % [count, item.weight * count]
	_detail_meta.text = meta
	_detail_desc.text = item.description
	if equipped:
		_use_button.text = "Снять"
	elif item is Weapon or item is Artifact:
		_use_button.text = "В слот"
	elif item is Armor:
		_use_button.text = "Надеть"
	else:
		_use_button.text = "Использовать"
	_use_button.disabled = not (equipped or item.is_usable())
	_drop_button.disabled = false


func _refresh_weight() -> void:
	var total := _inventory.get_total_weight()
	var maximum := _inventory.max_weight
	_weight_bar.max_value = maximum
	_weight_bar.value = total
	_weight_label.text = "%.1f / %.1f кг" % [total, maximum]
	var ratio := total / maximum if maximum > 0.0 else 0.0
	var color := COL_OK
	if ratio >= 0.85:
		color = COL_BAD
	elif ratio >= 0.6:
		color = COL_WARN
	_weight_fill.bg_color = color


# --- Действия -------------------------------------------------------------

func _on_cell_pressed(index: int) -> void:
	# Быстрый перенос: Shift+клик отправляет предмет в подходящий слот снаряжения
	if Input.is_key_pressed(KEY_SHIFT):
		_inventory.equip_from_backpack(index)   # для неподходящих предметов ничего не делает
		return
	_selected = index
	_selected_eq = &""
	_refresh()


func _on_equip_pressed(slot_name: StringName) -> void:
	# Shift+клик по надетому предмету возвращает его в рюкзак
	if Input.is_key_pressed(KEY_SHIFT):
		_inventory.unequip_to_backpack(slot_name)
		return
	_selected_eq = slot_name
	_selected = -1
	_refresh()


func _on_sort_pressed() -> void:
	_selected = -1
	_inventory.sort_items()
	_refresh()


## Двойной клик по предмету: использовать или надеть
func _on_item_gui_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
		if _inventory.use_slot(index, _player):
			_selected = -1
			_refresh.call_deferred()


func _on_equip_gui_input(event: InputEvent, slot_name: StringName) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
		_inventory.unequip_to_backpack(slot_name)


func _on_use_pressed() -> void:
	if _selected_eq != &"":
		_inventory.unequip_to_backpack(_selected_eq)
		return
	if _inventory.use_slot(_selected, _player):
		_refresh()


func _on_drop_pressed() -> void:
	if _selected_eq != &"":
		_drop_equipped(_selected_eq)
	else:
		_drop_slot(_selected)


## Клавиша G: выбрасывает предмет под курсором, а если курсор не над ячейкой, выбранный.
func _drop_under_cursor() -> void:
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null:
		if hovered.has_meta("slot_frame"):
			return   # курсор над слотом брони или артефакта: выбрасывать нечего
		if hovered.has_meta("bag_index"):
			_drop_slot(int(hovered.get_meta("bag_index")))
			return
		if hovered.has_meta("equip_slot"):
			_drop_equipped(hovered.get_meta("equip_slot") as StringName)
			return
	_on_drop_pressed()


## Выбрасывает всю стопку из ячейки на землю перед игроком.
func _drop_slot(index: int) -> void:
	if _inventory.is_slot_empty(index):
		return
	var slot: Dictionary = _inventory.slots[index]
	var item: Item = slot["item"]
	var count: int = slot["count"]
	_inventory.remove_from_slot(index, count)
	_spawn_drop(item, count)


## Выбрасывает предмет из слота снаряжения.
func _drop_equipped(slot_name: StringName) -> void:
	var item := _inventory.take_equipped(slot_name)
	if item != null:
		_spawn_drop(item, 1)


func _spawn_drop(item: Item, count: int) -> void:
	_inventory.item_dropped.emit(item, count)
	var drop := PICKUP_SCENE.instantiate() as Node3D
	drop.set("item", item)
	drop.set("amount", count)
	get_tree().current_scene.add_child(drop)
	drop.global_position = _drop_position()


func _drop_position() -> Vector3:
	var origin: Vector3 = _player.global_position
	var mesh := _player.get_node_or_null("Mesh") as Node3D
	var forward := -mesh.global_transform.basis.z if mesh != null else Vector3.FORWARD
	# Небольшой разброс, чтобы несколько выброшенных предметов не лежали точно друг в друге
	var jitter := Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
	var pos := origin + forward * 1.2 + jitter
	# Опускаем предмет на землю лучом вниз: на склоне он иначе завис бы или ушёл в землю
	var player_body := _player as CharacterBody3D
	if player_body != null:
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, pos + Vector3.DOWN * 3.0, 1)
		query.exclude = [player_body.get_rid()]
		var hit := player_body.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			pos.y = hit["position"].y
	return pos


# --- Перетаскивание ---------------------------------------------------------

## Что перетаскивают: {"type", "from": "bag" + "index"} или {"type", "from": "equip" + "slot"}.
func _is_slot_drag(data: Variant) -> bool:
	return data is Dictionary and data.get("type", "") == DRAG_TYPE and _drag_item(data) != null


func _drag_item(data: Dictionary) -> Item:
	if data.get("from", "bag") == "catalog":
		return data["item"] as Item
	if data.get("from", "bag") == "equip":
		return _inventory.get_equipped(data["slot"] as StringName)
	var index := int(data["index"])
	if _inventory.is_slot_empty(index):
		return null
	return _inventory.slots[index]["item"]


## Предмет под курсором во время перетаскивания, в настоящем размере.
## grab: где курсор находится относительно левого верхнего угла предмета.
func _start_drag_preview(item: Item, source: Control, grab: Vector2) -> void:
	var preview := TextureRect.new()
	preview.texture = _icon(item)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.size = Vector2(item.grid_size * CELL)
	preview.position = -grab
	preview.modulate = Color(1, 1, 1, 0.85)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := Control.new()
	holder.add_child(preview)
	source.set_drag_preview(holder)


func _cell_drag(at: Vector2, index: int, source: Control) -> Variant:
	if _inventory.is_slot_empty(index):
		return null
	var item: Item = _inventory.slots[index]["item"]
	var grab := Vector2i(at / float(CELL)).clamp(Vector2i.ZERO, item.grid_size - Vector2i.ONE)
	_start_drag_preview(item, source, at)
	return {"type": DRAG_TYPE, "from": "bag", "index": index, "grab": grab}


func _equip_drag(_at: Vector2, slot_name: StringName, source: Control) -> Variant:
	var item := _inventory.get_equipped(slot_name)
	if item == null:
		return null
	var grab := (item.grid_size - Vector2i.ONE) / 2
	_start_drag_preview(item, source, Vector2(grab * CELL) + Vector2(CELL, CELL) * 0.5)
	return {"type": DRAG_TYPE, "from": "equip", "slot": slot_name, "grab": grab}


## Клетка, в которую встанет левый верхний угол перетаскиваемого предмета.
func _drop_cell(at: Vector2, data: Dictionary) -> Vector2i:
	return Vector2i((at / float(CELL)).floor()) - (data.get("grab", Vector2i.ZERO) as Vector2i)


func _grid_can_drop(at: Vector2, data: Variant) -> bool:
	if not _is_slot_drag(data):
		return false
	var item := _drag_item(data)
	var pos := _drop_cell(at, data)
	var ok := false
	if data["from"] == "bag":
		ok = _inventory.move_to(int(data["index"]), pos, false)
	else:
		ok = _inventory.fits(item, pos)
	_grid.mark(Rect2i(pos, item.grid_size), ok)
	return ok


func _grid_drop(at: Vector2, data: Variant) -> void:
	var pos := _drop_cell(at, data)
	_selected_eq = &""
	if data["from"] == "catalog":
		_selected = -1
		_inventory.dev_spawn_at(pos, data["item"] as Item)
	elif data["from"] == "bag":
		_selected = int(data["index"])
		_inventory.move_to(_selected, pos)
	else:
		_selected = -1
		_inventory.unequip_to_backpack(data["slot"] as StringName, pos)


## Бросок на предмет считается броском в клетку под курсором
func _item_can_drop(at: Vector2, data: Variant, source: Control) -> bool:
	return _grid_can_drop(source.position + at, data)


func _item_drop(at: Vector2, data: Variant, source: Control) -> void:
	_grid_drop(source.position + at, data)


## В слот снаряжения принимается только подходящий предмет из рюкзака.
func _equip_can_drop(_at: Vector2, data: Variant, slot_name: StringName) -> bool:
	if not _is_slot_drag(data) or data["from"] == "equip":
		return false
	return Inventory.slot_accepts(slot_name, _drag_item(data))


func _equip_drop(_at: Vector2, data: Variant, slot_name: StringName) -> void:
	_selected = -1
	_selected_eq = slot_name
	if data["from"] == "catalog":
		_inventory.dev_equip(slot_name, data["item"] as Item)
	else:
		_inventory.equip_from_backpack(int(data["index"]), slot_name)


## Выбросить на землю можно только то, что реально лежит у игрока (не из каталога).
func _outside_can_drop(_at: Vector2, data: Variant) -> bool:
	return _is_slot_drag(data) and data["from"] != "catalog"


func _outside_drop(_at: Vector2, data: Variant) -> void:
	if data["from"] == "equip":
		_drop_equipped(data["slot"] as StringName)
	else:
		_drop_slot(int(data["index"]))


# --- Помощники оформления ---------------------------------------------------

func _box(kind: String, pad: float = 0.0) -> StyleBoxTexture:
	return S.box(kind, int(BOX_MARGIN[kind]), pad, pad, kind == "panel" or kind == "section")


## Заглавные надписи и крупный текст набраны Oswald, обычный текст — PT Sans Narrow.
func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	var caps := text != "" and text == text.to_upper()
	if caps or font_size >= 20:
		S.font_to(l, S.head(500, 1), font_size, color)
	else:
		S.font_to(l, S.body(), font_size + 2, color)
	return l


## Заголовок раздела с линией до края панели
func _section(text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var mark := ColorRect.new()
	mark.color = COL_ACCENT
	mark.custom_minimum_size = Vector2(3, 14)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	row.add_child(_label(text, 15, COL_TEXT))
	var rule := _line()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(rule)
	return row


func _line() -> Control:
	var r := ColorRect.new()
	r.color = COL_LINE_SOFT
	r.custom_minimum_size = Vector2(0, 1)
	return r


## Деления на шкале веса, каждые 10 %
func _draw_weight_ticks() -> void:
	for i in range(1, 10):
		var x := roundf(_weight_bar.size.x * float(i) / 10.0)
		_weight_bar.draw_line(Vector2(x, 1.0), Vector2(x, _weight_bar.size.y - 1.0), Color(0, 0, 0, 0.75), 2.0)


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox("panel", "TooltipPanel", S.flat(Color(0.06, 0.062, 0.046, 0.97), S.LINE, 1, 8.0))
	t.set_font("font", "TooltipLabel", S.body())
	t.set_font_size("font_size", "TooltipLabel", 16)
	t.set_color("font_color", "TooltipLabel", S.BONE)
	var track := S.flat(Color(0, 0, 0, 0.45))
	track.content_margin_left = 4.0
	track.content_margin_right = 4.0
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("grabber", "VScrollBar", S.flat(S.LINE))
	t.set_stylebox("grabber_highlight", "VScrollBar", S.flat(S.MUTED))
	t.set_stylebox("grabber_pressed", "VScrollBar", S.flat(S.AMBER))
	return t


func _slot_frame(text: String, min_size: Vector2) -> Control:
	# Пустая рамка: слоты снаряжения заработают на этапах оружия и артефактов
	var frame := PanelContainer.new()
	frame.custom_minimum_size = min_size
	frame.add_theme_stylebox_override("panel", _box("cell_empty"))
	frame.set_meta("slot_frame", true)
	if text != "":
		var l := _label(text, 12, COL_MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(l)
	return frame


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_override("font", S.head(500, 1))
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_ACCENT)
	b.add_theme_color_override("font_disabled_color", Color(0.38, 0.37, 0.30, 1.0))
	b.add_theme_stylebox_override("normal", _box("button", 6))
	b.add_theme_stylebox_override("hover", _box("button_hover", 6))
	b.add_theme_stylebox_override("pressed", _box("button_down", 6))
	b.add_theme_stylebox_override("disabled", _box("button_off", 6))
	return b
