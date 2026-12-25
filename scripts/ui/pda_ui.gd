extends Control
## Экран КПК «ФТУ Монолит» в стиле электронных чернил. Рисуется кодом, виден одно окно за раз.

const TABS: Array[String] = ["HOME", "DETECT", "MAP", "ARCHIVE", "RADIO"]
const PAPER := Color(0.80, 0.82, 0.76)
const LIGHT := Color(0.70, 0.72, 0.66)
const MID := Color(0.48, 0.50, 0.45)
const INK := Color(0.08, 0.09, 0.08)
const SCAN_TIME := 15.0
const BOOT_TIME := 0.9
const RANGES: Array[float] = [15.0, 30.0, 60.0]
const DET_RANGES: Array[float] = [10.0, 25.0, 50.0]
# карта: прямоугольник поля, панель описания, пределы масштаба (половина высоты поля в метрах)
const MAP_RECT := Rect2(12, 94, 888, 408)
const MAP_INFO := Rect2(12, 510, 888, 92)
const MAP_MIN := 20.0
const MAP_MAX := 200.0
const CONTENT_Y := 28.0
const MARK_KINDS: Array[String] = ["ЗАМЕТКА", "ТАЙНИК", "ОПАСНОСТЬ", "ЦЕЛЬ"]
const MARK_TEXT_MAX := 90
const SIDES_RU: Array[String] = ["С", "СВ", "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ"]
const COMPASS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

const ENTRIES: Array[Dictionary] = [
	{"title": "СЕРДЦЕ ЭХО", "type": "ГРАВИТАЦИОННЫЙ", "rad": 0.8, "temp": 4.0, "weight": 0.42,
		"text": "Плотный сгусток, возникающий в центре гравитационных аномалий. Тихо гудит, если рядом есть живое. Хранить только в контейнере из свинцового сплава. Снимает усталость, но копит дозу."},
	{"title": "СТЕКЛЯННАЯ СЛЕЗА", "type": "ЭЛЕКТРИЧЕСКИЙ", "rad": 0.2, "temp": -2.0, "weight": 0.11,
		"text": "Прозрачная капля, застывшая на месте электрических разрядов. Отличный проводник: во время грозы лучше держать её в изолированном кармане. Слабо светится в темноте."},
	{"title": "УГОЛЬНЫЙ ЦВЕТОК", "type": "ТЕРМИЧЕСКИЙ", "rad": 1.4, "temp": 38.0, "weight": 0.90,
		"text": "Тёплый на ощупь даже зимой. Находят у края горячих аномалий. Заметно повышает фон, поэтому носят недолго. Спрос у торговцев стабильно высокий."},
]

const STATIONS: Array[Dictionary] = [
	{"f": 91.5, "name": "ПЕРЕКРЁСТОК", "msg": "Говорит «Перекрёсток». На восточной тропе активность аномалий. Идите по маркерам и не сходите с тропы."},
	{"f": 97.0, "name": "ЦИФРОВОЙ ШУМ", "msg": "7 4 1 9 9 2 0 ... повторяю: 7 4 1 9 9 2 0 ... источник неизвестен."},
	{"f": 103.5, "name": "ЗАСТАВА-3", "msg": "Заставе-3 всем постам: выброс через сорок минут. Укройтесь. Конец связи."},
]

var pda: Node
var player: CharacterBody3D
var tab: int = 0
var boot_t: float = 99.0
var scan_on: bool = false
var scan_frozen: bool = false
var det_on: bool = false
var scan_left: float = 0.0

var _font: Font
var _flash: float = 0.0
var _redraw_t: float = 0.0
var _clock: float = 0.0
var _seen: Dictionary = {}
var _range_i: int = 1
var _cal: float = 0.3
var _map_half: float = 35.0
var _map_center := Vector2.ZERO
var _map_follow: bool = true
var _cursor := Vector2(456, 298)
var _drag: bool = false
var _drag_len: float = 0.0
var _sel: int = -1
var _edit: Dictionary = {}   # пусто — метка сейчас не редактируется
var _det_i: int = 1
var _det_beep: float = 0.0
var _page: int = 0
var _marks: Dictionary = {}
var _freq: float = 97.0


func _ready() -> void:
	_font = ThemeDB.fallback_font
	custom_minimum_size = Vector2(912, 670)
	size = Vector2(912, 670)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func start_boot() -> void:
	boot_t = 0.0
	tab = 0
	scan_on = false
	scan_frozen = false
	det_on = false
	_reset_map()


func _process(delta: float) -> void:
	_clock += delta
	if boot_t < BOOT_TIME:
		boot_t += delta
		if boot_t >= BOOT_TIME:
			_flash = 0.16
			_beep("done")
	_flash = maxf(_flash - delta, 0.0)
	_update_detector(delta)
	_cal = maxf(_cal - delta * 0.012, 0.15)
	if scan_on and not scan_frozen:
		scan_left -= delta
		_update_seen()
		if scan_left <= 0.0:
			scan_left = 0.0
			scan_on = false
			_beep("done")
	_redraw_t += delta
	if _redraw_t >= 0.05:
		_redraw_t = 0.0
		queue_redraw()


# --- ввод --------------------------------------------------------------------

func handle_key(key: int) -> bool:
	if boot_t < BOOT_TIME:
		return true
	if key == KEY_Q:
		_set_tab(tab - 1)
	elif key == KEY_E:
		_set_tab(tab + 1)
	elif key >= KEY_1 and key <= KEY_5:
		_set_tab(key - KEY_1)
	elif key == KEY_UP:
		nav(-1)
	elif key == KEY_DOWN:
		nav(1)
	elif key == KEY_LEFT:
		side(-1)
	elif key == KEY_RIGHT:
		side(1)
	elif key == KEY_F:
		action(0)
	elif key == KEY_X:
		action(1)
	elif key == KEY_C:
		action(2)
	else:
		return false
	return true


func _set_tab(i: int) -> void:
	var n := posmod(i, TABS.size())
	if n == tab:
		return
	tab = n
	det_on = false
	cancel_edit()
	_drag = false
	_flash = 0.16
	_beep("click")


## Вверх-вниз и колесо мыши: дальность, масштаб, выбор строки.
func nav(d: int) -> void:
	if boot_t < BOOT_TIME:
		return
	if tab == 1:
		_det_i = clampi(_det_i - d, 0, DET_RANGES.size() - 1)
	elif tab == 2:
		_pan(Vector2(0.0, float(d)) * _map_half * 0.2)
		return
	elif tab == 3:
		_page = posmod(_page + d, ENTRIES.size())
	else:
		return
	_beep("click")


