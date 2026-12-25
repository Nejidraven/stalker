class_name Crosshair
extends Control
## Прицел в центре экрана: три чёрточки и точка. Попадание отмечается крестиком,
## смертельное — красным.

const S := preload("res://scripts/ui/ui_style.gd")
const FLASH := 0.22

var _flash: float = 0.0
var _flash_kill: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func flash(killed: bool) -> void:
	_flash = FLASH
	_flash_kill = killed
	queue_redraw()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var color := Color(S.BONE.lightened(0.25), 0.9)
	var gap := 7.0
	var length := 7.0
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		var a := c + dir * gap
		var b := c + dir * (gap + length)
		draw_line(a, b, Color(0, 0, 0, 0.65), 3.5)
		draw_line(a, b, color, 1.5)
	draw_circle(c, 2.0, Color(0, 0, 0, 0.65))
	draw_circle(c, 1.1, color)
	if _flash > 0.0:
		var hit := Color(S.BAD if _flash_kill else S.AMBER, clampf(_flash / FLASH * 1.6, 0.0, 1.0))
		var reach := 15.0 if _flash_kill else 12.0
		for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var n := dir.normalized()
			draw_line(c + n * 6.0, c + n * reach, Color(0, 0, 0, 0.6 * hit.a), 4.0)
			draw_line(c + n * 6.0, c + n * reach, hit, 2.0)
