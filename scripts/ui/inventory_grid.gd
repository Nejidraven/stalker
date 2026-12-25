extends Control
## Сетка рюкзака: слитные клетки и подсветка места, куда встанет перетаскиваемый предмет.

const S := preload("res://scripts/ui/ui_style.gd")

var columns := 10
var rows := 14
var cell := 50

var _mark := Rect2i()
var _mark_ok := false


func _ready() -> void:
	custom_minimum_size = Vector2(columns, rows) * cell + Vector2.ONE


func mark(rect: Rect2i, ok: bool) -> void:
	_mark = rect.intersection(Rect2i(0, 0, columns, rows))
	_mark_ok = ok
	queue_redraw()


func clear_mark() -> void:
	if _mark.has_area():
		_mark = Rect2i()
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		clear_mark()


func _process(_delta: float) -> void:
	if _mark.has_area() and not get_global_rect().has_point(get_global_mouse_position()):
		clear_mark()


func _draw() -> void:
	var full := Vector2(columns, rows) * cell
	draw_rect(Rect2(Vector2.ZERO, full), Color(0.038, 0.040, 0.030, 0.96))
	var line := Color(S.LINE, 0.42)
	for x in columns + 1:
		draw_line(Vector2(x * cell + 0.5, 0.0), Vector2(x * cell + 0.5, full.y), line, 1.0)
	for y in rows + 1:
		draw_line(Vector2(0.0, y * cell + 0.5), Vector2(full.x, y * cell + 0.5), line, 1.0)
	if _mark.has_area():
		var r := Rect2(Vector2(_mark.position * cell), Vector2(_mark.size * cell))
		var col := S.GOOD if _mark_ok else S.BAD
		draw_rect(r, Color(col, 0.28))
		draw_rect(r, col, false, 2.0)
