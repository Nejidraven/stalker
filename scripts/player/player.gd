extends CharacterBody3D
## Игрок: ходьба, бег, прыжок, камера на SpringArm3D (третье лицо, клавиша V переключает на первое).
## Этап 2.1: добавлены здоровье и выносливость (для HUD). Сетевой части нет, игра одиночная.

signal health_changed(current: float, maximum: float)
signal stamina_changed(current: float, maximum: float)
signal died
## exposure — суммарная скорость накопления радиации прямо сейчас (0, если игрок вне зон)
signal radiation_changed(current: float, maximum: float, exposure: float)

@export_group("Движение")
@export var walk_speed: float = 1.8
@export var run_speed: float = 3.8
@export var crawl_speed: float = 1.0
@export var prone_anim_speed: float = 1.35
@export var jump_velocity: float = 4.5
@export var acceleration: float = 14.0
@export var air_control: float = 0.4
@export var turn_speed: float = 10.0

@export_group("Камера")
@export var mouse_sensitivity: float = 0.003
@export var min_pitch_deg: float = -70.0
@export var max_pitch_deg: float = 30.0
## Старт в виде от первого лица (переключение клавишей V)
@export var start_first_person: bool = false
## Пределы наклона камеры в первом лице
@export var fp_min_pitch_deg: float = -85.0
@export var fp_max_pitch_deg: float = 85.0

@export_group("Анимация")
## Скорость (м/с), на которую рассчитаны анимации ходьбы и бега: по ней подбирается темп шагов
@export var anim_walk_speed: float = 0.7333
@export var anim_run_speed: float = 1.937
## Быстрее этой скорости вместо ходьбы включается бег
@export var anim_run_threshold: float = 2.2
## Время плавного перехода между анимациями, сек
@export var anim_blend: float = 0.35

@export_group("Здоровье и выносливость")
@export var max_health: float = 100.0
@export var max_stamina: float = 100.0
@export var sprint_drain: float = 18.0        # расход выносливости на бегу, ед/сек
@export var jump_cost: float = 8.0
@export var regen_rate: float = 12.0          # восстановление, ед/сек
@export var regen_delay: float = 0.8          # пауза перед восстановлением, сек
@export var exhausted_recover: float = 20.0   # после полного истощения бег доступен снова с этого значения

@export_group("Радиация")
@export var max_radiation: float = 100.0
## Урон здоровью в секунду при полной лучевой болезни
@export var radiation_damage_rate: float = 2.0
## Доля шкалы, до которой лучевая болезнь ещё не вредит здоровью
@export_range(0.0, 0.9) var radiation_safe_fraction: float = 0.1

var health: float
var stamina: float
var radiation: float = 0.0

var _exposures: Dictionary = {}   # id источника -> скорость накопления
var _last_exposure: float = 0.0
var _geiger: AudioStreamPlayer

var _sprinting: bool = false
var _exhausted: bool = false
var _regen_delay_left: float = 0.0
var _spawn_point: Vector3
var _first_person: bool = false
## Камера от третьего лица смещена вправо от головы, чтобы перекрестие было сбоку от модели
@export var shoulder_offset: float = 0.55
var _shoulder_cur: float = 0.0
var _arm_base_y: float = 1.6
var _third_person_length: float = 3.5
var _view_tween: Tween

## Множители от оружия: при прицеливании поворот мыши и ходьба медленнее
var look_scale: float = 1.0
var move_scale: float = 1.0

var _trauma: float = 0.0      # сила тряски камеры от попаданий, 0..1
var _bob_time: float = 0.0
var _bob_blend: float = 0.0

@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var visual: Node3D = $Mesh
@onready var _weapons: Node = get_node_or_null("WeaponController")
var _anim: AnimationPlayer
var _draw_anim: AnimationPlayer   # второй плеер: доставание двигает только руки, ноги идут как шли
var _draw_prev_t: float = 1.0
var _prone_wkey: String = ""
var _reload_serial_prev: int = 0
var _sg_prev_active: bool = false
var _atk_serial_prev: int = 0
var _head_aim: SkeletonModifier3D
var _aim_cam: float = 0.0
var _fp_arms: Node3D

