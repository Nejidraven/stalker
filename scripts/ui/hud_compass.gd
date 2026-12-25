extends Control
## Компас вверху экрана без подложки: тонкая линия, четыре стороны света и значки меток на ней.
## Метка типа «Цель» видна всегда, даже когда она за спиной.

const S := preload("res://scripts/ui/ui_style.gd")
const Icons := preload("res://scripts/ui/compass_icons.gd")
const MARK_ICONS: Array[String] = ["note", "stash", "danger", "goal"]   # по порядку MARK_KINDS в КПК
const W := 300.0
const H := 44.0
const LINE_Y := 21.0         # на этой высоте линия и значки
const SPAN := 150.0          # сколько градусов помещается в полосе
const LETTERS: Array[String] = ["С", "В", "Ю", "З"]
const RANGE := {"enemy": 20.0, "target": 20.0, "rad": 60.0, "mark": 100000.0}
## Что рисуется поверх чего
const ORDER := {"target": 0, "rad": 1, "mark": 2, "enemy": 3, "goal": 4}

var player: Node3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -W * 0.5
	offset_right = W * 0.5
	offset_top = 8.0
	offset_bottom = 8.0 + H


func _process(_delta: float) -> void:
	queue_redraw()


## Курс камеры в градусах: 0 = север (-Z), 90 = восток (+X)
func _heading() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var f := -cam.global_transform.basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


func _x_of(diff: float) -> float:
	return W * 0.5 + diff / SPAN * W


func _fade(x: float) -> float:
	return clampf((W * 0.5 - absf(x - W * 0.5)) / 60.0, 0.0, 1.0)


func _diff(bearing: float, heading: float) -> float:
	return fposmod(bearing - heading + 180.0, 360.0) - 180.0


func _draw() -> void:
	var heading := _heading()
	# линия, гаснущая к краям
	var xs: Array[float] = [0.0, 80.0, W - 80.0, W]
	var alpha: Array[float] = [0.0, 0.45, 0.45, 0.0]
	for i in 3:
		var points := PackedVector2Array([Vector2(xs[i], LINE_Y), Vector2(xs[i + 1], LINE_Y)])
		draw_polyline_colors(points, PackedColorArray([Color(0, 0, 0, alpha[i]), Color(0, 0, 0, alpha[i + 1])]), 3.0)
		draw_polyline_colors(points, PackedColorArray([Color(S.BONE, alpha[i]), Color(S.BONE, alpha[i + 1])]), 1.0)
	# стороны света над линией, между ними короткие засечки
	for k in 8:
		var d := _diff(float(k) * 45.0, heading)
		if absf(d) > SPAN * 0.5:
			continue
		var x := _x_of(d)
		var f := _fade(x)
		if k % 2 == 0:
			S.text(self, S.head(600), Vector2(x, 14.0), LETTERS[int(k / 2.0)], 12, Color(S.AMBER if k == 0 else S.BONE, f * 0.9), 1)
		else:
			draw_line(Vector2(x, LINE_Y - 4.0), Vector2(x, LINE_Y), Color(S.BONE, f * 0.5), 1.0)
	# курс
	draw_line(Vector2(W * 0.5, LINE_Y + 1.0), Vector2(W * 0.5, LINE_Y + 6.0), S.AMBER, 1.5)
	_draw_marks(heading)


func _marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pp := player.global_position
	for n in get_tree().get_nodes_in_group("target_dummy"):
		var nd := n as Node3D
		if nd == null or nd.get("_dead") == true:
			continue
		out.append({"pos": nd.global_position, "type": "enemy" if nd.is_in_group("enemy") else "target"})
	for n in get_tree().get_nodes_in_group("radiation_zone"):
		var nd := n as Node3D
		if nd != null:
			out.append({"pos": nd.global_position, "type": "rad"})
	var pda := player.get_node_or_null("Pda")
	if pda != null:
		for m: Dictionary in pda.get("marks"):
			out.append({"pos": Vector3(float(m["x"]), pp.y, float(m["z"])), "type": "goal" if int(m["kind"]) == 3 else "mark",
				"icon": MARK_ICONS[clampi(int(m["kind"]), 0, 3)]})
	return out


func _draw_marks(heading: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var pp := player.global_position
	var shown: Array[Dictionary] = []
	for m in _marks():
		var rel: Vector3 = m["pos"] - pp
		var dist := Vector2(rel.x, rel.z).length()
		var type: String = m["type"]
		if type != "goal" and dist > float(RANGE[type]):
			continue
		var d := _diff(rad_to_deg(atan2(rel.x, -rel.z)), heading)
		var edge := absf(d) > SPAN * 0.5 - 8.0
		if edge and type != "goal":
			continue
		d = clampf(d, -SPAN * 0.5 + 8.0, SPAN * 0.5 - 8.0)
		m["d"] = d
		m["dist"] = dist
		m["x"] = _x_of(d)
		shown.append(m)
	# важные и ближние рисуются последними
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa: int = ORDER[a["type"]]
		var ob: int = ORDER[b["type"]]
		return oa < ob if oa != ob else float(a["dist"]) > float(b["dist"]))
	var best: Dictionary = {}
	for m in shown:
		if absf(m["d"]) >= 7.0:
			continue
		if best.is_empty() or int(ORDER[m["type"]]) > int(ORDER[best["type"]]) or (m["type"] == best["type"] and absf(m["d"]) < absf(best["d"])):
			best = m
	for m in shown:
		var type: String = m["type"]
		var x: float = m["x"]
		var a := 1.0 if type == "goal" else clampf(_fade(x) * 1.4, 0.0, 1.0) * clampf(1.3 - float(m["dist"]) / float(RANGE[type]), 0.35, 1.0)
		_icon(Vector2(x, LINE_Y), m, a)
	# расстояние только у одной метки: что прямо по курсу, иначе у цели
	if best.is_empty():
		for m in shown:
			if m["type"] == "goal":
				best = m
	if not best.is_empty():
		S.text(self, S.body(), Vector2(float(best["x"]), LINE_Y + 19.0), "%d м" % roundi(best["dist"]), 11, Color(S.BONE, 0.85), 1)


func _icon(c: Vector2, m: Dictionary, a: float) -> void:
	var id := String(m.get("icon", m["type"]))
	var color: Color = {"enemy": S.BAD, "goal": S.AMBER, "target": S.BONE, "note": S.BONE,
		"stash": Color(0.86, 0.72, 0.47), "danger": Color(0.93, 0.52, 0.2), "rad": S.TOXIC}[id]
	var size := 17.0 if id == "goal" else 15.0
	draw_texture_rect(Icons.texture(id), Rect2(c - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(color, a))
