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
const MAP_RANGES: Array[float] = [40.0, 80.0, 160.0]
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
var _map_i: int = 1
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
	_flash = 0.16
	_beep("click")


## Вверх-вниз и колесо мыши: дальность, масштаб, выбор строки.
func nav(d: int) -> void:
	if boot_t < BOOT_TIME:
		return
	if tab == 1:
		_det_i = clampi(_det_i - d, 0, DET_RANGES.size() - 1)
	elif tab == 2:
		_map_i = clampi(_map_i - d, 0, MAP_RANGES.size() - 1)
	elif tab == 3:
		_page = posmod(_page + d, ENTRIES.size())
	else:
		return
	_beep("click")


## Влево-вправо: страница архива, частота радио.
func side(d: int) -> void:
	if tab == 3:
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
		2: hint = "UP/DOWN  ZOOM      Q/E  SECTION"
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

func _draw_map() -> void:
	var rect := Rect2(24, 98, 580, 456)
	var c := rect.get_center()
	var rng: float = MAP_RANGES[_map_i]
	var s := (rect.size.y * 0.5) / rng
	var pp := player.global_position
	draw_rect(rect, LIGHT)
	var step := 10.0 if rng <= 40.0 else (20.0 if rng <= 80.0 else 40.0)
	var half_x := rect.size.x * 0.5 / s
	var half_z := rect.size.y * 0.5 / s
	var gx := floorf((pp.x - half_x) / step) * step
	while gx < pp.x + half_x:
		var px := c.x + (gx - pp.x) * s
		if px >= rect.position.x and px <= rect.end.x:
			draw_line(Vector2(px, rect.position.y), Vector2(px, rect.end.y), MID, 1.0)
		gx += step
	var gz := floorf((pp.z - half_z) / step) * step
	while gz < pp.z + half_z:
		var py := c.y + (gz - pp.z) * s
		if py >= rect.position.y and py <= rect.end.y:
			draw_line(Vector2(rect.position.x, py), Vector2(rect.end.x, py), MID, 1.0)
		gz += step
	var objective := Vector3.ZERO
	var has_obj := false
	var best := 1.0e9
	for ct in _contacts():
		var wp: Vector3 = ct["pos"]
		var p := c + Vector2(wp.x - pp.x, wp.z - pp.z) * s
		var t: String = ct["type"]
		if t == "rad":
			var d := (wp - pp).length()
			if d < best:
				best = d
				objective = wp
				has_obj = true
			var rr := float(ct["r"]) * s
			draw_circle(p, rr, Color(INK, 0.10))
			draw_arc(p, rr, 0.0, TAU, 48, INK, 1.5)
			if rect.has_point(p):
				_txt("RAD", p + Vector2(6, -6), 15)
		elif rect.has_point(p):
			if t == "anom":
				var rr2 := float(ct["r"]) * s
				if rr2 > 4.0:
					draw_arc(p, rr2, 0.0, TAU, 32, MID, 1.5)
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -10), p + Vector2(9, 7), p + Vector2(-9, 7)]), INK)
				_txt(String(ct["label"]), p + Vector2(12, 5), 15)
			else:
				draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), INK)
				_txt("TGT", p + Vector2(10, 5), 15)
	for n in get_tree().get_nodes_in_group("interactable"):
		var nd := n as Node3D
		if nd == null:
			continue
		var ip := c + Vector2(nd.global_position.x - pp.x, nd.global_position.z - pp.z) * s
		if rect.has_point(ip):
			draw_rect(Rect2(ip - Vector2(4, 4), Vector2(8, 8)), INK, false, 2.0)
	if has_obj:
		var op := c + Vector2(objective.x - pp.x, objective.z - pp.z) * s
		var inside := rect.grow(-14.0).has_point(op)
		if not inside:
			var dir := (op - c).normalized()
			var m := rect.grow(-14.0)
			var tx := (m.size.x * 0.5) / maxf(absf(dir.x), 0.0001)
			var ty := (m.size.y * 0.5) / maxf(absf(dir.y), 0.0001)
			op = c + dir * minf(tx, ty)
		draw_colored_polygon(PackedVector2Array([op + Vector2(0, -10), op + Vector2(10, 0), op + Vector2(0, 10), op + Vector2(-10, 0)]), INK)
		draw_colored_polygon(PackedVector2Array([op + Vector2(0, -5), op + Vector2(5, 0), op + Vector2(0, 5), op + Vector2(-5, 0)]), PAPER)
		_txt("OBJ  %d m" % roundi(best), op + Vector2(14, 5), 15)
	var yaw := _yaw()
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var perp := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([c + fwd * 13.0, c - fwd * 9.0 + perp * 8.0, c - fwd * 9.0 - perp * 8.0]), INK)
	draw_rect(rect, INK, false, 3.0)
	_txt("N", Vector2(c.x - 6, rect.position.y + 22), 20)
	_txt_r("GRID %d m" % roundi(step), rect.end.x - 8.0, rect.end.y - 8.0, 15, INK)

	var rx := 624.0
	_txt("CONNECTION", Vector2(rx, 124), 22)
	draw_line(Vector2(rx, 134), Vector2(888, 134), INK, 2.0)
	var spawn: Vector3 = player.get("_spawn_point")
	var dist := Vector2(pp.x - spawn.x, pp.z - spawn.z).length()
	var bars := clampi(4 - int(dist / 120.0), 0, 4)
	_txt("SIGNAL", Vector2(rx, 166), 18)
	for i in 4:
		var h := 10.0 + float(i) * 7.0
		var br := Rect2(rx + 96.0 + float(i) * 18.0, 166.0 - h, 12, h)
		if i < bars:
			draw_rect(br, INK)
		else:
			draw_rect(br, INK, false, 1.5)
	_txt("NET", Vector2(rx, 200), 18)
	_txt_r("ZONE-RELAY 03" if bars > 0 else "NO LINK", 888.0, 200.0, 18)
	_txt("DRONE LINK", Vector2(rx, 230), 18)
	_txt_r("OFFLINE", 888.0, 230.0, 18)
	draw_line(Vector2(rx, 248), Vector2(888, 248), MID, 1.0)
	_txt("POSITION", Vector2(rx, 276), 18)
	_txt("X %+.0f   Z %+.0f" % [pp.x, pp.z], Vector2(rx, 302), 20)
	_txt("ALT %+.1f m" % pp.y, Vector2(rx, 328), 20)
	_txt("HDG %s" % String(pda.call("heading_text")), Vector2(rx, 354), 20)
	draw_line(Vector2(rx, 376), Vector2(888, 376), MID, 1.0)
	_txt("LEGEND", Vector2(rx, 402), 18)
	var ly := 428.0
	draw_colored_polygon(PackedVector2Array([Vector2(rx, ly - 8), Vector2(rx + 8, ly + 6), Vector2(rx - 8 + 0.0, ly + 6)]) , INK)
	_txt("ANOMALY", Vector2(rx + 24, ly + 5), 16)
	draw_rect(Rect2(rx - 6, ly + 20, 12, 12), INK)
	_txt("TARGET", Vector2(rx + 24, ly + 31), 16)
	draw_rect(Rect2(rx - 4, ly + 50, 8, 8), INK, false, 2.0)
	_txt("ITEM", Vector2(rx + 24, ly + 58), 16)
	draw_arc(Vector2(rx, ly + 80), 7.0, 0.0, TAU, 16, INK, 1.5)
	_txt("RADIATION ZONE", Vector2(rx + 24, ly + 85), 16)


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
