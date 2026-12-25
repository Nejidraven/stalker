extends CanvasLayer
## HUD: состояние, оружие, компас, подсказка [F] и уведомления.
## Подключается к узлу из группы "player" и слушает его сигналы.

const S := preload("res://scripts/ui/ui_style.gd")
const Status := preload("res://scripts/ui/hud_status.gd")
const WeaponPlate := preload("res://scripts/ui/hud_weapon.gd")
const Compass := preload("res://scripts/ui/hud_compass.gd")
const Prompt := preload("res://scripts/ui/hud_prompt.gd")
const FX := preload("res://assets/ui/screen_fx.gdshader")
const MAX_NOTES := 5

var _status: Status
var _weapon_box: WeaponPlate
var _compass: Compass
var _prompt: Prompt
var _notes: VBoxContainer
var _fx: ShaderMaterial
var _crosshair: Crosshair

var _player_ref: Node
var _armed: bool = false
var _aiming: bool = false
var _hurt_flash: float = 0.0
var _death: Control
var _last_hp: float = -1.0


func _ready() -> void:
	_build_ui()
	# Откладываем на конец кадра: игрок к этому моменту точно в дереве и в группе
	call_deferred("_connect_player")


func _build_ui() -> void:
	var root := $Root as Control

	_fx = ShaderMaterial.new()
	_fx.shader = FX
	var overlay := ColorRect.new()
	overlay.material = _fx
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_crosshair = Crosshair.new()
	_crosshair.visible = false
	root.add_child(_crosshair)

	_compass = Compass.new()
	root.add_child(_compass)
	_status = Status.new()
	root.add_child(_status)
	_weapon_box = WeaponPlate.new()
	_weapon_box.visible = false
	root.add_child(_weapon_box)
	_prompt = Prompt.new()
	root.add_child(_prompt)

	# экран гибели
	_death = ColorRect.new()
	(_death as ColorRect).color = Color(0.05, 0.01, 0.01, 0.82)
	_death.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death.visible = false
	root.add_child(_death)
	_death.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	_death.add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for pair in [["ВЫ ПОГИБЛИ", S.head(700, 3), 52, S.BLOOD], ["Возвращение в лагерь…", S.body(), 20, S.MUTED]]:
		var line := Label.new()
		line.text = pair[0]
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		S.font_to(line, pair[1], pair[2], pair[3])
		words.add_child(line)

	_notes = VBoxContainer.new()
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.add_theme_constant_override("separation", 4)
	root.add_child(_notes)
	_notes.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notes.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_notes.offset_left = -22.0
	_notes.offset_right = -22.0
	_notes.offset_top = 100.0


func _connect_player() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		push_warning("HUD: игрок не найден (группа 'player')")
		return
	_player_ref = player
	_compass.player = player as Node3D
	player.connect("health_changed", _on_health_changed)
	player.connect("stamina_changed", _on_stamina_changed)
	_on_health_changed(player.get("health"), player.get("max_health"))
	_on_stamina_changed(player.get("stamina"), player.get("max_stamina"))
	player.connect("radiation_changed", _on_radiation_changed)
	_on_radiation_changed(player.get("radiation"), player.get("max_radiation"), 0.0)

	player.connect("died", func() -> void:
		_death.modulate.a = 0.0
		_death.visible = true
		_death.create_tween().tween_property(_death, "modulate:a", 1.0, 0.8))
	player.connect("respawned", func() -> void:
		_death.visible = false
		_last_hp = -1.0
		_hurt_flash = 0.0)

	var weapons := player.get_node_or_null("WeaponController")
	if weapons != null:
		weapons.connect("weapon_changed", _on_weapon_changed)
		weapons.connect("aim_changed", _on_aim_changed)
		weapons.connect("ammo_changed", _on_ammo_changed)
		weapons.connect("reload_started", _on_reload_started)
		weapons.connect("hit_confirmed", _on_hit_confirmed)
		weapons.connect("notice", _on_weapon_notice)

	var interactor := player.get_node_or_null("InteractionArea")
	if interactor != null:
		interactor.connect("focus_changed", _on_focus_changed)
	var inventory := player.get_node_or_null("Inventory")
	if inventory != null:
		inventory.connect("item_added", _on_item_added)
		inventory.connect("rejected", _on_item_rejected)
		inventory.connect("item_dropped", _on_item_dropped)