enum Stance { STAND, PRONE_DOWN, PRONE, PRONE_UP }
var _stance: Stance = Stance.STAND
var _stance_t: float = 0.0
var _stance_dur: float = 0.65
var _prone_blend: float = 0.0
var _jump_played: bool = false
@onready var _col_shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("player")
	health = max_health
	stamina = max_stamina
	_spawn_point = global_position
	_setup_input_map()
	if _col_shape != null and _col_shape.shape != null:
		_col_shape.shape = _col_shape.shape.duplicate()
	# Камера не должна упираться в капсулу самого игрока
	spring_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_setup_geiger()
	_third_person_length = spring_arm.spring_length
	_arm_base_y = spring_arm.position.y
	_setup_animation()
	_setup_fp_arms()
	_setup_pda()
	if start_first_person:
		_set_view(true, true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := mouse_sensitivity * look_scale
		spring_arm.rotation.y -= event.relative.x * sens
		var pitch_min := lerpf(fp_min_pitch_deg if _first_person else min_pitch_deg, -45.0 if _first_person else -35.0, _prone_blend)
		var pitch_max := lerpf(fp_max_pitch_deg if _first_person else max_pitch_deg, 65.0 if _first_person else 30.0, _prone_blend)
		spring_arm.rotation.x = clampf(
			spring_arm.rotation.x - event.relative.y * sens,
			deg_to_rad(pitch_min),
			deg_to_rad(pitch_max)
		)
	elif event.is_action_pressed("toggle_view"):
		_set_view(not _first_person)
	elif event.is_action_pressed("ui_cancel"):
		# Esc: отпустить / снова захватить мышь
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		# ВРЕМЕННО, для проверки HUD: K = -10 здоровья, L = +10 здоровья
		if event.physical_keycode == KEY_K:
			take_damage(10.0)
		elif event.physical_keycode == KEY_L:
			heal(10.0)


func _physics_process(delta: float) -> void:
	# Защита от падения за край карты
	if global_position.y < -30.0:
		global_position = _spawn_point
		velocity = Vector3.ZERO

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Направление считается относительно поворота камеры по горизонтали
	var yaw_basis := Basis(Vector3.UP, spring_arm.rotation.y)
	var direction: Vector3 = yaw_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	var moving := direction.length() > 0.1

	if Input.is_action_just_pressed("prone") and is_on_floor():
		if _stance == Stance.STAND:
			_start_prone_transition(Stance.PRONE_DOWN)
		elif _stance == Stance.PRONE:
			_start_prone_transition(Stance.PRONE_UP)

	if _stance == Stance.PRONE_DOWN:
		_stance_t = minf(_stance_t + delta / maxf(_stance_dur, 0.1), 1.0)
		_prone_blend = _stance_t
		_update_stance_collision()
		if _stance_t >= 1.0:
			_stance = Stance.PRONE
			_prone_blend = 1.0
	elif _stance == Stance.PRONE_UP:
		_stance_t = minf(_stance_t + delta / maxf(_stance_dur, 0.1), 1.0)
		_prone_blend = 1.0 - _stance_t
		_update_stance_collision()
		if _stance_t >= 1.0:
			_stance = Stance.STAND
			_prone_blend = 0.0

	if is_on_floor():
		_sprinting = (_stance == Stance.STAND) and Input.is_action_pressed("sprint") and moving and not _exhausted and stamina > 0.0
		if _stance == Stance.STAND and Input.is_action_just_pressed("jump") and stamina >= jump_cost:
			velocity.y = jump_velocity
			_spend_stamina(jump_cost)
	else:
		velocity += get_gravity() * delta

	var speed: float = 0.0
	if _stance == Stance.STAND:
		speed = (run_speed if _sprinting else walk_speed) * move_scale
	elif _stance == Stance.PRONE:
		speed = crawl_speed * move_scale
	var accel: float = acceleration if is_on_floor() else acceleration * air_control

	velocity.x = move_toward(velocity.x, direction.x * speed, accel * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, accel * delta)

	# Модель плавно поворачивается в сторону движения
	var aiming_now: bool = _weapons != null and bool(_weapons.get("_aiming"))
	if not is_prone_transitioning():
		if aiming_now or (_first_person and _stance == Stance.PRONE):
			visual.rotation.y = lerp_angle(visual.rotation.y, spring_arm.rotation.y, turn_speed * delta)
		elif moving:
			var target_yaw: float = atan2(-direction.x, -direction.z)
			visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, turn_speed * lerpf(1.0, 0.55, _prone_blend) * delta)

	move_and_slide()
	_update_animation()
	_update_stamina(delta, moving)
	_update_radiation(delta)


