extends CharacterBody3D
## Игрок: ходьба, бег, прыжок, камера на SpringArm3D (третье лицо, клавиша V переключает на первое).
## Этап 2.1: добавлены здоровье и выносливость (для HUD). Сетевой части нет, игра одиночная.

signal health_changed(current: float, maximum: float)
signal stamina_changed(current: float, maximum: float)
signal died
signal respawned
const RESPAWN_DELAY := 4.0
## exposure — суммарная скорость накопления радиации прямо сейчас (0, если игрок вне зон)
signal radiation_changed(current: float, maximum: float, exposure: float)

@export_group("Движение")
@export var walk_speed: float = 1.8
@export var run_speed: float = 3.8
@export var jump_velocity: float = 3.7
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
## Множители темпа новых Mixamo-анимаций (меньше — медленнее шаг при той же скорости движения)
const WALK_UNARMED_SLOW := 0.8
const RUN_ARMED_SLOW := 0.82
## Быстрее этой скорости вместо ходьбы включается бег
@export var anim_run_threshold: float = 2.2
## Время плавного перехода между анимациями, сек
@export var anim_blend: float = 0.35

@export_group("Здоровье и выносливость")
@export var max_health: float = 100.0
@export var max_stamina: float = 100.0
@export var sprint_drain: float = 6.0        # расход выносливости на бегу, ед/сек
@export var jump_cost: float = 6.0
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
var _sprint_lock: bool = false   # после ПКМ бег включается только новым нажатием шифта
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
var _reload_serial_prev: int = 0
var _sg_prev_active: bool = false
var _atk_serial_prev: int = 0
var _torso_aim: SkeletonModifier3D   # торс за камерой при стрельбе (третье лицо)
var _aim_stance: SkeletonModifier3D
var _body_stance: SkeletonModifier3D   # приседание и наклон (body_stance.gd)
# --- приседание (Ctrl) и наклон (Q/E) ---
const CROUCH_SPEED_MUL := 0.55
const CROUCH_HEIGHT := 1.38          # высота капсулы в приседе
const CROUCH_CAM := 0.3             # на сколько опускается камера
const LEAN_CAM_FP := 0.42            # смещение камеры при наклоне от первого лица
var _crouching: bool = false
var _crouch_blend: float = 0.0
var _lean: float = 0.0               # -1 влево .. 1 вправо
var _arm_inertia: SkeletonModifier3D   # сглаживает рывки рук на стыках слоя рук и основной анимации
var _hand_reach: SkeletonModifier3D   # TP: левая кисть к барабану при перезарядке дробовика
var _head_aim: SkeletonModifier3D
var _body_react: SkeletonModifier3D   # откидывание от урона и тряска от выстрелов (третье лицо)
var _aim_cam: float = 0.0
var _fp_arms: Node3D
var _pda: Node
var _suit_armor: Armor
## Действие надетой брони и артефактов (см. Inventory.get_modifiers)
var _mods := {"damage": 0.0, "radiation": 0.0, "health_regen": 0.0, "stamina_regen": 0.0, "radiation_heal": 0.0}
var _suit_state: Dictionary = {}