## Влево-вправо: страница архива, частота радио.
func side(d: int) -> void:
	if tab == 2:
		_pan(Vector2(float(d), 0.0) * _map_half * 0.2)
	elif tab == 3:
		_page = posmod(_page + d, ENTRIES.size())
		_flash = 0.12
		_beep("click")
	elif tab == 4:
		_freq = clampf(_freq + d * 0.5, 88.0, 108.0)


func action(i: int) -> void:
	if tab == 1 and i == 0:
		det_on = not det_on
		_beep("raise" if det_on else "lower")
	elif tab == 3 and i == 0:
		_marks[_page] = not bool(_marks.get(_page, false))
		_beep("click")
	elif tab == 2:
		var m := _map_focus_mark()
		if i == 0:
			if m >= 0:
				_begin_edit(m)
			else:
				_begin_edit(-1, _map_to_world(_cursor if MAP_RECT.has_point(_cursor) else MAP_RECT.get_center()))
		elif i == 1 and m >= 0:
			_delete_mark(m)
		elif i == 2:
			_map_follow = true
			_beep("click")


func _beep(kind: String) -> void:
	if pda != null:
		pda.call("beep", kind)


# --- данные ------------------------------------------------------------------

func _yaw() -> float:
	return float(pda.call("get_yaw"))


func _rel(world: Vector3) -> Vector2:
	var d := world - player.global_position
	var y := _yaw()
	var f := Vector2(-sin(y), -cos(y))
	var r := Vector2(cos(y), -sin(y))
	return Vector2(d.x * r.x + d.z * r.y, d.x * f.x + d.z * f.y)


func _contacts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in get_tree().get_nodes_in_group("anomaly"):
		var nd := n as Node3D
		if nd != null:
			out.append({"node": nd, "pos": nd.global_position, "type": "anom",
				"label": "ELEC" if int(nd.get("kind")) == 0 else "FIRE", "r": float(nd.get("radius"))})
	for n in get_tree().get_nodes_in_group("radiation_zone"):
		var nd := n as Node3D
		if nd != null:
			out.append({"node": nd, "pos": nd.global_position, "type": "rad", "label": "RAD", "r": float(nd.get("radius"))})
	for n in get_tree().get_nodes_in_group("target_dummy"):
		var nd := n as Node3D
		if nd != null:
			out.append({"node": nd, "pos": nd.global_position, "type": "obj", "label": "OBJ", "r": 0.0})
	return out


func _update_seen() -> void:
	var rng: float = RANGES[_range_i]
	var sweep := fposmod(_clock * TAU / 3.0, TAU)
	for ct in _contacts():
		var rel := _rel(ct["pos"])
		if rel.length() > rng + float(ct["r"]):
			continue
		var a := atan2(rel.x, rel.y)
		if fposmod(sweep - a, TAU) < 0.5:
			if not _seen.has(ct["node"]):
				_beep("click")
			_seen[ct["node"]] = _clock


func _bearing_name(rel: Vector2) -> String:
	var deg := fposmod(rad_to_deg(atan2(rel.x, rel.y)), 360.0)
	return "%d°" % roundi(deg)


# --- рисование -----------------------------------------------------------------

func _txt(text: String, pos: Vector2, fsize: int, col: Color = INK) -> void:
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, col)


func _txt_r(text: String, right_x: float, y: float, fsize: int, col: Color = INK) -> void:
	draw_string(_font, Vector2(right_x - 600.0, y), text, HORIZONTAL_ALIGNMENT_RIGHT, 600.0, fsize, col)


func _txt_c(text: String, cx: float, y: float, fsize: int, col: Color = INK) -> void:
	draw_string(_font, Vector2(cx - 300.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, 600.0, fsize, col)


func _bar(rect: Rect2, frac: float) -> void:
	draw_rect(rect, LIGHT)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(frac, 0.0, 1.0), rect.size.y)), INK)
	draw_rect(rect, INK, false, 2.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	if pda != null and boot_t < BOOT_TIME and float(pda.get("battery")) > 0.0:
		_draw_boot()
		_draw_corners()
		return
	if _flash > 0.1:
		draw_rect(Rect2(Vector2.ZERO, size), INK)
		return
	if pda == null or player == null:
		return
	if float(pda.get("battery")) <= 0.0:
		_txt_c("BATTERY DEPLETED", 456.0, 300.0, 40)
		return
	draw_set_transform(Vector2(0, 28), 0.0, Vector2.ONE)
	_draw_header()
	match tab:
		0: _draw_home()
		1: _draw_detector()
		2: _draw_map()
		3: _draw_archive()
		4: _draw_radio()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_footer()
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.3 * _flash / 0.1))
	_draw_corners()


func _draw_header() -> void:
	_txt("FTU MONOLITH  V3.4", Vector2(20, 34), 26)
	var info := "%d%% BATT    %s    %s" % [roundi(float(pda.get("battery"))), String(pda.call("clock_text")), String(pda.call("heading_text"))]
	_txt_r(info, 892.0, 34.0, 22)
	draw_line(Vector2(0, 46), Vector2(912, 46), INK, 3.0)
	var w := 912.0 / TABS.size()
	for i in TABS.size():
		var r := Rect2(i * w, 50, w, 36)
		if i == tab:
			draw_rect(r, INK)
			_txt_c(TABS[i], r.get_center().x, 76.0, 20, PAPER)
		else:
			draw_rect(r, MID, false, 1.0)
			_txt_c(TABS[i], r.get_center().x, 76.0, 20)


func _draw_footer() -> void:
	var hint := ""
	match tab:
		0: hint = "Q/E  SECTION      T  LOWER"
		1: hint = "F  DETECTOR ON/OFF     UP/DOWN  RANGE     Q/E  SECTION"
		2: hint = "ЛКМ  двигать     ПКМ  метка     КОЛЕСО  масштаб     C  ко мне     X  удалить     Q/E  раздел"
		3: hint = "LEFT/RIGHT  PAGE      F  BOOKMARK"
		4: hint = "LEFT/RIGHT  TUNE      Q/E  SECTION"
	draw_line(Vector2(0, 634), Vector2(912, 634), MID, 1.0)
	_txt(hint, Vector2(20, 658), 16, MID)


## Скруглённые углы стекла: углы закрашены цветом корпуса
func _draw_corners() -> void:
	var rad := 34.0
	var col := Color(0.04, 0.045, 0.04)
	var w := size.x
	var h := size.y
	var corners: Array[Array] = [
		[Vector2(0, 0), Vector2(rad, rad), 180.0],
		[Vector2(w, 0), Vector2(w - rad, rad), 270.0],
		[Vector2(w, h), Vector2(w - rad, h - rad), 0.0],
		[Vector2(0, h), Vector2(rad, h - rad), 90.0],
	]
	for cn in corners:
		var pts := PackedVector2Array([cn[0]])
		var c: Vector2 = cn[1]
		var a0: float = cn[2]
		for i in range(0, 13):
			var a := deg_to_rad(a0 + 90.0 * float(i) / 12.0)
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, col)


