extends Control
## Плашка оружия справа внизу: название, силуэт, патроны, режим огня, перезарядка.

const S := preload("res://scripts/ui/ui_style.gd")
const W := 300.0
const H := 100.0

var weapon_name := ""
var icon: Texture2D
var in_magazine := 0
var reserve := 0
var mode_text := ""
var melee := false

var _reload_total := 0.0
var _reload_t := 0.0
var _box: StyleBoxTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = S.box("plate", 20, 0.0, 0.0)
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -22.0 - W
	offset_right = -22.0
	offset_top = -22.0 - H
	offset_bottom = -22.0


func set_weapon(w: Weapon) -> void:
	weapon_name = w.display_name.to_upper()
	icon = w.icon
	_reload_total = 0.0
	queue_redraw()


func set_ammo(mag: int, res: int, mode: String) -> void:
	melee = mode == "БЛИЖНИЙ БОЙ"
	in_magazine = mag
	reserve = res
	mode_text = mode
	_reload_total = 0.0
	queue_redraw()


func start_reload(duration: float) -> void:
	_reload_total = duration
	_reload_t = 0.0


func _process(delta: float) -> void:
	if _reload_total > 0.0:
		_reload_t += delta
		if _reload_t >= _reload_total:
			_reload_total = 0.0
		queue_redraw()


func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	S.text(self, S.head(500, 2), Vector2(14.0, 24.0), weapon_name, 16, S.BONE)
	draw_line(Vector2(14.0, 32.0), Vector2(W - 14.0, 32.0), Color(S.LINE, 0.7), 1.0)
	if icon != null:
		var sz := icon.get_size()
		var k := minf(132.0 / sz.x, 46.0 / sz.y)
		var r := Rect2(Vector2(14.0, 36.0) + (Vector2(132.0, 46.0) - sz * k) * 0.5, sz * k)
		draw_texture_rect(icon, r, false, Color(0.86, 0.83, 0.70, 0.9))
	var right := W - 14.0
	if not melee:
		var res_s := str(reserve)
		S.text(self, S.head(400), Vector2(right, 72.0), res_s, 20, S.MUTED, 2)
		var res_w := S.head(400).get_string_size(res_s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
		S.text(self, S.head(600), Vector2(right - res_w - 10.0, 74.0), str(in_magazine), 42,
			S.AMBER if in_magazine > 0 else S.BAD, 2)
	var reloading := _reload_total > 0.0
	S.text(self, S.body(), Vector2(right, H - 10.0), "Перезарядка" if reloading else mode_text.left(1).to_upper() + mode_text.substr(1).to_lower(), 15,
		S.AMBER if reloading else S.MUTED, 2)
	if reloading:
		var bar := Rect2(14.0, H - 16.0, 150.0, 4.0)
		draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(_reload_t / _reload_total, 0.0, 1.0), 4.0)), S.AMBER)