# --- Здоровье ------------------------------------------------------------

func take_damage(amount: float) -> void:
	if health <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if amount >= 1.0:
		add_trauma(clampf(amount / 20.0, 0.3, 1.0))   # удар: камеру трясёт, как при потере равновесия
	if health <= 0.0:
		died.emit()  # обработка смерти появится на следующих этапах


func is_sprinting() -> bool:
	return _sprinting


func is_prone() -> bool:
	return _stance == Stance.PRONE


func is_prone_transitioning() -> bool:
	return _stance == Stance.PRONE_DOWN or _stance == Stance.PRONE_UP


func get_prone_blend() -> float:
	return _prone_blend

## Фаза цикла ползания 0..1 (-1, если сейчас не ползём) — для синхронного движения оружия
func get_crawl_phase() -> float:
	if _anim == null or not String(_anim.current_animation).begins_with("prone_crawl"):
		return -1.0
	var a := _anim.get_animation(_anim.current_animation)
	if a == null or a.length <= 0.0:
		return -1.0
	return fposmod(_anim.current_animation_position / a.length, 1.0)


## Скорость по земле, м/с (для разброса и покачивания оружия)
func get_move_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Тряска камеры (0..1): попадания, взрывы.
func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func get_trauma() -> float:
	return _trauma


## Покачивание камеры при шагах и тряска от попаданий. Оружие привязано к рычагу камеры,
## а не к самой камере, поэтому на экране оно качается относительно вида (как с нагрудной камеры).
func _process(delta: float) -> void:
	# Прицеливание от третьего лица: камера ближе и ещё чуть правее, голова склоняется к оружию
	var aim_t := 0.0
	if not _first_person and _weapons != null and _weapons.get("current") != null:
		aim_t = float(_weapons.get("_aim_blend"))
	_aim_cam = aim_t
	if _head_aim != null:
		_head_aim.set("roll_deg", 13.0 * aim_t * (1.0 - _prone_blend))
		_head_aim.set("pitch_deg", clampf(-spring_arm.rotation.x, -0.6, 0.6) * 0.6 * aim_t * 57.2958 * (1.0 - _prone_blend))
	if _prone_blend > 0.001:
		var p_min := lerpf(fp_min_pitch_deg if _first_person else min_pitch_deg, -45.0 if _first_person else -35.0, _prone_blend)
		var p_max := lerpf(fp_max_pitch_deg if _first_person else max_pitch_deg, 65.0 if _first_person else 30.0, _prone_blend)
		spring_arm.rotation.x = clampf(spring_arm.rotation.x, deg_to_rad(p_min), deg_to_rad(p_max))
	if not _first_person and (_view_tween == null or not _view_tween.is_running()):
		spring_arm.spring_length = _third_person_length * lerpf(1.0, 0.72, aim_t)
	var sh_target := 0.0 if _first_person else shoulder_offset * lerpf(1.0, 1.3, aim_t)
	_shoulder_cur = lerpf(_shoulder_cur, sh_target, minf(delta * 10.0, 1.0))
	var eye_y := lerpf(_arm_base_y, 0.38 if _first_person else 0.55, _prone_blend) - 0.06 * _aim_cam
	spring_arm.position = Vector3(0.0, eye_y, 0.0) + Basis(Vector3.UP, spring_arm.rotation.y) * Vector3(_shoulder_cur, 0.0, 0.0)
	var speed := get_move_speed() if is_on_floor() else 0.0
	var target_blend := clampf(speed / run_speed, 0.0, 1.0)
	_bob_blend = lerpf(_bob_blend, target_blend, minf(delta * 8.0, 1.0))
	_bob_time += delta * (6.0 + speed * 1.1)
	var strength := (1.6 if _sprinting else 1.0) * lerpf(1.0, 0.4, _prone_blend)
	if not _first_person:
		strength *= 0.25
	var bob := Vector3(
		cos(_bob_time * 0.5) * 0.018,
		(absf(sin(_bob_time * 0.5)) * 0.028 - 0.014 + sin(_bob_time) * 0.004) * (1.0 + 0.4 * (strength - 1.0)),
		0.0
	) * _bob_blend * strength
	# Дыхание на месте: медленное (около 15 вдохов в минуту), гаснет при движении
	var breath := sin(Time.get_ticks_msec() * 0.00165) * (1.0 - _bob_blend)
	bob.y += breath * 0.0022

	_trauma = maxf(_trauma - delta * 1.2, 0.0)
	var shake := pow(_trauma, 1.5)   # степень 1.5: слабые удары тоже заметны, сильные не безумны
	# Позицию камеры не трогаем: ею управляет SpringArm3D. Сдвигаем только кадр.
	camera.h_offset = bob.x + randf_range(-1.0, 1.0) * shake * 0.07
	camera.v_offset = bob.y + randf_range(-1.0, 1.0) * shake * 0.07
	camera.rotation = Vector3(
		randf_range(-1.0, 1.0) * shake * 0.14,
		randf_range(-1.0, 1.0) * shake * 0.11,
		randf_range(-1.0, 1.0) * shake * 0.2 + cos(_bob_time * 0.5) * 0.006 * _bob_blend * strength
	)
	camera.rotation.x += breath * 0.0012