func _draw_boot() -> void:
	var c := Vector2(456.0, 250.0)
	var k := clampf(boot_t / BOOT_TIME, 0.0, 1.0)
	_txt_c("FTU", c.x, c.y - 40.0, 30, MID)
	_txt_c("MONOLITH", c.x, c.y + 20.0, 72)
	_txt_c("FIELD TERMINAL  V3.4", c.x, c.y + 58.0, 22, MID)
	var bar := Rect2(206, 350, 500, 20)
	draw_rect(bar, INK, false, 3.0)
	var n := int(k * 25.0)
	for i in n:
		draw_rect(Rect2(210.0 + float(i) * 19.6, 354.0, 15.0, 12.0), INK)
	_txt_r("%d%%" % int(k * 100.0), 706.0, 346.0, 18)
	var lines: Array[String] = ["CORE .............. OK", "SENSOR ARRAY ..... OK", "RADIATION PROBE .. OK", "ZONE RELAY 03 .... LINK", "LOADING INTERFACE"]
	var marks: Array[float] = [0.10, 0.30, 0.50, 0.70, 0.88]
	for i in lines.size():
		if k >= marks[i]:
			_txt(lines[i], Vector2(206.0, 414.0 + float(i) * 28.0), 20, INK if i < lines.size() - 1 or fmod(_clock, 0.4) < 0.2 else MID)
	if boot_t < 0.1:
		draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 1.0 - boot_t / 0.1))


# HOME ---------------------------------------------------------------------------

func _draw_home() -> void:
	var rad := float(pda.call("rad_rate"))
	var frac := clampf(log(1.0 + rad) / log(101.0), 0.0, 1.0)
	var c := Vector2(240, 330)
	draw_arc(c, 172.0, PI, TAU, 64, INK, 4.0)
	draw_arc(c, 150.0, PI, TAU, 64, MID, 2.0)
	for i in range(0, 11):
		var a := PI + PI * float(i) / 10.0
		var d := Vector2(cos(a), sin(a))
		var major := i % 5 == 0
		draw_line(c + d * 150.0, c + d * (176.0 if major else 164.0), INK, 3.0 if major else 2.0)
	var labels: Array[String] = ["0", "3", "15", "40", "100"]
	var lpos: Array[int] = [0, 3, 6, 8, 10]
	for k in labels.size():
		var a2 := PI + PI * float(lpos[k]) / 10.0
		var p := c + Vector2(cos(a2), sin(a2)) * 196.0
		_txt_c(labels[k], p.x, p.y + 6.0, 16)
	var na := PI + PI * frac
	draw_line(c, c + Vector2(cos(na), sin(na)) * 140.0, INK, 5.0)
	draw_circle(c, 9.0, INK)
	var status := "BACKGROUND NORMAL"
	if rad >= 40.0:
		status = "LETHAL"
	elif rad >= 15.0:
		status = "DANGEROUS"
	elif rad >= 3.0:
		status = "ELEVATED"
	_txt_c(status, c.x, c.y - 62.0, 20)
	_txt_c("%.2f" % rad, c.x, c.y + 62.0, 54)
	_txt_c("µSv/h", c.x, c.y + 92.0, 22)
	var dose := float(player.get("radiation"))
	var dose_max := float(player.get("max_radiation"))
	_txt("ACCUMULATED DOSE", Vector2(40, 468), 18)
	_bar(Rect2(40, 478, 400, 22), dose / maxf(dose_max, 1.0))
	_txt_r("%d / %d" % [roundi(dose), roundi(dose_max)], 440.0, 524.0, 18)

	var hp := float(player.get("health"))
	var hp_max := float(player.get("max_health"))
	var st := float(player.get("stamina"))
	var st_max := float(player.get("max_stamina"))
	_txt("HEALTH", Vector2(500, 130), 20)
	_txt_r("%d / %d" % [roundi(hp), roundi(hp_max)], 888.0, 130.0, 20)
	_bar(Rect2(500, 138, 388, 24), hp / maxf(hp_max, 1.0))
	_txt("STAMINA", Vector2(500, 196), 20)
	_txt_r("%d / %d" % [roundi(st), roundi(st_max)], 888.0, 196.0, 20)
	_bar(Rect2(500, 204, 388, 24), st / maxf(st_max, 1.0))
	_txt("TEMP", Vector2(500, 266), 20)
	_txt_r("%+.1f °C" % float(pda.call("temp_c")), 888.0, 266.0, 20)
	_txt("PRESSURE", Vector2(500, 298), 20)
	_txt_r("%d mmHg" % roundi(float(pda.call("pressure"))), 888.0, 298.0, 20)
	draw_line(Vector2(500, 316), Vector2(888, 316), MID, 1.0)

	var title := "STATUS"
	var body := "Все системы в норме. Радиационный фон допустимый."
	var alert := false
	if rad >= 15.0:
		title = "! RADIATION"
		body = "Опасный уровень радиации. Немедленно покиньте зону."
		alert = true
	elif hp / maxf(hp_max, 1.0) < 0.3:
		title = "! CRITICAL"
		body = "Критическое состояние. Нужна медпомощь."
		alert = true
	elif dose / maxf(dose_max, 1.0) > 0.5:
		title = "! DOSE"
		body = "Накоплена высокая доза. Используйте антирад."
		alert = true
	var box := Rect2(500, 330, 388, 200)
	if alert:
		draw_rect(box, INK)
		_txt(title, Vector2(516, 370), 28, PAPER)
		draw_multiline_string(_font, Vector2(516, 408), body, HORIZONTAL_ALIGNMENT_LEFT, 356.0, 22, 5, PAPER)
	else:
		draw_rect(box, INK, false, 3.0)
		_txt(title, Vector2(516, 370), 28)
		draw_multiline_string(_font, Vector2(516, 408), body, HORIZONTAL_ALIGNMENT_LEFT, 356.0, 22, 5, INK)


# DETECT -------------------------------------------------------------------------

## Артефакты на земле: подбираемые предметы категории ARTIFACT
func _artifacts() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in get_tree().get_nodes_in_group("interactable"):
		var nd := n as Node3D
		if nd == null:
			continue
		var it: Variant = nd.get("item")
		if it != null and int(it.get("category")) == 3:
			out.append(nd)
	return out


