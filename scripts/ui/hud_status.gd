extends Control
## Плашка состояния слева внизу: здоровье, выносливость, радиация.

const S := preload("res://scripts/ui/ui_style.gd")
const W := 308.0
const ROW := 30.0
const PAD := 10.0
const SEGMENTS := 24

var hp := 100.0
var hp_max := 100.0
var stamina := 100.0
var stamina_max := 100.0
var rad := 0.0
var rad_max := 100.0
var exposure := 0.0

var _ghost := 100.0      # «след» от полученного урона
var _time := 0.0
var _box: StyleBoxTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = S.box("plate", 20, 0.0, 0.0)
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_resize()


func _rad_shown() -> bool:
	return rad > 0.01 or exposure > 0.0


func _resize() -> void:
	var h := PAD * 2.0 + ROW * (3.0 if _rad_shown() else 2.0)
	offset_left = 22.0
	offset_right = 22.0 + W
	offset_top = -22.0 - h
	offset_bottom = -22.0


func refresh() -> void:
	_resize()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_ghost = hp if hp >= _ghost else move_toward(_ghost, hp, delta * hp_max * 0.35)
	queue_redraw()


func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var y := PAD
	if _rad_shown():
		_row(y, "rad", rad / maxf(rad_max, 1.0), 0.0, S.TOXIC, str(roundi(rad)))
		if exposure > 0.0:
			var warn := "ОБЛУЧЕНИЕ +%.1f/с" % exposure
			var wide := S.head().get_string_size(warn, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x + 20.0
			draw_rect(Rect2(0.0, -26.0, wide, 22.0), Color(S.DARK, 0.8))
			draw_rect(Rect2(0.0, -26.0, 3.0, 22.0), S.TOXIC)
			S.text(self, S.head(), Vector2(11.0, -10.0), warn, 15, Color(S.TOXIC, 0.75 + 0.25 * sin(_time * 7.0)))
		y += ROW
	var low := hp < hp_max * 0.3
	var hp_col := S.BLOOD
	if low:
		hp_col = S.BLOOD.lerp(S.BAD, 0.5 + 0.5 * sin(_time * 6.0))
	_row(y, "hp", hp / maxf(hp_max, 1.0), _ghost / maxf(hp_max, 1.0), hp_col, str(ceili(hp)))
	_row(y + ROW, "stamina", stamina / maxf(stamina_max, 1.0), 0.0, S.OCHRE, str(roundi(stamina)))


func _row(y: float, kind: String, frac: float, ghost: float, color: Color, value: String) -> void:
	var c := Vector2(24.0, y + ROW * 0.5)
	var icon_col := color.lightened(0.25)
	match kind:
		"hp":
			draw_rect(Rect2(c + Vector2(-3, -9), Vector2(6, 18)), icon_col)
			draw_rect(Rect2(c + Vector2(-9, -3), Vector2(18, 6)), icon_col)
		"stamina":
			draw_colored_polygon(PackedVector2Array([c + Vector2(2, -10), c + Vector2(-7, 2),
				c + Vector2(-1, 2), c + Vector2(-3, 10), c + Vector2(7, -2), c + Vector2(1, -2)]), icon_col)
		"rad":
			for i in 3:
				var a := -PI / 2.0 + TAU * float(i) / 3.0
				var pts := PackedVector2Array()
				for k in 7:
					var t := a - 0.5 + float(k) / 6.0
					pts.append(c + Vector2(cos(t), sin(t)) * 10.0)
				for k in 7:
					var t2 := a + 0.5 - float(k) / 6.0
					pts.append(c + Vector2(cos(t2), sin(t2)) * 3.5)
				draw_colored_polygon(pts, icon_col)
			draw_circle(c, 1.8, icon_col)
	var x0 := 44.0
	var bw := 208.0
	var sw := bw / float(SEGMENTS)
	for i in SEGMENTS:
		var r := Rect2(x0 + sw * float(i), y + 9.0, sw - 2.0, ROW - 18.0)
		draw_rect(r.grow(1.0), Color(0, 0, 0, 0.6))
		draw_rect(r, Color(0.16, 0.16, 0.12, 0.9))
		var fill := clampf(frac * float(SEGMENTS) - float(i), 0.0, 1.0)
		var trail := clampf(ghost * float(SEGMENTS) - float(i), 0.0, 1.0)
		if trail > fill:
			draw_rect(Rect2(r.position, Vector2(r.size.x * trail, r.size.y)), Color(0.85, 0.78, 0.6, 0.55))
		if fill > 0.0:
			var f := Rect2(r.position, Vector2(r.size.x * fill, r.size.y))
			draw_rect(f, color)
			draw_rect(Rect2(f.position, Vector2(f.size.x, 3.0)), color.lightened(0.22))
	S.text(self, S.head(), Vector2(W - 14.0, y + ROW * 0.5 + 7.0), value, 19,
		S.BAD if kind == "hp" and hp < hp_max * 0.3 else S.BONE, 2)