func heal(amount: float) -> void:
	if health <= 0.0:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


# --- Радиация ------------------------------------------------------------

## Зона сообщает, с какой скоростью игрок сейчас получает дозу. rate <= 0 убирает источник.
func set_radiation_exposure(source_id: int, rate: float) -> void:
	if rate <= 0.0:
		_exposures.erase(source_id)
	else:
		_exposures[source_id] = rate


func get_radiation_exposure() -> float:
	var total := 0.0
	for rate: float in _exposures.values():
		total += rate
	return total


## Выводит часть накопленной дозы (антирад, водка).
func reduce_radiation(amount: float) -> void:
	radiation = maxf(radiation - amount, 0.0)
	radiation_changed.emit(radiation, max_radiation, get_radiation_exposure())


func _update_radiation(delta: float) -> void:
	var exposure := get_radiation_exposure()
	var previous := radiation
	if exposure > 0.0 and health > 0.0:
		radiation = minf(radiation + exposure * delta, max_radiation)

	# Лучевая болезнь: выше безопасного порога постепенно съедает здоровье
	var fraction := radiation / max_radiation
	if fraction > radiation_safe_fraction:
		var severity := (fraction - radiation_safe_fraction) / (1.0 - radiation_safe_fraction)
		take_damage(radiation_damage_rate * severity * delta)

	# Счётчик Гейгера: чем сильнее излучение, тем чаще щелчки
	if exposure > 0.0 and _geiger != null and _geiger.stream != null:
		if randf() < minf(exposure * 6.0, 30.0) * delta:
			_geiger.pitch_scale = randf_range(0.9, 1.15)
			_geiger.play()

	if not is_equal_approx(previous, radiation) or not is_equal_approx(_last_exposure, exposure):
		_last_exposure = exposure
		radiation_changed.emit(radiation, max_radiation, exposure)


func _setup_geiger() -> void:
	_geiger = AudioStreamPlayer.new()
	_geiger.volume_db = -18.0
	var path := "res://assets/audio/geiger_click.wav"
	if ResourceLoader.exists(path):
		_geiger.stream = load(path) as AudioStream
	add_child(_geiger)


# --- Выносливость --------------------------------------------------------

func _spend_stamina(amount: float) -> void:
	stamina = maxf(stamina - amount, 0.0)
	_regen_delay_left = regen_delay
	stamina_changed.emit(stamina, max_stamina)


func _update_stamina(delta: float, moving: bool) -> void:
	var previous := stamina
	if _sprinting and moving:
		stamina = maxf(stamina - sprint_drain * delta, 0.0)
		_regen_delay_left = regen_delay
		if stamina <= 0.0:
			_exhausted = true
			_sprinting = false
	elif _regen_delay_left > 0.0:
		_regen_delay_left -= delta
	else:
		stamina = minf(stamina + regen_rate * delta, max_stamina)

	if _exhausted and stamina >= exhausted_recover:
		_exhausted = false

	if not is_equal_approx(previous, stamina):
		stamina_changed.emit(stamina, max_stamina)