## Ближайший артефакт в радиусе: {"d", "a" (угол от направления взгляда), "rel"} или пустой словарь
func _det_target() -> Dictionary:
	var best: Dictionary = {}
	var rng: float = DET_RANGES[_det_i]
	for nd in _artifacts():
		var rel := _rel(nd.global_position)
		var d := rel.length()
		if d <= rng and (best.is_empty() or d < float(best["d"])):
			best = {"d": d, "a": atan2(rel.x, rel.y), "rel": rel}
	return best


func _det_strength(tg: Dictionary) -> float:
	if tg.is_empty():
		return 0.0
	var rng: float = DET_RANGES[_det_i]
	var near := 1.0 - float(tg["d"]) / rng
	var align := 0.5 + 0.5 * cos(float(tg["a"]))
	return clampf(near * (0.35 + 0.65 * align), 0.0, 1.0)


func _update_detector(delta: float) -> void:
	if not det_on or boot_t < BOOT_TIME:
		return
	var st := _det_strength(_det_target())
	if st <= 0.0:
		return
	_det_beep -= delta
	if _det_beep <= 0.0:
		_beep("click")
		_det_beep = lerpf(1.1, 0.12, st)


func _draw_detector() -> void:
	var c := Vector2(300, 332)
	var R := 210.0
	var rng: float = DET_RANGES[_det_i]
	var tg := _det_target()
	var st := _det_strength(tg)
	draw_circle(c, R, LIGHT)
	for k in range(1, 4):
		draw_arc(c, R * float(k) / 3.0, 0.0, TAU, 64, MID, 1.5)
	draw_line(c - Vector2(R, 0), c + Vector2(R, 0), MID, 1.0)
	draw_line(c - Vector2(0, R), c + Vector2(0, R), MID, 1.0)
	if det_on:
		# сектор обзора зонда и бегущие кольца
		var cone := PackedVector2Array([c])
		for i in range(0, 13):
			var a := deg_to_rad(-30.0 + 60.0 * float(i) / 12.0)
			cone.append(c + Vector2(sin(a), -cos(a)) * R)
		draw_colored_polygon(cone, Color(INK, 0.10))
		var ph := fposmod(_clock * 0.8, 1.0)
		draw_arc(c, R * ph, 0.0, TAU, 64, Color(INK, 1.0 - ph), 2.0)
		if not tg.is_empty():
			var a2: float = tg["a"]
			var rr := clampf(float(tg["d"]) / rng, 0.0, 1.0) * (R - 14.0)
			var p := c + Vector2(sin(a2), -cos(a2)) * rr
			var pulse := 8.0 + 6.0 * st * (0.5 + 0.5 * sin(_clock * 10.0))
			draw_circle(p, pulse, Color(INK, 0.25))
			draw_circle(p, 6.0, INK)
			draw_line(c, p, INK, 2.0)
	draw_arc(c, R, 0.0, TAU, 96, INK, 4.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(7, 8), c + Vector2(-7, 8)]), INK)
	_txt_c("%d m" % roundi(rng), c.x, c.y - R + 24.0, 16)

	var rx := 540.0
	var head := "DETECTOR OFF"
	if det_on:
		head = "SEARCHING" if tg.is_empty() else "SIGNAL"
	_txt(head, Vector2(rx, 134), 30)
	_txt("RANGE  %d m" % roundi(rng), Vector2(rx, 166), 20)
	draw_line(Vector2(rx, 186), Vector2(888, 186), MID, 1.0)
	_txt("DISTANCE", Vector2(rx, 222), 18, MID)
	_txt("BEARING", Vector2(rx, 322), 18, MID)
	_txt("SIGNAL", Vector2(rx, 414), 18, MID)
	if det_on and not tg.is_empty():
		_txt("%.1f m" % float(tg["d"]), Vector2(rx, 272), 52)
		var da := rad_to_deg(float(tg["a"]))
		var hint := "AHEAD" if absf(da) < 12.0 else ("TURN RIGHT" if da > 0.0 else "TURN LEFT")
		_txt(hint, Vector2(rx, 366), 30)
	else:
		_txt("-- . -", Vector2(rx, 272), 52, MID)
		_txt("--", Vector2(rx, 366), 30, MID)
	_bar(Rect2(rx, 426, 348, 24), st)
	var br := Rect2(rx, 480, 348, 52)
	if det_on:
		draw_rect(br, INK)
	else:
		draw_rect(br, INK, false, 2.0)
	_txt_c("F  DETECTOR " + ("ON" if det_on else "OFF"), br.get_center().x, br.get_center().y + 8.0, 22, PAPER if det_on else INK)


# MAP ----------------------------------------------------------------------------
# Север сверху. Мышь ведёт курсор по экрану КПК: ЛКМ таскает карту и выбирает метку,
# ПКМ ставит новую метку (или правит свою), колесо меняет масштаб.

func map_open() -> bool:
	return tab == 2 and boot_t >= BOOT_TIME


func is_typing() -> bool:
	return map_open() and not _edit.is_empty()


func _reset_map() -> void:
	_edit = {}
	_drag = false
	_sel = -1
	_map_follow = true
	_cursor = MAP_RECT.get_center()


func _map_scale() -> float:
	return (MAP_RECT.size.y * 0.5) / _map_half


func _view_center() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z) if _map_follow else _map_center


func _world_to_map(w: Vector2) -> Vector2:
	return MAP_RECT.get_center() + (w - _view_center()) * _map_scale()


func _map_to_world(p: Vector2) -> Vector2:
	return _view_center() + (p - MAP_RECT.get_center()) / _map_scale()


func _pan(delta_m: Vector2) -> void:
	_map_center = (_view_center() + delta_m).clamp(Vector2(-250, -250), Vector2(250, 250))
	_map_follow = false
	queue_redraw()


func _zoom(factor: float) -> void:
	var anchor := _map_to_world(_cursor)
	_map_half = clampf(_map_half * factor, MAP_MIN, MAP_MAX)
	# при слежении за игроком масштаб идёт от центра, иначе точка под курсором остаётся на месте
	if not _map_follow and MAP_RECT.has_point(_cursor):
		_map_center += anchor - _map_to_world(_cursor)
	_beep("click")
	queue_redraw()


func map_motion(rel: Vector2) -> void:
	if not _edit.is_empty():
		_cursor = (_cursor + rel).clamp(Vector2(8, 90), Vector2(904, 602))
		queue_redraw()
		return
	_cursor = (_cursor + rel).clamp(Vector2(8, 90), Vector2(904, 602))
	if _drag:
		_drag_len += rel.length()
		if _drag_len > 6.0:
			_pan(-rel / _map_scale())
	queue_redraw()