func _on_health_changed(current: float, maximum: float) -> void:
	if _last_hp >= 0.0 and current < _last_hp - 0.5:
		_hurt_flash = minf(_hurt_flash + 0.25 + (_last_hp - current) / maximum, 0.8)
	_last_hp = current
	_status.hp = current
	_status.hp_max = maximum
	_status.refresh()


func _on_stamina_changed(current: float, maximum: float) -> void:
	_status.stamina = current
	_status.stamina_max = maximum
	_status.refresh()


func _on_radiation_changed(current: float, maximum: float, exposure: float) -> void:
	_status.rad = current
	_status.rad_max = maximum
	_status.exposure = exposure
	_status.refresh()


func _on_weapon_changed(weapon: Weapon) -> void:
	_armed = weapon != null
	if _armed:
		_weapon_box.set_weapon(weapon)
	_apply_weapon_ui()


func _on_aim_changed(aiming: bool) -> void:
	_aiming = aiming
	_apply_weapon_ui()


## Что показывать из оружейного интерфейса. От первого лица при прицеливании
## прицел убирается (целишься по мушке).
var _fp_prev: bool = false


func _process(delta: float) -> void:
	_hurt_flash = maxf(_hurt_flash - delta * 0.9, 0.0)
	var low := 0.0
	if _status.hp_max > 0.0:
		low = clampf(1.0 - _status.hp / (_status.hp_max * 0.35), 0.0, 1.0)
	_fx.set_shader_parameter("hurt", clampf(low * 0.75 + _hurt_flash, 0.0, 0.85))
	_fx.set_shader_parameter("rad", clampf(_status.exposure / 6.0, 0.0, 1.0))
	# вид (1л/3л) меняется отдельно от прицеливания: пересчитываем прицел только при смене вида
	# (каждый кадр нельзя — КПК временно прячет прицел сам)
	if _crosshair == null or _player_ref == null:
		return
	var fp := bool(_player_ref.call("is_first_person"))
	if fp != _fp_prev:
		_fp_prev = fp
		_apply_weapon_ui()


func _apply_weapon_ui() -> void:
	var first_person := _player_ref != null and bool(_player_ref.call("is_first_person"))
	_fp_prev = first_person
	_crosshair.visible = _armed and not (_aiming and first_person)
	_weapon_box.visible = _armed


func _on_ammo_changed(in_magazine: int, reserve: int, mode_text: String) -> void:
	_weapon_box.set_ammo(in_magazine, reserve, mode_text)


func _on_reload_started(duration: float) -> void:
	_weapon_box.start_reload(duration)


func _on_hit_confirmed(killed: bool) -> void:
	_crosshair.flash(killed)


func _on_weapon_notice(text: String) -> void:
	_notify(text, S.BAD)


func _on_focus_changed(target: Node3D) -> void:
	if target == null or not is_instance_valid(target) or not target.has_method("get_prompt"):
		_prompt.show_text("")
		return
	_prompt.show_text(String(target.call("get_prompt")))


func _on_item_added(item: Item, amount: int) -> void:
	var text := "Подобрано: %s" % item.display_name
	if amount > 1:
		text += " ×%d" % amount
	_notify(text, S.AMBER, item.icon)


func _on_item_dropped(item: Item, amount: int) -> void:
	var text := "Выброшено: %s" % item.display_name
	if amount > 1:
		text += " ×%d" % amount
	_notify(text, S.MUTED, item.icon)


func _on_item_rejected(item: Item, reason: String) -> void:
	_notify("%s: %s" % [item.display_name, reason], S.BAD, item.icon)


func _notify(text: String, color: Color, icon: Texture2D = null) -> void:
	while _notes.get_child_count() >= MAX_NOTES:
		var old := _notes.get_child(0)
		_notes.remove_child(old)
		old.queue_free()
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size_flags_horizontal = Control.SIZE_SHRINK_END
	var box := S.flat(Color(S.DARK, 0.78), color, 0, 0.0)
	box.border_width_right = 3
	box.content_margin_left = 12.0
	box.content_margin_right = 14.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	card.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var label := Label.new()
	label.text = text
	S.font_to(label, S.body(), 17, S.BONE if color != S.BAD else S.BAD)
	row.add_child(label)
	if icon != null:
		var pic := TextureRect.new()
		pic.texture = icon
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(34, 22)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pic)
	_notes.add_child(card)

	var tween := card.create_tween()
	tween.tween_interval(2.8)
	tween.tween_property(card, "modulate:a", 0.0, 0.6)
	tween.tween_callback(card.queue_free)