# --- Камера --------------------------------------------------------------

func is_first_person() -> bool:
	return _first_person


## Вид от первого лица полностью включён (модель уже скрыта): руки/оружие от первого лица показываем только тогда,
## чтобы при переключении не мелькала лишняя пара рук.
func is_fp_settled() -> bool:
	return _first_person and not visual.visible


## Отдача оружия: камера поднимается вверх и чуть уходит в сторону.
func add_recoil(pitch_deg: float, yaw_deg: float) -> void:
	var pitch_max := fp_max_pitch_deg if _first_person else max_pitch_deg
	spring_arm.rotation.x = minf(spring_arm.rotation.x + deg_to_rad(pitch_deg), deg_to_rad(pitch_max))
	spring_arm.rotation.y += deg_to_rad(yaw_deg)


## Переключает вид: от первого лица (камера у глаз, модель скрыта) или от третьего.
func _set_view(first_person: bool, instant: bool = false) -> void:
	_first_person = first_person
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()

	if not first_person:
		visual.visible = true   # модель видна сразу, пока камера отъезжает
		spring_arm.rotation.x = clampf(
			spring_arm.rotation.x, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg)
		)

	var target_length := 0.0 if first_person else _third_person_length
	if instant:
		spring_arm.spring_length = target_length
		visual.visible = not first_person
		return

	_view_tween = create_tween()
	_view_tween.tween_property(spring_arm, "spring_length", target_length, 0.2)
	if first_person:
		_view_tween.tween_callback(func() -> void: visual.visible = false)


# --- Анимация модели -----------------------------------------------------

func _setup_animation() -> void:
	_anim = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_warning("Player: у модели нет AnimationPlayer, анимации отключены")
		return
	for anim_name: StringName in _anim.get_animation_list():
		var anim := _anim.get_animation(anim_name)
		if anim != null:
			var s := String(anim_name)
			var one_shot := s.begins_with("jump") or s.begins_with("prone_down") or s.begins_with("prone_up") or s.begins_with("draw_") or s.contains("reload") or s.begins_with("attack_")
			anim.loop_mode = Animation.LOOP_NONE if one_shot else Animation.LOOP_LINEAR
	_setup_draw_layer()
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk != null:
		_head_aim = SkeletonModifier3D.new()
		_head_aim.set_script(load("res://scripts/player/head_aim.gd"))
		sk.add_child(_head_aim)
	_play_anim("idle")


## Доставание оружия: копии draw_* только с дорожками рук играются поверх основной анимации.
func _setup_draw_layer() -> void:
	var arm_bones := ["Shoulder", "UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Pinky"]
	var lib := AnimationLibrary.new()
	for kind in ["rifle", "machine_gun", "pistol", "shotgun"]:
		var rl_src := _anim_name("reload_" + kind)
		if rl_src == "":
			continue
		var rl := _anim.get_animation(rl_src).duplicate() as Animation
		rl.loop_mode = Animation.LOOP_NONE
		for i in range(rl.get_track_count() - 1, -1, -1):
			var rl_bone := String(rl.track_get_path(i).get_concatenated_subnames())
			var rl_keep := false
			for prefix: String in arm_bones:
				if rl_bone.begins_with(prefix):
					rl_keep = true
					break
			if not rl_keep:
				rl.remove_track(i)
		lib.add_animation("reload_" + kind, rl)
		if kind == "shotgun":
			lib.add_animation("reload_shotgun_end", rl.duplicate())
	for kind in ["rifle", "machine_gun", "pistol", "shotgun", "knife"]:
		var src_name := _anim_name("draw_" + kind)
		if src_name == "":
			continue
		var anim := _anim.get_animation(src_name).duplicate() as Animation
		anim.loop_mode = Animation.LOOP_NONE
		for i in range(anim.get_track_count() - 1, -1, -1):
			var bone := String(anim.track_get_path(i).get_concatenated_subnames())
			var keep := false
			for prefix: String in arm_bones:
				if bone.begins_with(prefix):
					keep = true
					break
			if not keep:
				anim.remove_track(i)
		lib.add_animation("draw_" + kind, anim)
	# Комбо ножом (слева, справа, укол): кроме рук работают позвоночник, грудь, шея и голова
	for atk_name: String in ["attack_knife_l", "attack_knife_r", "attack_knife"]:
		var atk_src := _anim_name(atk_name)
		if atk_src == "":
			continue
		var atk := _anim.get_animation(atk_src).duplicate() as Animation
		atk.loop_mode = Animation.LOOP_NONE
		var atk_bones := arm_bones + ["Spine", "Chest", "Neck", "Head"]
		for i in range(atk.get_track_count() - 1, -1, -1):
			var bone := String(atk.track_get_path(i).get_concatenated_subnames())
			var keep := false
			for prefix: String in atk_bones:
				if bone.begins_with(prefix):
					keep = true
					break
			if not keep:
				atk.remove_track(i)
		lib.add_animation(atk_name, atk)
	_draw_anim = AnimationPlayer.new()
	_draw_anim.name = "DrawLayer"
	_anim.get_parent().add_child(_draw_anim)
	_draw_anim.root_node = _anim.root_node
	_draw_anim.add_animation_library("", lib)