func map_button(button: int, pressed: bool) -> void:
	if button == MOUSE_BUTTON_LEFT and not pressed:
		if _drag and _drag_len <= 6.0:
			var hit := _map_pick(_cursor)
			_sel = int(hit["mark"]) if not hit.is_empty() else -1
		_drag = false
		queue_redraw()
		return
	if not pressed:
		return
	if not _edit.is_empty():
		if button == MOUSE_BUTTON_LEFT:
			_edit_click(_cursor)
		queue_redraw()
		return
	if button == MOUSE_BUTTON_WHEEL_UP:
		_zoom(1.0 / 1.25)
	elif button == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom(1.25)
	elif button == MOUSE_BUTTON_LEFT:
		for bt in _map_buttons():
			if (bt["rect"] as Rect2).has_point(_cursor):
				_press_button(String(bt["id"]))
				queue_redraw()
				return
		if MAP_RECT.has_point(_cursor):
			_drag = true
			_drag_len = 0.0
	elif button == MOUSE_BUTTON_RIGHT and MAP_RECT.has_point(_cursor):
		var hit2 := _map_pick(_cursor)
		if not hit2.is_empty() and int(hit2["mark"]) >= 0:
			_begin_edit(int(hit2["mark"]))
		else:
			_begin_edit(-1, _map_to_world(_cursor))
	queue_redraw()


func _press_button(id: String) -> void:
	match id:
		"in": _zoom(1.0 / 1.25)
		"out": _zoom(1.25)
		"me":
			_map_follow = true
			_beep("click")
		"edit":
			if _sel >= 0:
				_begin_edit(_sel)
		"del":
			if _sel >= 0:
				_delete_mark(_sel)


func _map_buttons() -> Array[Dictionary]:
	var x := MAP_RECT.end.x - 50.0
	var out: Array[Dictionary] = [
		{"id": "in", "rect": Rect2(x, MAP_RECT.position.y + 8, 42, 40), "text": "+"},
		{"id": "out", "rect": Rect2(x, MAP_RECT.position.y + 54, 42, 40), "text": "−"},
		{"id": "me", "rect": Rect2(MAP_RECT.end.x - 120, MAP_RECT.end.y - 48, 112, 40), "text": "КО МНЕ"},
	]
	if _sel >= 0 and _sel < _mark_list().size():
		out.append({"id": "edit", "rect": Rect2(MAP_INFO.end.x - 160, MAP_INFO.position.y + 8, 150, 34), "text": "ИЗМЕНИТЬ"})
		out.append({"id": "del", "rect": Rect2(MAP_INFO.end.x - 160, MAP_INFO.position.y + 50, 150, 34), "text": "УДАЛИТЬ"})
	return out


# --- свои метки

func _mark_list() -> Array:
	return pda.get("marks") as Array


## Метка, к которой относятся клавиши: под курсором, иначе выбранная
func _map_focus_mark() -> int:
	var hit := _map_pick(_cursor)
	if not hit.is_empty() and int(hit["mark"]) >= 0:
		return int(hit["mark"])
	return _sel if _sel < _mark_list().size() else -1


func _begin_edit(index: int, pos := Vector2.ZERO) -> void:
	if index >= 0:
		var m: Dictionary = _mark_list()[index]
		_edit = {"index": index, "kind": int(m["kind"]), "text": String(m["text"])}
	else:
		_edit = {"index": -1, "kind": 0, "text": "", "pos": pos}
	_drag = false
	_beep("click")
	queue_redraw()


func cancel_edit() -> void:
	if not _edit.is_empty():
		_edit = {}
		queue_redraw()


func _commit_edit() -> void:
	var text := String(_edit["text"]).strip_edges()
	var i := int(_edit["index"])
	if i < 0:
		_sel = int(pda.call("add_mark", _edit["pos"], int(_edit["kind"]), text))
	else:
		pda.call("set_mark", i, int(_edit["kind"]), text)
		_sel = i
	_edit = {}
	_beep("done")
	queue_redraw()


func _delete_mark(i: int) -> void:
	pda.call("remove_mark", i)
	_sel = -1
	_beep("lower")
	queue_redraw()


func type_key(ev: InputEventKey) -> void:
	if _edit.is_empty():
		return
	var k := ev.keycode
	var text := String(_edit["text"])
	if k == KEY_ESCAPE:
		cancel_edit()
		return
	if k == KEY_ENTER or k == KEY_KP_ENTER:
		_commit_edit()
		return
	if k == KEY_TAB:
		_edit["kind"] = (int(_edit["kind"]) + 1) % MARK_KINDS.size()
		_beep("click")
	elif k == KEY_BACKSPACE:
		if ev.ctrl_pressed:
			text = text.left(text.strip_edges(false, true).rfind(" ") + 1)
		else:
			text = text.left(maxi(text.length() - 1, 0))
		_edit["text"] = text
	elif ev.unicode >= 32 and not ev.ctrl_pressed and text.length() < MARK_TEXT_MAX:
		_edit["text"] = text + String.chr(ev.unicode)
	queue_redraw()


func _edit_kind_rect(i: int) -> Rect2:
	return Rect2(176.0 + float(i) * 142.0, 222, 134, 38)


const EDIT_PANEL := Rect2(156, 152, 600, 298)
const EDIT_OK := Rect2(176, 388, 210, 44)
const EDIT_CANCEL := Rect2(398, 388, 160, 44)


func _edit_click(p: Vector2) -> void:
	for i in MARK_KINDS.size():
		if _edit_kind_rect(i).has_point(p):
			_edit["kind"] = i
			_beep("click")
			return
	if EDIT_OK.has_point(p):
		_commit_edit()
	elif EDIT_CANCEL.has_point(p):
		cancel_edit()


# --- объекты на карте

