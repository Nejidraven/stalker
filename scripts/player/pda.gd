extends Node3D
## КПК «ФТУ Монолит». Носится на ремне справа в чехле. По кнопке T достаётся и поднимается к экрану
## (вид автоматически от первого лица, оружие убирается), снова T опускает на пояс.

enum State { BELT, RAISING, ACTIVE, LOWERING }

const MODEL_PATH := "res://assets/pda.glb"
const UI_SCRIPT := "res://scripts/ui/pda_ui.gd"
const RAISE_TIME := 0.6
const LOWER_TIME := 0.4
const ZOOM_FOV := 55.0
const HOLD_POS := Vector3(0.0, -0.005, -0.19)
const BELT_POS := Vector3(-0.255, 0.97, -0.02)
const BELT_SCALE := 0.62
## Поза сканера артефактов: КПК выдвинут вперёд и опущен, экран наклонён к глазам
const DET_OFFSET := Vector3(0.0, -0.02, -0.06)
const DET_TILT := -18.0
const DET_FOV := 66.0
## На вкладке карты взгляд чуть ближе к экрану, чтобы подписи читались
const MAP_FOV := 43.0
const MARKS_PATH := "user://pda_marks.json"
## Какую долю качания камеры гасим у КПК в руках (0 — как есть, 1 — КПК неподвижен в кадре)
const BOB_DAMP := 0.65

var state: State = State.BELT
var battery: float = 84.0
## Свои метки на карте: {"x", "z", "kind", "text"}; хранятся в MARKS_PATH
var marks: Array[Dictionary] = []
var marks_path: String = MARKS_PATH

var _t: float = 0.0
var _clock: float = 0.0
var _player: CharacterBody3D
var _weapons: Node
var _camera: Camera3D
var _belt_root: Node3D
var _last_rot := Vector2.ZERO
var _sway := Vector2.ZERO
var _det_k: float = 0.0
var _map_k: float = 0.0
var _hand_root: Node3D
var _led_mat: StandardMaterial3D
var _led_light: OmniLight3D
var _viewport: SubViewport
var _ui: Control
var _beeper: AudioStreamPlayer
var _tones: Dictionary = {}
var _prev_weapon: Variant = null
var _was_tp: bool = false
var _base_fov: float = 75.0
var _rad_smooth: float = 0.12
var _alert_cd: float = 0.0
var _hidden_hud: Array[Control] = []


func _ready() -> void:
	add_to_group("pda")
	_player = get_parent() as CharacterBody3D
	_weapons = _player.get_node_or_null("WeaponController")
	_camera = _player.get_node_or_null("SpringArm3D/Camera3D") as Camera3D
	if _player == null or _camera == null:
		set_process(false)
		set_process_input(false)
		return
	_setup_input()
	load_marks()
	_build_viewport()
	_build_belt()
	_build_hand()
	_build_audio()


func _setup_input() -> void:
	if InputMap.has_action("pda"):
		return
	InputMap.add_action("pda")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_T
	InputMap.action_add_event("pda", ev)


# --- метки ----------------------------------------------------------------------

func add_mark(pos: Vector2, kind: int, text: String) -> int:
	marks.append({"x": pos.x, "z": pos.y, "kind": kind, "text": text})
	_save_marks()
	return marks.size() - 1


func set_mark(index: int, kind: int, text: String) -> void:
	if index >= 0 and index < marks.size():
		marks[index]["kind"] = kind
		marks[index]["text"] = text
		_save_marks()


func remove_mark(index: int) -> void:
	if index >= 0 and index < marks.size():
		marks.remove_at(index)
		_save_marks()


func load_marks() -> void:
	marks.clear()
	if not FileAccess.file_exists(marks_path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(marks_path))
	if not data is Array:
		return
	for m: Variant in data:
		if m is Dictionary and m.has("x") and m.has("z"):
			marks.append({"x": float(m["x"]), "z": float(m["z"]), "kind": int(m.get("kind", 0)), "text": String(m.get("text", ""))})


func _save_marks() -> void:
	var f := FileAccess.open(marks_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(marks))


## Идёт набор текста метки: игрок в это время не должен двигаться
func is_typing() -> bool:
	return state == State.ACTIVE and _ui != null and bool(_ui.call("is_typing"))


# --- построение ---------------------------------------------------------------

func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(912, 670)
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_ui = Control.new()
	_ui.set_script(load(UI_SCRIPT))
	_ui.set("pda", self)
	_ui.set("player", _player)
	_viewport.add_child(_ui)