func _update_draw_layer() -> void:
	if _draw_anim == null or _weapons == null:
		return
	var weapon: Variant = _weapons.get("current")
	if weapon == null:
		_draw_prev_t = 1.0
		if _draw_anim.is_playing():
			_draw_anim.stop()
		return
	# Удар ножом: по счётчику ударов включаем нужную анимацию комбо поверх ходьбы
	var serial := int(_weapons.get("_atk_serial"))
	if serial != _atk_serial_prev:
		_atk_serial_prev = serial
		var step := clampi(int(_weapons.get("_atk_step")), 0, 2)
		var atk_anim: String = ["attack_knife_l", "attack_knife_r", "attack_knife"][step]
		if _draw_anim.has_animation(atk_anim):
			_draw_anim.play(atk_anim, 0.08)
			_draw_anim.speed_scale = _draw_anim.current_animation_length / maxf(float(_weapons.call("atk_duration", step)), 0.05)
	var rl_serial := int(_weapons.get("_reload_serial"))
	var reloading := bool(_weapons.get("_reloading"))
	var sg_active := bool(_weapons.get("_sg_active"))
	if sg_active:
		# дробовик: время анимации ведёт оружие (вход, потом цикл по патронам)
		if _draw_anim.has_animation("reload_shotgun"):
			if _draw_anim.current_animation != "reload_shotgun":
				_draw_anim.play("reload_shotgun", 0.0)
			_draw_anim.speed_scale = 0.0
			var sg_u := float(_weapons.call("sg_anim_u"))
			_draw_anim.seek(sg_u * _draw_anim.get_animation("reload_shotgun").length, true)
		if _fp_arms != null:
			_fp_arms.call("seek_reload", "shotgun", float(_weapons.call("sg_anim_u")))
	elif _sg_prev_active and _draw_anim.has_animation("reload_shotgun_end"):
		# конец зарядки: рука плавно возвращается на цевьё
		_draw_anim.play("reload_shotgun_end", 0.25)
		_draw_anim.seek(_draw_anim.get_animation("reload_shotgun_end").length * 0.85, false)
		_draw_anim.speed_scale = 1.0
	_sg_prev_active = sg_active
	if rl_serial != _reload_serial_prev and not sg_active and String(weapon.get("fp_pose")) != "shotgun":
		_reload_serial_prev = rl_serial
		var rl_name := "reload_" + String(weapon.get("fp_pose"))
		if reloading and _draw_anim.has_animation(rl_name):
			_draw_anim.play(rl_name, 0.12)
			_draw_anim.speed_scale = _draw_anim.current_animation_length / maxf(float(_weapons.get("_reload_total")), 0.1)
			if _fp_arms != null:
				_fp_arms.call("start_reload", String(weapon.get("fp_pose")), float(_weapons.get("_reload_total")))
	if not reloading and not sg_active:
		if _fp_arms != null:
			_fp_arms.call("end_reload")
		var rl_cur := String(_draw_anim.current_animation)
		if rl_cur.ends_with("_end"):
			if not _draw_anim.is_playing():
				_draw_anim.stop()
		elif _draw_anim.is_playing() and rl_cur.begins_with("reload_"):
			_draw_anim.stop()
	var t := float(_weapons.get("_draw_t"))
	if _stance != Stance.STAND:
		# лёжа руки плавно перетекают в позу с оружием через основную анимацию, без стоячего draw_*
		if _draw_anim.is_playing() and String(_draw_anim.current_animation).begins_with("draw_"):
			_draw_anim.stop()
		_draw_prev_t = t
		return
	var anim_name := "draw_" + String(weapon.get("fp_pose"))
	if t < 1.0 and (t < _draw_prev_t or not _draw_anim.is_playing()) and _draw_anim.has_animation(anim_name):
		if t < _draw_prev_t:   # только что достали (или сменили) оружие
			_draw_anim.play(anim_name)
			_draw_anim.speed_scale = _draw_anim.current_animation_length / maxf(float(_weapons.call("_draw_time")), 0.05)
	elif t >= 1.0 and _draw_anim.is_playing() and not String(_draw_anim.current_animation).begins_with("attack_knife") and not String(_draw_anim.current_animation).begins_with("reload_"):
		_draw_anim.stop()
	_draw_prev_t = t