func _map_objects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pp := Vector2(player.global_position.x, player.global_position.z)
	for ct in _contacts():
		var nd := ct["node"] as Node3D
		var o := {"pos": Vector2(nd.global_position.x, nd.global_position.z), "r": float(ct["r"]), "mark": -1}
		if ct["type"] == "rad":
			o.merge({"type": "rad", "label": "РАДИАЦИЯ", "title": "РАДИАЦИЯ",
				"desc": "Заражённый участок. Доза копится, пока вы внутри. Помогают антирад и водка."})
		elif ct["type"] == "anom":
			var elec: bool = ct["label"] == "ELEC"
			o.merge({"type": "anom", "label": "ЭЛЕКТРА" if elec else "ЖАРКА",
				"title": "АНОМАЛИЯ «ЭЛЕКТРА»" if elec else "АНОМАЛИЯ «ЖАРКА»",
				"desc": "Бьёт разрядом всех, кто зайдёт в круг. Обходите стороной." if elec else "Обжигает пламенем всех, кто подойдёт близко. Обходите стороной."})
		elif nd.is_in_group("enemy"):
			if nd.get("_dead") == true or pp.distance_to(o["pos"]) > 60.0:
				continue
			o.merge({"type": "enemy", "label": "ВРАГ", "title": "ПРОТИВНИК",
				"desc": "Вооружён. Стреляет, если заметит вас или услышит выстрелы."})
		else:
			o.merge({"type": "target", "label": "", "title": "МИШЕНЬ", "desc": "Мишень для пристрелки оружия."})
		out.append(o)
	for n in get_tree().get_nodes_in_group("interactable"):
		var nd2 := n as Node3D
		if nd2 == null:
			continue
		var it: Variant = nd2.get("item")
		if it == null:
			continue
		out.append({"type": "item", "pos": Vector2(nd2.global_position.x, nd2.global_position.z), "r": 0.0, "mark": -1,
			"label": "", "title": String(it.get("display_name")), "desc": String(it.get("description"))})
	var marks := _mark_list()
	for i in marks.size():
		var m: Dictionary = marks[i]
		var kind := clampi(int(m["kind"]), 0, MARK_KINDS.size() - 1)
		var text := String(m["text"])
		var short := text if text.length() <= 22 else text.left(21) + "…"
		out.append({"type": "mark", "pos": Vector2(float(m["x"]), float(m["z"])), "r": 0.0, "mark": i, "kind": kind,
			"label": short if short != "" else MARK_KINDS[kind], "title": "МЕТКА: " + MARK_KINDS[kind],
			"desc": text if text != "" else "Без описания. F или «Изменить», чтобы добавить."})
	return out


## Что находится под курсором: сначала свои метки и точки, потом зоны
func _map_pick(p: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var score := 1.0e9
	if not MAP_RECT.has_point(p):
		return best
	var s := _map_scale()
	for o in _map_objects():
		var at := _world_to_map(o["pos"])
		var d := at.distance_to(p)
		var sc := 1.0e9
		if o["type"] == "mark":
			d = minf(d, (at + Vector2(0, -20)).distance_to(p))
			if d <= 18.0:
				sc = d - 100.0
		elif d <= 16.0:
			sc = d
		elif (o["type"] == "rad" or o["type"] == "anom") and d <= float(o["r"]) * s:
			sc = 100.0 + float(o["r"])
		if sc < score:
			score = sc
			best = o
	return best


func _where(w: Vector2) -> String:
	var d := w - Vector2(player.global_position.x, player.global_position.z)
	var deg := fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
	return "%d м, %s" % [roundi(d.length()), SIDES_RU[int(round(deg / 45.0)) % 8]]


# --- рисование карты

func _circle_pts(c: Vector2, r: float, n: int = 48) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## Круговая зона, обрезанная по краям поля
func _zone(c: Vector2, r: float, fill: Color, dashed: bool) -> void:
	var rect := MAP_RECT
	var box := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var pts := _circle_pts(c, r)
	for poly in Geometry2D.intersect_polygons(pts, box):
		if poly.size() >= 3:
			draw_colored_polygon(poly, fill)
	for i in pts.size():
		if dashed and i % 2 == 1:
			continue
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if rect.has_point(a) and rect.has_point(b):
			draw_line(a, b, INK, 2.0)


## Подпись на светлой подложке, не выходящая за поле
func _tag(text: String, top_center: Vector2, fsize: int, inverted: bool = false) -> void:
	var sz := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize)
	var w := sz.x + 10.0
	var h := float(fsize) + 6.0
	var x := clampf(top_center.x - w * 0.5, MAP_RECT.position.x + 2.0, MAP_RECT.end.x - w - 2.0)
	var y := clampf(top_center.y, MAP_RECT.position.y + 2.0, MAP_RECT.end.y - h - 2.0)
	draw_rect(Rect2(x, y, w, h), INK if inverted else PAPER)
	_txt(text, Vector2(x + 5.0, y + float(fsize)), fsize, PAPER if inverted else INK)


## Своя метка: булавка, остриё стоит на точке
func _pin(at: Vector2, kind: int, selected: bool) -> void:
	var h := at + Vector2(0, -22)
	draw_colored_polygon(PackedVector2Array([at, h + Vector2(-9, 7), h + Vector2(9, 7)]), INK)
	draw_circle(h, 14.0, INK)
	if selected:
		draw_arc(h, 19.0, 0.0, TAU, 32, INK, 2.5)
	match kind:
		0:  # заметка: строчки
			for k in 3:
				draw_line(h + Vector2(-6, -5 + k * 5), h + Vector2(6, -5 + k * 5), PAPER, 2.0)
		1:  # тайник: ящик
			draw_rect(Rect2(h - Vector2(7, 5), Vector2(14, 11)), PAPER, false, 2.0)
			draw_line(h + Vector2(-7, -1), h + Vector2(7, -1), PAPER, 2.0)
		2:  # опасность
			draw_line(h + Vector2(0, -8), h + Vector2(0, 2), PAPER, 3.5)
			draw_circle(h + Vector2(0, 7), 2.2, PAPER)
		_:  # цель
			draw_arc(h, 7.0, 0.0, TAU, 20, PAPER, 2.0)
			draw_circle(h, 2.5, PAPER)