func _make_device() -> Node3D:
	var root := Node3D.new()
	var scene := load(MODEL_PATH) as PackedScene
	if scene != null:
		var model := scene.instantiate() as Node3D
		root.add_child(model)
		for n in model.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.13, 0.30, 0.04)
		box.mesh = bm
		root.add_child(box)
	return root


func _build_belt() -> void:
	var visual := _player.get_node_or_null("Mesh")
	if visual == null:
		return
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return
	var bi := sk.find_bone("Hips")
	if bi < 0:
		for i in sk.get_bone_count():
			var bn := sk.get_bone_name(i).to_lower()
			if bn.contains("hip") or bn.contains("pelvis"):
				bi = i
				break
	if bi < 0:
		return
	var attach := BoneAttachment3D.new()
	attach.name = "PdaBelt"
	sk.add_child(attach)
	attach.bone_name = sk.get_bone_name(bi)
	var rest := sk.get_bone_global_rest(bi)
	var bas := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
	var want := Transform3D(bas, BELT_POS)
	_belt_root = Node3D.new()
	_belt_root.transform = rest.affine_inverse() * want
	attach.add_child(_belt_root)
	var scaled := Node3D.new()
	scaled.scale = Vector3.ONE * BELT_SCALE
	_belt_root.add_child(scaled)
	scaled.add_child(_make_device())
	# Чехол: тёмный каркас вокруг нижней части корпуса и ремешок
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.09, 0.08, 0.07)
	leather.roughness = 0.9
	var pouch := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.146, 0.13, 0.062)
	pouch.mesh = pm
	pouch.material_override = leather
	pouch.position = Vector3(0.0, -0.058, -0.016)
	scaled.add_child(pouch)
	var strap := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.152, 0.02, 0.066)
	strap.mesh = sm
	strap.material_override = leather
	strap.position = Vector3(0.0, 0.016, -0.016)
	scaled.add_child(strap)
	# Светодиод на корпусе: мигает зелёным, при радиации янтарным или красным
	_led_mat = StandardMaterial3D.new()
	_led_mat.emission_enabled = true
	_led_mat.albedo_color = Color(0.05, 0.05, 0.05)
	var led := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.0065
	sphere.height = 0.013
	led.mesh = sphere
	led.material_override = _led_mat
	led.position = Vector3(-0.045, 0.128, 0.011)
	scaled.add_child(led)
	_led_light = OmniLight3D.new()
	_led_light.omni_range = 0.7
	_led_light.light_energy = 0.0
	_led_light.position = Vector3(-0.045, 0.128, 0.06)
	scaled.add_child(_led_light)


func _build_hand() -> void:
	_hand_root = Node3D.new()
	_hand_root.visible = false
	_camera.add_child(_hand_root)
	var dev := _make_device()
	_hand_root.add_child(dev)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.1245, 0.0915)
	quad.mesh = qm
	quad.rotation_degrees = Vector3(0, 0, -90)
	quad.position = Vector3(-0.0017, 0.0002, 0.0004)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _viewport.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	quad.material_override = mat
	dev.add_child(quad)


func _build_audio() -> void:
	_beeper = AudioStreamPlayer.new()
	_beeper.volume_db = -8.0
	add_child(_beeper)
	_tones["click"] = _make_tone([1500.0], 0.035, 0.30)
	_tones["raise"] = _make_tone([900.0, 1350.0], 0.14, 0.30)
	_tones["lower"] = _make_tone([1350.0, 900.0], 0.12, 0.30)
	_tones["done"] = _make_tone([1000.0, 1000.0, 1500.0], 0.26, 0.30)
	_tones["alert"] = _make_tone([1900.0, 1400.0, 1900.0, 1400.0], 0.36, 0.35)