## Godot при импорте может отрезать суффикс «_loop», поэтому ищем оба варианта имени.
func _anim_name(base: String) -> String:
	if _anim.has_animation(base):
		return base
	if _anim.has_animation(base + "_loop"):
		return base + "_loop"
	return ""


func _play_anim(base: String, speed: float = 1.0) -> void:
	var anim_name := _anim_name(base)
	if anim_name == "":
		return
	if _anim.current_animation != anim_name:
		# Переход ходьба <-> бег: сохраняем фазу шага, чтобы ноги не «перескакивали»
		var phase := -1.0
		var cur := String(_anim.current_animation)
		if _is_gait_anim(cur) and _is_gait_anim(anim_name):
			var cur_len := _anim.current_animation_length
			if cur_len > 0.0:
				phase = fposmod(_anim.current_animation_position / cur_len, 1.0)
		var blend := anim_blend
		if cur.begins_with("aim_") != anim_name.begins_with("aim_"):
			blend = 0.15   # вход/выход из прицела: руки идут вместе с оружием
		_anim.play(anim_name, blend)
		if phase >= 0.0:
			_anim.seek(phase * _anim.current_animation_length, false)
	_anim.speed_scale = speed


func _is_gait_anim(n: String) -> bool:
	return n.contains("walk") or n.contains("run")


func _armed_anim(prefix: String, armed: bool, kind: String) -> String:
	if armed:
		var n := _anim_name(prefix + "_" + kind)
		if n != "":
			return n
	return _anim_name(prefix)


func _start_prone_transition(next_stance: Stance) -> void:
	_stance = next_stance
	_stance_t = 0.0
	_sprinting = false
	_stance_dur = 0.65
	if _anim == null:
		return
	var weapon: Variant = _weapons.get("current") if _weapons != null else null
	var armed: bool = weapon != null
	var kind := String(weapon.get("fp_pose")) if armed else "rifle"
	var prefix := "prone_down" if next_stance == Stance.PRONE_DOWN else "prone_up"
	var an := _armed_anim(prefix, armed, kind)
	if an != "":
		var a := _anim.get_animation(an)
		if a != null and a.length > 0.05:
			_stance_dur = a.length / maxf(prone_anim_speed, 0.2)
		_anim.play(an, 0.12)
		_anim.speed_scale = prone_anim_speed


func _update_stance_collision() -> void:
	if _col_shape == null:
		return
	var cap := _col_shape.shape as CapsuleShape3D
	if cap != null:
		cap.radius = lerpf(0.35, 0.25, _prone_blend)
		cap.height = lerpf(1.8, 0.52, _prone_blend)
		_col_shape.position.y = cap.height * 0.5


