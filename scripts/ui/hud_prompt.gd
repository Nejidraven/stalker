extends Control
## Подсказка взаимодействия: клавиша и действие.

const S := preload("res://scripts/ui/ui_style.gd")

var _text := ""
var _plate: StyleBoxTexture
var _key: StyleBoxTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = S.box("plate", 20, 0.0, 0.0)
	_key = S.box("keycap", 8, 0.0, 0.0)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -300.0
	offset_right = 300.0
	offset_top = -190.0
	offset_bottom = -146.0
	visible = false


func show_text(t: String) -> void:
	_text = t
	visible = t != ""
	queue_redraw()


func _draw() -> void:
	var tw := S.body().get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 21).x
	var total := 32.0 + 12.0 + tw + 32.0
	var x := (size.x - total) * 0.5
	draw_style_box(_plate, Rect2(x, 0.0, total, 44.0))
	draw_style_box(_key, Rect2(x + 16.0, 6.0, 32.0, 32.0))
	S.text(self, S.head(600), Vector2(x + 32.0, 29.0), "F", 18, S.BONE, 1)
	S.text(self, S.body(), Vector2(x + 60.0, 29.0), _text, 21, S.BONE)