func _make_tone(freqs: Array[float], dur: float, vol: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var f: float = freqs[mini(int(t / dur * float(freqs.size())), freqs.size() - 1)]
		var env := minf(1.0, minf(t * 120.0, (dur - t) * 60.0))
		var v := sin(TAU * f * t) * vol * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func beep(kind: String) -> void:
	if _beeper == null or not _tones.has(kind):
		return
	_beeper.stream = _tones[kind]
	_beeper.play()


# --- данные для экрана ------------------------------------------------------------

func get_yaw() -> float:
	var fwd := -_camera.global_transform.basis.z
	return atan2(-fwd.x, -fwd.z)


func heading_deg() -> float:
	return fposmod(rad_to_deg(-get_yaw()), 360.0)


func heading_text() -> String:
	var names: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return names[int(round(heading_deg() / 45.0)) % 8]


func clock_text() -> String:
	var m: int = int(22.0 * 60.0 + 41.0 + Time.get_ticks_msec() / 1000.0 * 0.5) % 1440
	return "%02d:%02d" % [int(m / 60.0), m % 60]


func rad_rate() -> float:
	return _rad_smooth


func temp_c() -> float:
	return 11.0 + 2.5 * sin(_clock * 0.02) + 0.3 * sin(_clock * 0.31)


func pressure() -> float:
	return 746.0 + 3.0 * sin(_clock * 0.013)


# --- управление --------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# пока набирается текст метки, клавиатура принадлежит КПК (в том числе T и Esc)
	if is_typing() and event is InputEventKey:
		if event.pressed:
			_ui.call("type_key", event)
		get_viewport().set_input_as_handled()
		return
	# на вкладке карты мышь водит курсор по экрану КПК, а не поворачивает камеру
	if state == State.ACTIVE and bool(_ui.call("map_open")):
		if event is InputEventMouseMotion:
			_ui.call("map_motion", (event as InputEventMouseMotion).screen_relative)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			var button := event as InputEventMouseButton
			_ui.call("map_button", button.button_index, button.pressed)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pda"):
		_toggle()
		get_viewport().set_input_as_handled()
		return
	if state != State.ACTIVE and state != State.RAISING:
		return
	if event is InputEventKey and event.pressed:
		var key := (event as InputEventKey).physical_keycode
		var is_arrow := key == KEY_UP or key == KEY_DOWN or key == KEY_LEFT or key == KEY_RIGHT
		if event.echo and not is_arrow:
			return
		if state == State.ACTIVE and bool(_ui.call("handle_key", key)):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and state == State.ACTIVE:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_ui.call("nav", -1)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_ui.call("nav", 1)
			get_viewport().set_input_as_handled()


func _can_raise() -> bool:
	if float(_player.get("health")) <= 0.0:
		return false
	return battery > 0.0 or true


func _toggle() -> void:
	if state == State.BELT:
		if _can_raise():
			_raise()
	elif state == State.ACTIVE or state == State.RAISING:
		_lower()


func _raise() -> void:
	_prev_weapon = null
	if _weapons != null:
		_prev_weapon = _weapons.get("current")
		if _prev_weapon != null:
			_weapons.call("holster")
		_base_fov = float(_weapons.get("_base_fov")) if _weapons.get("_base_fov") != null else _camera.fov
	else:
		_base_fov = _camera.fov
	_was_tp = not bool(_player.call("is_first_person"))
	_t = 0.0
	if _was_tp:
		_player.call("_set_view", true)
		_t = -0.25
	state = State.RAISING
	_hand_root.visible = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_ui.call("start_boot")
	_set_hud_hidden(true)
	beep("raise")


func _lower() -> void:
	state = State.LOWERING
	_ui.set("det_on", false)
	_ui.call("cancel_edit")
	_t = minf(_t, RAISE_TIME)
	beep("lower")


func _finish_lower() -> void:
	state = State.BELT
	_t = 0.0
	_det_k = 0.0
	_map_k = 0.0
	_ui.set("det_on", false)
	_hand_root.visible = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var arms := _player.get_node_or_null("FpArms")
	if arms != null:
		arms.call("pda_pose", -1.0, Transform3D.IDENTITY)
	_set_hud_hidden(false)
	if _was_tp:
		_player.call("_set_view", false)
		_was_tp = false
	if _prev_weapon != null and _weapons != null and float(_player.get("health")) > 0.0:
		_weapons.call("equip", _prev_weapon)
		# Оружие сразу ставим в позу «достают»: иначе один кадр оно рисуется на старом месте, а потом прыгает вниз
		var sarm := _player.get_node_or_null("SpringArm3D") as Node3D
		if sarm != null:
			_weapons.call("_update_weapon_motion", 0.0, sarm, bool(_player.call("is_fp_settled")))
	_prev_weapon = null


func _set_hud_hidden(hidden_on: bool) -> void:
	if hidden_on:
		_hidden_hud.clear()
		for n in get_tree().root.find_children("*", "Control", true, false):
			var sc: Script = n.get_script()
			if sc != null and sc.resource_path.ends_with("crosshair.gd") and (n as Control).visible:
				(n as Control).visible = false
				_hidden_hud.append(n as Control)
	else:
		for c in _hidden_hud:
			if is_instance_valid(c):
				c.visible = true
		_hidden_hud.clear()


# --- каждый кадр ---------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_alert_cd = maxf(_alert_cd - delta, 0.0)
	var exposure := float(_player.call("get_radiation_exposure"))
	_rad_smooth = lerpf(_rad_smooth, 0.12 + exposure * 25.0, minf(delta * 3.0, 1.0))
	var drain := 0.002
	if state != State.BELT:
		drain = 0.01
		if bool(_ui.get("scan_on")) and not bool(_ui.get("scan_frozen")):
			drain += 0.06
		if bool(_ui.get("det_on")):
			drain += 0.04
	battery = maxf(battery - drain * delta, 0.0)

	if state != State.BELT and float(_player.get("health")) <= 0.0:
		if state != State.LOWERING:
			_lower()

	# Игрок переключился на третье лицо (V): рук от третьего лица нет, КПК сразу уходит на пояс
	if state != State.BELT and not bool(_player.call("is_first_person")):
		_was_tp = false
		_t = 0.0
		beep("lower")
		_finish_lower()
		return

	if state == State.RAISING:
		_t += delta
		if _t >= RAISE_TIME:
			_t = RAISE_TIME
			state = State.ACTIVE
	elif state == State.LOWERING:
		_t -= delta * (RAISE_TIME / LOWER_TIME)
		if _t <= 0.0:
			_finish_lower()

	if state != State.BELT:
		var k := clampf(_t / RAISE_TIME, 0.0, 1.0)
		var e := smoothstep(0.0, 1.0, k)
		# Инерция при повороте камеры, как у оружия: КПК и руки чуть отстают от взгляда
		var sarm := _player.get_node_or_null("SpringArm3D") as Node3D
		if sarm != null:
			var rot := Vector2(sarm.rotation.x, sarm.rotation.y)
			var vel := Vector2(angle_difference(_last_rot.x, rot.x), angle_difference(_last_rot.y, rot.y)) / maxf(delta, 0.0001)
			_last_rot = rot
			var st := (-vel * 0.010).clamp(Vector2(-0.12, -0.12), Vector2(0.12, 0.12))
			_sway = _sway.lerp(st, minf(delta * 9.0, 1.0))
		var sw_rot := Basis.from_euler(Vector3(_sway.x, _sway.y, 0.0))
		var sw := Transform3D(Basis.IDENTITY, HOLD_POS) * Transform3D(sw_rot, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -HOLD_POS)
		# Режим сканера артефактов: плавно меняем хват, КПК и руки вместе
		var det_goal := 1.0 if (state == State.ACTIVE and bool(_ui.get("det_on"))) else 0.0
		_det_k = move_toward(_det_k, det_goal, delta / 0.45)
		var dk := smoothstep(0.0, 1.0, _det_k)
		var dr := Basis.from_euler(Vector3(deg_to_rad(DET_TILT) * dk, 0.0, 0.0))
		var det := Transform3D(Basis.IDENTITY, DET_OFFSET * dk) * Transform3D(Basis.IDENTITY, HOLD_POS) * Transform3D(dr, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -HOLD_POS)
		sw = det * sw
		# Покачивание камеры при ходьбе и беге передаётся КПК и рукам лишь частично
		sw = Transform3D(Basis.IDENTITY, Vector3(_camera.h_offset, _camera.v_offset, 0.0) * BOB_DAMP) * sw
		_hand_root.transform = sw * _pose(e)
		var map_goal := 1.0 if (state == State.ACTIVE and bool(_ui.call("map_open"))) else 0.0
		_map_k = move_toward(_map_k, map_goal, delta / 0.3)
		var view_fov := lerpf(lerpf(ZOOM_FOV, DET_FOV, dk), MAP_FOV, smoothstep(0.0, 1.0, _map_k))
		_camera.fov = lerpf(_base_fov, view_fov, e)
		var arms := _player.get_node_or_null("FpArms")
		if arms != null:
			arms.call("pda_pose", k, sw)

	_update_led(exposure)


func _pose(e: float) -> Transform3D:
	var p0 := Vector3(0.22, -0.46, -0.30)
	var pm := Vector3(0.10, -0.22, -0.30)
	var p1 := HOLD_POS
	var pos := p0.lerp(pm, e).lerp(pm.lerp(p1, e), e)
	var b0 := Basis(Vector3.BACK, deg_to_rad(-50.0)) * Basis(Vector3.RIGHT, deg_to_rad(-70.0))
	var b1 := Basis(Vector3.RIGHT, deg_to_rad(-20.0)) * Basis(Vector3.BACK, deg_to_rad(90.0))
	var q := Quaternion(b0).slerp(Quaternion(b1), e)
	return Transform3D(Basis(q), pos)


func _update_led(exposure: float) -> void:
	if _led_mat == null:
		return
	# на поясе индикатор не мигает
	_led_mat.emission_energy_multiplier = 0.0
	_led_light.light_energy = 0.0
	if state == State.BELT and _rad_smooth > 15.0 and _alert_cd <= 0.0 and exposure > 0.0:
		beep("alert")
		_alert_cd = 8.0