var _jump_played: bool = false
# Осмотр оружия от третьего лица: после долгого простоя играем inspect_<оружие>
var _tp_idle_t: float = 0.0
var _tp_insp_t: float = -1.0
var _tp_insp_next: float = 14.0
const TP_INSP_SPEED := 1.4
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
	_prefetch_suits()
	_setup_suit()
	if start_first_person:
		_set_view(true, true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and health > 0.0:
		var sens := mouse_sensitivity * look_scale
		spring_arm.rotation.y -= event.screen_relative.x * sens
		var pitch_min := fp_min_pitch_deg if _first_person else min_pitch_deg
		var pitch_max := fp_max_pitch_deg if _first_person else max_pitch_deg
		spring_arm.rotation.x = clampf(
			spring_arm.rotation.x - event.screen_relative.y * sens,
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

	var typing := _typing() or health <= 0.0
	var input_dir: Vector2 = Vector2.ZERO if typing else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Направление считается относительно поворота камеры по горизонтали
	var yaw_basis := Basis(Vector3.UP, spring_arm.rotation.y)
	var direction: Vector3 = yaw_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	var moving := direction.length() > 0.1

	# приседание: держать Ctrl; встаём, только если над головой есть место
	if typing:
		pass
	elif Input.is_action_pressed("crouch"):
		if is_on_floor():
			_crouching = true
	elif _crouching and _can_stand():
		_crouching = false
	var crouch_prev := _crouch_blend
	_crouch_blend = move_toward(_crouch_blend, 1.0 if _crouching else 0.0, delta * 5.0)
	if _crouch_blend != crouch_prev:
		_update_stance_collision()
	_update_lean(delta)

	if is_on_floor():
		# Вход в прицел сбрасывает бег: пока шифт не отпущен и нажат заново, бежать нельзя (залипший/зажатый бег)
		if InputMap.has_action("aim") and Input.is_action_just_pressed("aim") and (_sprinting or Input.is_action_pressed("sprint")):
			_sprint_lock = true
		if _sprint_lock and not Input.is_action_pressed("sprint"):
			_sprint_lock = false
		_sprinting = not typing and not _crouching and Input.is_action_pressed("sprint") and not _sprint_lock and moving and not _exhausted and stamina > 0.0
		if not typing and not _crouching and Input.is_action_just_pressed("jump") and stamina >= jump_cost:
			velocity.y = jump_velocity
			_spend_stamina(jump_cost)
	else:
		velocity += get_gravity() * delta

	var speed: float = (run_speed if _sprinting else walk_speed) * move_scale
	if _crouching:
		speed *= CROUCH_SPEED_MUL
	var accel: float = acceleration if is_on_floor() else acceleration * air_control

	velocity.x = move_toward(velocity.x, direction.x * speed, accel * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, accel * delta)

	# Модель плавно поворачивается в сторону движения
	var aiming_now: bool = _weapons != null and bool(_weapons.get("_aiming"))
	if aiming_now or absf(_lean) > 0.05:
		var aim_yaw_off := deg_to_rad(float(_torso_aim.get("yaw_deg"))) if (_torso_aim != null and aiming_now and not _first_person) else 0.0
		visual.rotation.y = lerp_angle(visual.rotation.y, spring_arm.rotation.y + aim_yaw_off, turn_speed * delta)
	elif moving:
		var target_yaw: float = atan2(-direction.x, -direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, turn_speed * delta)

	velocity += _shove
	move_and_slide()
	velocity -= _shove
	_shove = _shove.move_toward(Vector3.ZERO, delta * 16.0)
	_update_animation()
	_update_stamina(delta, moving)
	_update_radiation(delta)


# --- Здоровье ------------------------------------------------------------

var _shove := Vector3.ZERO


## Укус мутанта сбивает с места: короткий толчок поверх обычного движения.
func push(impulse: Vector3) -> void:
	_shove = impulse


func take_damage(amount: float, ignore_armor: bool = false) -> void:
	if health <= 0.0:
		return
	if not ignore_armor:
		amount *= 1.0 - float(_mods["damage"])
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if amount >= 1.0:
		add_trauma(clampf(amount / 20.0, 0.3, 1.0))   # удар: камеру трясёт, как при потере равновесия
		# Иногда удар откидывает корпус назад (виден от третьего лица)
		if _body_react != null and health > 0.0 and randf() < clampf(0.35 + amount / 40.0, 0.35, 0.9):
			_body_react.call("flinch", clampf(amount / 15.0, 0.5, 1.3))
	if health <= 0.0:
		died.emit()
		_on_death()


# --- Смерть и возрождение -----------------------------------------------

var _weapon_before_death: Weapon

func _on_death() -> void:
	_sprinting = false
	velocity = Vector3(0.0, velocity.y, 0.0)
	_weapon_before_death = null
	if _weapons != null:
		_weapon_before_death = _weapons.get("current")
		if _weapon_before_death != null:
			_weapons.call("holster")
	get_tree().create_timer(RESPAWN_DELAY, false).timeout.connect(respawn)


func respawn() -> void:
	if health > 0.0:
		return
	health = max_health
	stamina = max_stamina
	radiation = 0.0
	_exhausted = false
	_trauma = 0.0
	global_position = _spawn_point
	velocity = Vector3.ZERO
	health_changed.emit(health, max_health)
	stamina_changed.emit(stamina, max_stamina)
	radiation_changed.emit(radiation, max_radiation, get_radiation_exposure())
	get_tree().call_group("enemy", "reset_ai")
	if _weapon_before_death != null and _weapons != null:
		_weapons.call("equip", _weapon_before_death)
	respawned.emit()


## Выстрел: отдача передаётся в руки и корпус (тряска), от первого и третьего лица
func on_weapon_fired(strength: float) -> void:
	if _body_react != null:
		_body_react.call("shake", strength)
	var arms := get_node_or_null("FpArms")
	if arms != null and arms.has_method("shake"):
		arms.call("shake", strength)


func is_sprinting() -> bool:
	return _sprinting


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
	if _torso_aim != null:
		var tw := 0.0
		if aim_t > 0.0 or (not _first_person and _weapons != null and _weapons.get("current") != null):
			var cur_w = _weapons.get("current")
			if cur_w != null and not bool(cur_w.get("melee")) and _weapons.get("_tp_model") != null:
				_torso_aim.set("weapon_model", _weapons.get("_tp_model"))
				var shot_t := float(_weapons.get("_since_shot"))
				tw = 1.0 if (aim_t > 0.5 or shot_t < 0.7) else 0.0
		tw *= 0.0 if _first_person else 1.0
		_torso_aim.set("camera", camera)
		_torso_aim.set("yaw_on", not _first_person and _weapons != null and bool(_weapons.get("_aiming")))
		var pistol_aim := false
		if not _first_person and _weapons != null and _weapons.get("current") != null:
			pistol_aim = String(_weapons.get("current").get("fp_pose")) == "pistol"
		_torso_aim.set("arm_shift", 0.10)
		_torso_aim.set("arm_shift_w", aim_t if pistol_aim else 0.0)
		_torso_aim.set("target", tw)
		if _aim_stance != null:
			var long_gun: bool = _weapons != null and _weapons.get("current") != null \
				and String(_weapons.get("current").get("fp_pose")) in ["rifle", "machine_gun", "shotgun"]
			_aim_stance.set("w", aim_t if long_gun else 0.0)
	if _head_aim != null:
		_head_aim.set("roll_deg", 13.0 * aim_t)
		_head_aim.set("pitch_deg", clampf(-spring_arm.rotation.x, -0.6, 0.6) * 0.6 * aim_t * 57.2958)
	if not _first_person and (_view_tween == null or not _view_tween.is_running()):
		spring_arm.spring_length = _third_person_length * lerpf(1.0, 0.72, aim_t)
	var sh_target := 0.0 if _first_person else shoulder_offset * lerpf(1.0, 1.3, aim_t)
	_shoulder_cur = lerpf(_shoulder_cur, sh_target, minf(delta * 10.0, 1.0))
	var eye_y := _arm_base_y - 0.06 * _aim_cam
	eye_y -= CROUCH_CAM * _crouch_blend + 0.05 * absf(_lean)
	# наклон: камера уходит в сторону; от третьего лица влево — дальше, чтобы выглянуть из-за своей спины
	var lean_x := _lean * (LEAN_CAM_FP if _first_person else (0.9 if _lean < 0.0 else 0.4))
	var side_x := _shoulder_cur + lean_x
	if not _first_person and absf(side_x) > 0.01:
		# не даём точке крепления камеры уйти в стену
		var head := global_position + Vector3(0.0, eye_y, 0.0)
		var right := Basis(Vector3.UP, spring_arm.rotation.y) * Vector3.RIGHT
		var query := PhysicsRayQueryParameters3D.create(head, head + right * (side_x + signf(side_x) * 0.2), 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			side_x = signf(side_x) * maxf(head.distance_to(hit.position) - 0.2, 0.0)
	spring_arm.position = Vector3(0.0, eye_y, 0.0) + Basis(Vector3.UP, spring_arm.rotation.y) * Vector3(side_x, 0.0, 0.0)
	spring_arm.rotation.z = -deg_to_rad(8.0) * _lean
	if _body_stance != null:
		var sk_node := _body_stance.get_parent() as Node3D
		_body_stance.set("crouch", _crouch_blend)
		_body_stance.set("lean", _lean)
		_body_stance.set("forward", sk_node.global_transform.basis.orthonormalized().inverse() * (Basis(Vector3.UP, spring_arm.rotation.y) * Vector3.FORWARD))
		_body_stance.set("aim", float(_weapons.get("_tp_aim_blend")) if _weapons != null else 0.0)
		_body_stance.set("stagger", 1.0 - clampf(get_move_speed() / 0.5, 0.0, 1.0))
	var speed := get_move_speed() if is_on_floor() else 0.0
	var target_blend := clampf(speed / run_speed, 0.0, 1.0)
	_bob_blend = lerpf(_bob_blend, target_blend, minf(delta * 8.0, 1.0))
	_bob_time += delta * (6.0 + speed * 1.1)
	var strength := (1.6 if _sprinting else 1.0) * 0.55   # качание головы/камеры при ходьбе и беге уменьшено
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
	total *= 1.0 - float(_mods["radiation"])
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
	radiation = maxf(radiation - float(_mods["radiation_heal"]) * delta, 0.0)
	if float(_mods["health_regen"]) > 0.0 and health < max_health:
		heal(float(_mods["health_regen"]) * delta)

	# Лучевая болезнь: выше безопасного порога постепенно съедает здоровье
	var fraction := radiation / max_radiation
	if fraction > radiation_safe_fraction:
		var severity := (fraction - radiation_safe_fraction) / (1.0 - radiation_safe_fraction)
		take_damage(radiation_damage_rate * severity * delta, true)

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
		stamina = minf(stamina + (regen_rate + float(_mods["stamina_regen"])) * delta, max_stamina)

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
	AnimTweak.soften_walk(_anim)
	if _anim == null:
		push_warning("Player: у модели нет AnimationPlayer, анимации отключены")
		return
	_merge_extra_anims()
	_apply_ready_arms()
	for anim_name: StringName in _anim.get_animation_list():
		var anim := _anim.get_animation(anim_name)
		if anim != null:
			var s := String(anim_name)
			var one_shot := s.begins_with("jump") or s.begins_with("draw_") or s.contains("reload") or s.begins_with("attack_")
			anim.loop_mode = Animation.LOOP_NONE if one_shot else Animation.LOOP_LINEAR
	_setup_draw_layer()
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk != null:
		_arm_inertia = SkeletonModifier3D.new()
		_arm_inertia.set_script(load("res://scripts/player/arm_inertia.gd"))
		_arm_inertia.set("layer", _draw_anim)
		sk.add_child(_arm_inertia)
		_body_stance = SkeletonModifier3D.new()
		_body_stance.set_script(load("res://scripts/player/body_stance.gd"))
		sk.add_child(_body_stance)
		_torso_aim = SkeletonModifier3D.new()
		_torso_aim.set_script(load("res://scripts/player/torso_aim.gd"))
		sk.add_child(_torso_aim)
		_head_aim = SkeletonModifier3D.new()
		_head_aim.set_script(load("res://scripts/player/head_aim.gd"))
		sk.add_child(_head_aim)
		_body_react = SkeletonModifier3D.new()
		_body_react.set_script(load("res://scripts/player/body_react.gd"))
		sk.add_child(_body_react)
		_aim_stance = SkeletonModifier3D.new()
		_aim_stance.set_script(load("res://scripts/player/aim_stance.gd"))
		sk.add_child(_aim_stance)
		_hand_reach = SkeletonModifier3D.new()
		_hand_reach.set_script(load("res://scripts/player/hand_reach.gd"))
		sk.add_child(_hand_reach)
		sk.move_child(_aim_stance, _body_stance.get_index())   # разворот груди раньше наклонов, иначе они уводят корпус вбок
		var arm_clip := SkeletonModifier3D.new()
		arm_clip.set_script(load("res://scripts/player/arm_clip.gd"))
		sk.add_child(arm_clip)
		var follow := SkeletonModifier3D.new()   # последним: оружие по итоговой позе правой кисти
		follow.set_script(load("res://scripts/player/weapon_follow.gd"))
		sk.add_child(follow)
		_weapons.set("follow", follow)
		_bake_weapon_poses(sk)
	_play_anim("idle")


## Ожидание и ходьба с автоматом/пулемётом/дробовиком: руки берут хват двумя руками из позы прицеливания
## (левая на цевье); ствол опускает weapon_controller + low_ready.gd. Раньше левая рука висела пустой.
func _apply_ready_arms() -> void:
	for kind in ["rifle", "machine_gun", "shotgun"]:
		var src_name: String = "aim_idle_" + kind
		if not _anim.has_animation(src_name):
			continue
		var src: Animation = _anim.get_animation(src_name)
		for base in ["idle_", "walk_"]:
			var dn: String = base + kind
			if _anim.has_animation(dn):
				AnimTweak.copy_arm_pose(_anim.get_animation(dn), src)
		# бег: руки неподвижны относительно груди (своя средняя поза), чтобы оружие шло в точности вместе с ними
		var rn: String = "run_" + kind
		if _anim.has_animation(rn):
			AnimTweak.copy_arm_pose(_anim.get_animation(rn), _anim.get_animation(rn))


## Позы «наготове» и прицеливания (weapon_pose.gd) записываются прямо в руки idle_/walk_ и aim_*:
## так переходы между анимациями обходятся без промежуточных поз.
func _bake_weapon_poses(sk: Skeleton3D) -> void:
	var wp: GDScript = load("res://scripts/player/weapon_pose.gd")
	var c: Dictionary = (_weapons.get_script() as GDScript).get_script_constant_map()
	var old_aim: Dictionary = c["TP_AIM"]
	var aim_tfs := {}
	var ready_tfs := {}
	var grips := {}
	var turn := 0.0
	for kind: String in c["LOW_READY_KINDS"]:
		var idle_name: String = "idle_" + kind
		if not _anim.has_animation(idle_name):
			continue
		var idle: Animation = _anim.get_animation(idle_name)
		var tracks := _arm_tracks(idle, sk)
		sk.reset_bone_poses()
		for bone: int in tracks:
			sk.set_bone_pose_rotation(bone, idle.track_get_key_value(tracks[bone], 0))
		# хват: положение кистей относительно оружия в исходной позе прицеливания
		var ch := sk.get_bone_global_pose(sk.find_bone("Chest"))
		var w_old: Transform3D = old_aim[kind]
		var grip := {}
		for side: String in ["R", "L"]:
			var hand := sk.get_bone_global_pose(sk.find_bone("Hand." + side))
			grip[side] = w_old.affine_inverse() * (ch.affine_inverse() * hand)
		var dir := -w_old.basis.z
		turn = rad_to_deg(atan2(dir.x, dir.z)) - float(wp.AIM_BLADE)
		var base_pose := {}
		for bone: int in tracks:
			base_pose[bone] = sk.get_bone_pose_rotation(bone)
		# прицел: приклад в плече
		var g_aim := grip.duplicate()
		var gl: Transform3D = g_aim["L"]
		gl.origin.z += float(wp.SLIDE_AIM[kind])
		g_aim["L"] = gl
		var w_aim: Transform3D = wp.weapon_tf(wp.AIM_BLADE, wp.AIM_PITCH, wp.POCKET)
		wp.solve(sk, w_aim, g_aim)
		aim_tfs[kind] = w_aim
		for prefix: String in ["aim_idle_", "aim_walk_"]:
			if _anim.has_animation(prefix + kind):
				_write_arm_pose(_anim.get_animation(prefix + kind), sk)
		# ожидание и ходьба: руки и хват из Mixamo "Rifle Idle"
		var g := grip.duplicate()
		gl = g["L"]
		gl.origin.z += float(wp.SLIDE_READY[kind])
		g["L"] = gl
		grips[kind] = [g["R"], g["L"], g_aim["L"]]
		_set_arms(sk, base_pose)
		var mean := _hold_row(-1.0)
		var hf: Array = wp.hold_frame(sk, mean, g)
		ready_tfs[kind] = hf[0]
		wp.solve(sk, hf[0], g, hf[1], hf[2])
		if _anim.has_animation("walk_" + kind):
			_write_arm_pose(_anim.get_animation("walk_" + kind), sk)
		_bake_keys(idle, sk, base_pose, 0.1, func(t: float) -> Array:
			var row := _hold_row(t / idle.length)
			var f: Array = wp.hold_frame(sk, row, g)
			return [f[0], g, f[1], f[2]])
		# осмотр: оружие поворачивают обеими руками, кисти всё время на нём
		if _anim.has_animation("inspect_" + kind):
			var insp: Animation = _anim.get_animation("inspect_" + kind)
			_set_arms(sk, base_pose)
			var ready_w: Transform3D = hf[0]
			var left_side: Transform3D = wp.held_tf(58.0, 6.0, 55.0, Vector3(0.03, 0.02, 0.36), g)
			var right_side: Transform3D = wp.held_tf(48.0, 24.0, -45.0, Vector3(0.02, 0.0, 0.35), g)
			var path := [[0.0, ready_w], [0.04, ready_w], [0.18, left_side], [0.40, left_side], [0.54, right_side], [0.76, right_side], [0.91, ready_w], [1.0, ready_w]]
			_bake_keys(insp, sk, base_pose, 0.1, func(t: float) -> Array:
				var u := t / insp.length
				var w: Transform3D = ready_w
				for i in range(path.size() - 1):
					if u >= float(path[i][0]) and u <= float(path[i + 1][0]):
						var k := smoothstep(float(path[i][0]), float(path[i + 1][0]), u)
						w = (path[i][1] as Transform3D).interpolate_with(path[i + 1][1], k)
				return [w, g, hf[1], hf[2]])
	sk.reset_bone_poses()
	_weapons.set("aim_tfs", aim_tfs)
	_weapons.set("ready_tfs", ready_tfs)
	_weapons.set("grips", grips)
	_aim_stance.set("deg", turn)


## Кадр хвата: доля цикла 0..1, отрицательная — средний по всей анимации
func _hold_row(u: float) -> Array:
	var rows: Array = (load("res://scripts/player/hold_data.gd") as GDScript).get_script_constant_map()["FRAMES"]
	var out: Array = []
	if u < 0.0:
		for i in 5:
			var sum := Vector3.ZERO
			for r: Array in rows:
				sum += r[i]
			out.append(sum / float(rows.size()))
		return out
	var f := fposmod(u, 1.0) * float(rows.size())
	var i0 := int(f) % rows.size()
	var i1 := (i0 + 1) % rows.size()
	for i in 5:
		out.append((rows[i0][i] as Vector3).lerp(rows[i1][i], f - floorf(f)))
	return out


func _set_arms(sk: Skeleton3D, pose: Dictionary) -> void:
	for bone: int in pose:
		sk.set_bone_pose_rotation(bone, pose[bone])


## Все ключи рук анимации = текущая поза скелета
func _write_arm_pose(a: Animation, sk: Skeleton3D) -> void:
	var at := _arm_tracks(a, sk)
	for bone: int in at:
		var q := sk.get_bone_pose_rotation(bone)
		for i in a.track_get_key_count(at[bone]):
			a.track_set_key_value(at[bone], i, q)


## Ключи рук заново по всей длине анимации: pose_at(t) -> [оружие, хват, локоть П, локоть Л]
func _bake_keys(a: Animation, sk: Skeleton3D, base_pose: Dictionary, step: float, pose_at: Callable) -> void:
	var wp: GDScript = load("res://scripts/player/weapon_pose.gd")
	var at := _arm_tracks(a, sk)
	for bone: int in at:
		while a.track_get_key_count(at[bone]) > 0:
			a.track_remove_key(at[bone], 0)
	var n := int(ceilf(a.length / step))
	for k in n:
		var t := a.length * float(k) / float(n)
		_set_arms(sk, base_pose)
		var p: Array = pose_at.call(t)
		wp.solve(sk, p[0], p[1], p[2], p[3])
		for bone: int in at:
			a.rotation_track_insert_key(at[bone], t, sk.get_bone_pose_rotation(bone))


## Дорожки поворота костей рук: {номер кости: номер дорожки}
func _arm_tracks(a: Animation, sk: Skeleton3D) -> Dictionary:
	var out := {}
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D or a.track_get_key_count(t) == 0:
			continue
		var path := String(a.track_get_path(t))
		var bone_name := path.get_slice(":", 1) if ":" in path else ""
		for p: String in AnimTweak.POSE_ARM_BONES:
			if bone_name.begins_with(p):
				var bone := sk.find_bone(bone_name)
				if bone >= 0:
					out[bone] = t
				break
	return out


## Подмешивает анимации из assets/anims_mixamo.glb поверх базовых (хват оружия по Mixamo; оружие подогнано под них в weapon_controller.TP_AIM).
func _merge_extra_anims() -> void:
	for path: String in ["res://assets/anims_mixamo.glb", "res://assets/anims_mixamo_aim.glb", "res://assets/anims_mixamo_walk.glb"]:
		_merge_anims_from(path)


func _merge_anims_from(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var src: Node = (load(path) as PackedScene).instantiate()
	var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if sap != null:
		var lib := _anim.get_animation_library("")
		for n: StringName in sap.get_animation_list():
			if n == &"RESET" or String(n).begins_with("jump"):
				continue   # прыжок остаётся старым (из stalker_character.glb)
			var a := sap.get_animation(n).duplicate() as Animation
			a.set_meta("walk_softened", true)
			if String(n).contains("walk") or String(n).contains("run"):
				AnimTweak.dedupe_loop_keys(a)   # стык цикла без «задержки» позы (дёргание раз в шаг)
			if lib.has_animation(n):
				lib.remove_animation(n)
			lib.add_animation(n, a)
	src.free()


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


func _update_stance_collision() -> void:
	if _col_shape == null:
		return
	var cap := _col_shape.shape as CapsuleShape3D
	if cap != null:
		cap.height = lerpf(1.8, CROUCH_HEIGHT, _crouch_blend)
		_col_shape.position.y = cap.height * 0.5


func is_crouching() -> bool:
	return _crouching


func get_lean() -> float:
	return _lean


## Есть ли над головой место, чтобы встать в полный рост
func _can_stand() -> bool:
	var cap := _col_shape.shape as CapsuleShape3D if _col_shape != null else null
	if cap == null or cap.height >= 1.79:
		return true
	return not test_move(global_transform, Vector3.UP * (1.8 - cap.height))


## Наклон Q/E: выглядывание из-за угла. Не на бегу, не в КПК и не сквозь стену.
func _update_lean(delta: float) -> void:
	var want := 0.0
	var pda := get_node_or_null("Pda")
	if is_on_floor() and not _sprinting and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and (pda == null or int(pda.get("state")) == 0):
		want = Input.get_action_strength("lean_right") - Input.get_action_strength("lean_left")
	if want != 0.0:
		want *= _lean_room(signf(want))
	_lean = move_toward(_lean, want, delta * 4.5)


## 0..1 — сколько места сбоку (в долях от полного наклона)
func _lean_room(side: float) -> float:
	var from := global_position + Vector3(0.0, lerpf(1.55, 1.1, _crouch_blend), 0.0)
	var right := Basis(Vector3.UP, spring_arm.rotation.y) * Vector3.RIGHT
	var reach := LEAN_CAM_FP + 0.22
	var query := PhysicsRayQueryParameters3D.create(from, from + right * side * reach, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 1.0
	return clampf((from.distance_to(hit.position) - 0.22) / LEAN_CAM_FP, 0.0, 1.0)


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
		if armed:
			anim_scale *= RUN_ARMED_SLOW   # бег с оружием (Mixamo) шагает реже
	elif speed >= 0.3:
		gait = "walk"
		anim_scale = clampf(speed / anim_walk_speed, 0.3, 5.2)
		if not armed:
			anim_scale *= WALK_UNARMED_SLOW   # ходьба без оружия (Mixamo) медленнее
	var base := gait
	if aiming and gait != "run":
		base = "aim_" + gait
	# Осмотр оружия (третье лицо)
	var dt := get_process_delta_time()
	var tp_calm: bool = armed and not _first_person and gait == "idle" and not aiming \
		and not bool(_weapons.get("_reloading")) and float(_weapons.get("_draw_t")) >= 1.0 \
		and int(_weapons.get("_atk_step")) < 0
	if tp_calm:
		_tp_idle_t += dt
	else:
		_tp_idle_t = 0.0
		_tp_insp_t = -1.0
	if tp_calm and _tp_insp_t < 0.0 and _tp_idle_t >= _tp_insp_next and _anim.has_animation("inspect_" + kind):
		_tp_insp_t = 0.0
		_tp_idle_t = 0.0
		_tp_insp_next = randf_range(14.0, 24.0)
		_anim.play("inspect_" + kind, anim_blend)
		_anim.speed_scale = TP_INSP_SPEED
	if _tp_insp_t >= 0.0:
		_tp_insp_t += dt
		if _tp_insp_t * TP_INSP_SPEED >= _anim.get_animation("inspect_" + kind).length:
			_tp_insp_t = -1.0
		else:
			_anim.speed_scale = TP_INSP_SPEED
			if _fp_arms != null:
				_fp_arms.call("play", "fp_%s_idle" % weapon.get("fp_pose"), 1.0)
			return
	_play_anim(base + suffix, anim_scale)
	# Руки от первого лица: без оружия обычные анимации, с оружием позы fp_<оружие>_<шаг>
	if _fp_arms != null:
		var fp_name := gait
		if armed:
			fp_name = "fp_%s_%s" % [weapon.get("fp_pose"), gait]
		_fp_arms.call("play", fp_name, anim_scale)


## Броня: при смене предмета в слоте меняем тело (и руки от первого лица) на костюм.
func _setup_suit() -> void:
	var inv := get_node_or_null("Inventory") as Inventory
	if inv == null:
		return
	inv.equipment_changed.connect(_on_suit_equipment_changed)
	inv.equipment_changed.connect(func(_slot: StringName) -> void: _mods = inv.get_modifiers())
	_mods = inv.get_modifiers()
	_apply_suit(inv.get_equipped(Inventory.SLOT_ARMOR) as Armor)


func _on_suit_equipment_changed(slot_name: StringName) -> void:
	if slot_name != Inventory.SLOT_ARMOR:
		return
	var inv := get_node_or_null("Inventory") as Inventory
	_apply_suit(inv.get_equipped(Inventory.SLOT_ARMOR) as Armor)


## Фоновая загрузка моделей всех бронежилетов, чтобы надевание не подвисало
func _prefetch_suits() -> void:
	var dir := DirAccess.open("res://resources/items")
	if dir == null:
		return
	for f in dir.get_files():
		if not f.ends_with(".tres"):
			continue
		for line in FileAccess.get_file_as_string("res://resources/items/" + f).split("\n"):
			if line.begins_with("suit_model") or line.begins_with("arms_model"):
				SuitSkin.prefetch(line.get_slice("\"", 1))


func _apply_suit(armor: Armor) -> void:
	_suit_armor = armor
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	SuitSkin.apply(sk, armor.suit_model if armor != null else "", _suit_state)
	if _fp_arms != null:
		_fp_arms.call("set_suit", armor.arms_model if armor != null else "")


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
		"sprint": KEY_SHIFT,
		"interact": KEY_F,
		"crouch": KEY_CTRL,
		"lean_left": KEY_Q,
		"lean_right": KEY_E,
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
	_pda = pda


func _typing() -> bool:
	return _pda != null and bool(_pda.call("is_typing"))