func _draw_map() -> void:
	var rect := MAP_RECT
	var s := _map_scale()
	var view := _view_center()
	draw_rect(rect, LIGHT)
	var step := 10.0 if _map_half <= 45.0 else (25.0 if _map_half <= 110.0 else 50.0)
	var half := rect.size * 0.5 / s
	var line_col := Color(MID, 0.55)
	var gx := ceilf((view.x - half.x) / step) * step
	while gx < view.x + half.x:
		var px := _world_to_map(Vector2(gx, view.y)).x
		draw_line(Vector2(px, rect.position.y), Vector2(px, rect.end.y), line_col, 1.0)
		gx += step
	var gz := ceilf((view.y - half.y) / step) * step
	while gz < view.y + half.y:
		var py := _world_to_map(Vector2(view.x, gz)).y
		draw_line(Vector2(rect.position.x, py), Vector2(rect.end.x, py), line_col, 1.0)
		gz += step

	var objects := _map_objects()
	var hover: Dictionary = _map_pick(_cursor) if _edit.is_empty() else {}
	var inner := rect.grow(-6.0)
	# зоны снизу, точки поверх, подписи и свои метки последними
	for o in objects:
		if o["type"] == "rad":
			_zone(_world_to_map(o["pos"]), float(o["r"]) * s, Color(INK, 0.16), false)
		elif o["type"] == "anom":
			_zone(_world_to_map(o["pos"]), maxf(float(o["r"]) * s, 10.0), Color(INK, 0.10), true)
	for o in objects:
		var p := _world_to_map(o["pos"])
		if not inner.has_point(p):
			continue
		match String(o["type"]):
			"item":
				draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), INK, false, 2.0)
			"target":
				draw_arc(p, 7.0, 0.0, TAU, 20, INK, 2.0)
				draw_circle(p, 2.0, INK)
			"anom":
				draw_arc(p, 8.0, 0.0, TAU, 20, INK, 2.0)
				draw_arc(p, 3.5, 0.0, TAU, 12, INK, 2.0)
			"enemy":
				draw_circle(p, 11.0, INK)
				draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), PAPER, 2.5)
				draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), PAPER, 2.5)

	# игрок: стрелка и сектор обзора
	var me := _world_to_map(Vector2(player.global_position.x, player.global_position.z))
	if inner.has_point(me):
		var yaw := _yaw()
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var perp := Vector2(-fwd.y, fwd.x)
		var cone := PackedVector2Array([me])
		for i in 9:
			var a := deg_to_rad(-30.0 + 7.5 * float(i))
			var tip := me + fwd.rotated(a) * 64.0
			cone.append(tip.clamp(rect.position, rect.end))
		if Geometry2D.triangulate_polygon(cone).size() > 0:
			draw_colored_polygon(cone, Color(INK, 0.14))
		draw_circle(me, 17.0, PAPER)
		draw_colored_polygon(PackedVector2Array([me + fwd * 16.0, me - fwd * 10.0 + perp * 11.0, me - fwd * 4.0, me - fwd * 10.0 - perp * 11.0]), INK)

	for o in objects:
		var p2 := _world_to_map(o["pos"])
		if not inner.has_point(p2):
			continue
		if o["type"] == "rad" or o["type"] == "anom" or o["type"] == "enemy":
			_tag(String(o["label"]), p2 + Vector2(0, 14), 17)
	for o in objects:
		if o["type"] != "mark":
			continue
		var p3 := _world_to_map(o["pos"])
		var i3 := int(o["mark"])
		if inner.has_point(p3):
			_pin(p3, int(o["kind"]), i3 == _sel)
			_tag(String(o["label"]), p3 + Vector2(0, 4), 18, i3 == _sel)
		elif int(o["kind"]) == 3 or i3 == _sel:
			# цель и выбранная метка за краем видны стрелкой у края
			var c := rect.get_center()
			var dir := (p3 - c).normalized()
			var m := rect.grow(-26.0)
			var t := minf((m.size.x * 0.5) / maxf(absf(dir.x), 0.0001), (m.size.y * 0.5) / maxf(absf(dir.y), 0.0001))
			var e := c + dir * t
			var side_v := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([e + dir * 18.0, e + side_v * 10.0, e - side_v * 10.0]), INK)
			_tag(_where(o["pos"]), e - dir * 26.0 + Vector2(0, -12), 16, true)

	# север, масштабная линейка, кнопки
	draw_rect(Rect2(rect.position + Vector2(8, 8), Vector2(42, 48)), PAPER)
	draw_colored_polygon(PackedVector2Array([rect.position + Vector2(29, 13), rect.position + Vector2(37, 29), rect.position + Vector2(21, 29)]), INK)
	_txt_c("С", rect.position.x + 29.0, rect.position.y + 51.0, 20)
	var len_px := step * s
	var base := Vector2(rect.position.x + 14.0, rect.end.y - 16.0)
	draw_rect(Rect2(base + Vector2(-6, -28), Vector2(len_px + 12.0, 36)), PAPER)
	draw_line(base, base + Vector2(len_px, 0), INK, 3.0)
	draw_line(base + Vector2(0, -6), base + Vector2(0, 6), INK, 3.0)
	draw_line(base + Vector2(len_px, -6), base + Vector2(len_px, 6), INK, 3.0)
	_txt_c("%d м" % roundi(step), base.x + len_px * 0.5, base.y - 8.0, 17)
	draw_rect(rect, INK, false, 3.0)

	draw_rect(MAP_INFO, INK, false, 2.0)
	var shown: Dictionary = hover
	if shown.is_empty() and _sel >= 0:
		for o in objects:
			if int(o["mark"]) == _sel:
				shown = o
	if shown.is_empty():
		_txt("Наведите курсор на объект, чтобы прочитать описание.", MAP_INFO.position + Vector2(14, 34), 21)
		_txt("Правая кнопка мыши по карте ставит свою метку.", MAP_INFO.position + Vector2(14, 68), 21, MID)
		if rect.has_point(_cursor):
			_txt_r("КУРСОР: " + _where(_map_to_world(_cursor)), MAP_INFO.end.x - 14.0, MAP_INFO.position.y + 68.0, 18, MID)
	else:
		_txt("%s   ·   %s" % [shown["title"], _where(shown["pos"])], MAP_INFO.position + Vector2(14, 30), 22)
		var wide := MAP_INFO.size.x - 28.0 - (160.0 if _sel >= 0 else 0.0)
		draw_multiline_string(_font, MAP_INFO.position + Vector2(14, 56), String(shown["desc"]),
			HORIZONTAL_ALIGNMENT_LEFT, wide, 19, 2, INK)

	for bt in _map_buttons():
		var r: Rect2 = bt["rect"]
		var over := r.has_point(_cursor) and _edit.is_empty()
		draw_rect(r, INK if over else PAPER)
		draw_rect(r, INK, false, 2.0)
		_txt_c(String(bt["text"]), r.get_center().x, r.get_center().y + 8.0, 26 if String(bt["text"]).length() == 1 else 19, PAPER if over else INK)

	if not _edit.is_empty():
		_draw_edit()
	_draw_cursor(not hover.is_empty())