## Выбор анимации по скорости: стоит / идёт / бежит; с оружием в руках берутся версии *_rifle.
func _update_animation() -> void:
	if _anim == null:
		return
	_update_draw_layer()
	var weapon: Variant = _weapons.get("current") if _weapons != null else null
	var armed: bool = weapon != null
	var kind := "rifle"
	if armed:
		kind = String(weapon.get("fp_pose"))
	var speed := get_move_speed()

	if _stance == Stance.PRONE_DOWN or _stance == Stance.PRONE_UP:
		var prefix := "prone_down" if _stance == Stance.PRONE_DOWN else "prone_up"
		var an := _armed_anim(prefix, armed, kind)
		if an != "" and _anim.current_animation != an:
			_anim.play(an, 0.08)
			var a := _anim.get_animation(an)
			if a != null:
				_anim.seek(_stance_t * a.length, false)
		_anim.speed_scale = prone_anim_speed
		if _fp_arms != null:
			var fp_n := "fp_%s_idle" % kind if armed else prefix
			_fp_arms.call("play", fp_n, prone_anim_speed if not armed else 1.0)
		return

	if _stance == Stance.PRONE:
		var crawling := speed >= 0.15
		var p_prefix := "prone_crawl" if crawling else "prone_idle"
		var p_speed := clampf(speed / maxf(crawl_speed, 0.1), 0.4, 2.0) if crawling else 1.0
		var an := _armed_anim(p_prefix, armed, kind)
		var wkey := kind if armed else ""
		var w_changed := wkey != _prone_wkey
		_prone_wkey = wkey
		if an != "":
			if _anim.current_animation != an:
				# при доставании/смене оружия лёжа — долгое плавное перетекание рук
				_anim.play(an, 0.55 if w_changed else 0.18)
			_anim.speed_scale = p_speed
		if _fp_arms != null:
			var fp_n := p_prefix
			var fp_s := p_speed
			if armed:
				fp_n = "fp_%s_%s" % [kind, "walk" if crawling else "idle"]
				fp_s = 0.7 if crawling else 1.0
			_fp_arms.call("play", fp_n, fp_s)
		return

	if not is_on_floor():
		if not _jump_played:
			_jump_played = true
			var j_anim := _armed_anim("jump", armed, kind)
			if j_anim != "":
				_anim.play(j_anim, 0.1)
				_anim.speed_scale = 1.0
		if _fp_arms != null:
			if not armed or (kind == "knife" and speed >= anim_run_threshold):
				_fp_arms.call("play", "jump", 1.0)
			else:
				_fp_arms.call("set_speed", 0.4)
		return
	_jump_played = false

	var suffix := "_" + kind if armed else ""
	var aiming: bool = armed and bool(_weapons.get("_aiming"))
	var gait := "idle"
	var anim_scale := 1.0
	if speed >= anim_run_threshold:
		gait = "run"
		anim_scale = clampf(speed / anim_run_speed, 0.7, 6.4)
	elif speed >= 0.3:
		gait = "walk"
		anim_scale = clampf(speed / anim_walk_speed, 0.3, 5.2)
	var base := gait
	if aiming and gait != "run":
		base = "aim_" + gait
	_play_anim(base + suffix, anim_scale)
	# Руки от первого лица: без оружия обычные анимации, с оружием позы fp_<оружие>_<шаг>
	if _fp_arms != null:
		var fp_name := gait
		if armed:
			fp_name = "fp_%s_%s" % [weapon.get("fp_pose"), gait]
		_fp_arms.call("play", fp_name, anim_scale)


## Руки от первого лица: отдельный узел с руками модели (см. fp_arms.gd).
func _setup_fp_arms() -> void:
	var arms := Node3D.new()
	arms.name = "FpArms"
	arms.set_script(load("res://scripts/player/fp_arms.gd"))
	add_child(arms)
	_fp_arms = arms


## Регистрирует действия управления, если их ещё нет в Input Map проекта.
## Позже их можно перенести в Project Settings -> Input Map.
func _setup_input_map() -> void:
	var bindings: Dictionary = {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"prone": KEY_Z,
		"sprint": KEY_SHIFT,
		"interact": KEY_E,
		"inventory": KEY_TAB,
		"toggle_view": KEY_V,
		"drop_item": KEY_G,
		"dev_console": KEY_QUOTELEFT,   # «ё» на русской раскладке (клавиша слева от 1)
	}
	for action: String in bindings:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key_event := InputEventKey.new()
		key_event.physical_keycode = bindings[action]
		InputMap.action_add_event(action, key_event)


func _setup_pda() -> void:
	var pda := Node3D.new()
	pda.name = "Pda"
	pda.set_script(load("res://scripts/player/pda.gd"))
	add_child(pda)