func _draw_edit() -> void:
	draw_rect(MAP_RECT, Color(PAPER, 0.6))
	draw_rect(EDIT_PANEL, PAPER)
	draw_rect(EDIT_PANEL, INK, false, 4.0)
	_txt("НОВАЯ МЕТКА" if int(_edit["index"]) < 0 else "ИЗМЕНИТЬ МЕТКУ", Vector2(176, 188), 26)
	_txt("Тип (TAB или щелчок):", Vector2(176, 214), 17, MID)
	for i in MARK_KINDS.size():
		var r := _edit_kind_rect(i)
		var on := int(_edit["kind"]) == i
		if on:
			draw_rect(r, INK)
		else:
			draw_rect(r, INK, false, 2.0)
		_txt_c(MARK_KINDS[i], r.get_center().x, r.get_center().y + 7.0, 18, PAPER if on else INK)
	var box := Rect2(176, 272, 560, 104)
	draw_rect(box, LIGHT)
	draw_rect(box, INK, false, 2.0)
	var text := String(_edit["text"])
	var caret := "_" if fmod(_clock, 0.8) < 0.45 else " "
	if text == "":
		_txt(caret + " введите описание", box.position + Vector2(12, 30), 21, MID)
	else:
		draw_multiline_string(_font, box.position + Vector2(12, 30), text + caret,
			HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 24.0, 21, 4, INK, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	for pair in [[EDIT_OK, "СОХРАНИТЬ  (ENTER)"], [EDIT_CANCEL, "ОТМЕНА  (ESC)"]]:
		var r2: Rect2 = pair[0]
		var over := r2.has_point(_cursor)
		draw_rect(r2, INK if over else PAPER)
		draw_rect(r2, INK, false, 2.0)
		_txt_c(String(pair[1]), r2.get_center().x, r2.get_center().y + 7.0, 18, PAPER if over else INK)
	_txt_r("%d/%d" % [text.length(), MARK_TEXT_MAX], 736.0, 416.0, 16, MID)


func _draw_cursor(over: bool) -> void:
	var p := _cursor
	for pass_i in 2:
		var col := PAPER if pass_i == 0 else INK
		var w := 6.0 if pass_i == 0 else 2.5
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(p + d * 5.0, p + d * 17.0, col, w)
		draw_circle(p, 3.5 if pass_i == 0 else 2.0, col)
	if over:
		draw_arc(p, 11.0, 0.0, TAU, 24, INK, 2.0)


# ARCHIVE ------------------------------------------------------------------------

func _draw_archive() -> void:
	var e: Dictionary = ENTRIES[_page]
	_txt("ARTIFACT DATABASE", Vector2(24, 122), 20, MID)
	var frame := Rect2(24, 136, 270, 250)
	draw_rect(frame, LIGHT)
	draw_rect(frame, INK, false, 3.0)
	var fc := frame.get_center()
	for i in range(6):
		var a := _clock * 0.15 * float(_page + 1) + float(i) * 0.35
		var r := 100.0 - float(i) * 15.0
		var pts := PackedVector2Array()
		var sides := 4 + _page
		for k in range(sides + 1):
			var ang := a + TAU * float(k) / float(sides)
			pts.append(fc + Vector2(cos(ang), sin(ang)) * r)
		draw_polyline(pts, INK, 2.0)
	_txt("TYPE", Vector2(24, 416), 18, MID)
	_txt(String(e["type"]), Vector2(110, 416), 20)
	_txt("RAD", Vector2(24, 448), 18, MID)
	_txt("%.1f µSv/h" % float(e["rad"]), Vector2(110, 448), 20)
	_txt("TEMP", Vector2(24, 480), 18, MID)
	_txt("%+.0f °C" % float(e["temp"]), Vector2(110, 480), 20)
	_txt("WEIGHT", Vector2(24, 512), 18, MID)
	_txt("%.2f kg" % float(e["weight"]), Vector2(110, 512), 20)
	_txt(String(e["title"]), Vector2(330, 160), 32)
	draw_line(Vector2(330, 174), Vector2(888, 174), INK, 3.0)
	draw_multiline_string(_font, Vector2(330, 212), String(e["text"]), HORIZONTAL_ALIGNMENT_LEFT, 558.0, 22, 12, INK)
	_txt("PAGE %d/%d" % [_page + 1, ENTRIES.size()], Vector2(330, 540), 20)
	if bool(_marks.get(_page, false)):
		_txt("[*] BOOKMARKED", Vector2(500, 540), 18)
	var labels: Array[String] = ["< PREV", "NEXT >"]
	for i in 2:
		var br := Rect2(716.0 + float(i) * 88.0, 516, 84, 34)
		draw_rect(br, INK, false, 2.0)
		_txt_c(labels[i], br.get_center().x, br.get_center().y + 6.0, 16)


# RADIO --------------------------------------------------------------------------

func _draw_radio() -> void:
	var best := 0.0
	var near: Dictionary = STATIONS[0]
	for st in STATIONS:
		var q := clampf(1.0 - absf(_freq - float(st["f"])) / 0.9, 0.0, 1.0)
		if q > best:
			best = q
			near = st
	_txt_c("%.1f MHz" % _freq, 456.0, 170.0, 64)
	_txt("SIGNAL", Vector2(24, 214), 18)
	_bar(Rect2(110, 198, 300, 20), best)
	var sx := 40.0
	var sw := 832.0
	draw_line(Vector2(sx, 262), Vector2(sx + sw, 262), INK, 2.0)
	for i in range(0, 41):
		var tx := sx + sw * float(i) / 40.0
		draw_line(Vector2(tx, 262), Vector2(tx, 272 if i % 5 == 0 else 268), INK, 2.0 if i % 5 == 0 else 1.0)
	for i in range(0, 5):
		_txt_c("%d" % (88 + i * 5), sx + sw * float(i) / 4.0, 296.0, 15)
	var cx := sx + sw * (_freq - 88.0) / 20.0
	draw_line(Vector2(cx, 250), Vector2(cx, 276), INK, 4.0)
	var bars := 52
	for i in bars:
		var f := 88.0 + 20.0 * float(i) / float(bars - 1)
		var h := randf() * 10.0 + 4.0
		for st in STATIONS:
			h += exp(-pow((f - float(st["f"])) / 0.4, 2.0)) * 46.0
		var bx := sx + sw * float(i) / float(bars - 1)
		draw_rect(Rect2(bx - 4.0, 400.0 - h, 8.0, h), MID)
	var pts := PackedVector2Array()
	for i in range(0, 120):
		var px := sx + sw * float(i) / 119.0
		var amp := best * 22.0 * sin(float(i) * 0.5 + _clock * 12.0) + (1.0 - best) * (randf() - 0.5) * 36.0
		pts.append(Vector2(px, 450.0 + amp))
	draw_polyline(pts, INK, 2.0)
	draw_line(Vector2(sx, 490), Vector2(sx + sw, 490), MID, 1.0)
	if best > 0.6:
		_txt(String(near["name"]), Vector2(sx, 520), 22)
		draw_multiline_string(_font, Vector2(sx, 546), String(near["msg"]), HORIZONTAL_ALIGNMENT_LEFT, sw, 18, 1, INK)
	else:
		_txt("NO SIGNAL — шум эфира", Vector2(sx, 524), 22, MID)
