extends Node3D
## Оружие игрока: выбор, прицеливание, одиночный и автоматический огонь, перезарядка.
## Стрельба мгновенная (луч от камеры), без сетевой части. Сам узел служит «рукой»:
## он поворачивается за камерой, а модель оружия висит на нём.
##
## Боёвка в духе Bodycam: оружие и руки физически связаны с телом, качаются при ходьбе и
## поворотах, бег портит точность и опускает ствол, прицеливание через мушку уменьшает
## разброс и отдачу, перезарядка в стрессе (мало здоровья, только что попали) медленнее.
##
## Управление: ЛКМ огонь, ПКМ прицелиться, R перезарядка, 1/2 выбор, B режим огня.

signal aim_changed(aiming: bool)
signal weapon_changed(weapon: Weapon)
signal ammo_changed(in_magazine: int, reserve: int, mode_text: String)
signal reload_started(duration: float)
signal hit_confirmed(killed: bool)
signal notice(text: String)

const HIT_SOUND := "res://assets/audio/bullet_hit.wav"
const CLICK_SOUND := "res://assets/audio/empty_click.wav"
const RELOAD_SOUND := "res://assets/audio/reload.wav"
const MAX_HOLES := 40
const ShotFx := preload("res://scripts/fx/shot_fx.gd")

## Положение оружия в руках у модели (третье лицо): относительно кости Chest.
## Рассчитано в Blender вместе с позами рук (низко / у плеча при прицеливании).
const TP_LOW := {
	"knife": Transform3D(Basis(Vector3(-0.99027, -0.00000, -0.13917), Vector3(0.05882, 0.90631, -0.41851), Vector3(0.12613, -0.42262, -0.89749)), Vector3(-0.20000, -0.12200, 0.32000)),
	"rifle": Transform3D(Basis(Vector3(-0.81915, 0.00000, 0.57358), Vector3(0.10944, 0.98163, 0.15630), Vector3(-0.56304, 0.19081, -0.80410)), Vector3(-0.02920, 0.02140, 0.37500)),
	"shotgun": Transform3D(Basis(Vector3(-0.81915, 0.00000, 0.57358), Vector3(0.10944, 0.98163, 0.15630), Vector3(-0.56304, 0.19081, -0.80410)), Vector3(-0.02920, 0.02140, 0.37500)),
	"machine_gun": Transform3D(Basis(Vector3(-0.81915, 0.00000, 0.57358), Vector3(0.10944, 0.98163, 0.15630), Vector3(-0.56304, 0.19081, -0.80410)), Vector3(-0.02920, 0.01580, 0.37130)),
	"pistol": Transform3D(Basis(Vector3(-1.00000, 0.00000, 0.00000), Vector3(0.00000, 0.97815, 0.20791), Vector3(0.00000, 0.20791, -0.97815)), Vector3(-0.06000, 0.15800, 0.40000)),
}
## Нож в руке (третье лицо): положение относительно кости Hand.R, измерено в игре по позе idle_knife
const TP_HAND := {
	"knife": Transform3D(Basis(Vector3(-0.99125, -0.02371, -0.12984), Vector3(0.03460, -0.99601, -0.08224), Vector3(-0.12736, -0.08601, 0.98812)), Vector3(0.01500, 0.00400, 0.01500)),
}
const TP_AIM := {
	"knife": Transform3D(Basis(Vector3(-0.99027, -0.00000, -0.13917), Vector3(0.05882, 0.90631, -0.41851), Vector3(0.12613, -0.42262, -0.89749)), Vector3(-0.20000, -0.12200, 0.32000)),
	"rifle": Transform3D(Basis(Vector3(-0.44289, -0.02410, 0.89640), Vector3(-0.17659, 0.98225, -0.06086), Vector3(-0.87902, -0.18519, -0.43942)), Vector3(0.13893, 0.29463, 0.34708)),
	"shotgun": Transform3D(Basis(Vector3(-0.50199, 0.18959, 0.84397), Vector3(-0.16210, 0.93760, -0.30721), Vector3(-0.84955, -0.29093, -0.44008)), Vector3(0.16250, 0.25675, 0.32203)),
	"machine_gun": Transform3D(Basis(Vector3(-0.45955, -0.00483, 0.88828), Vector3(-0.13260, 0.98900, -0.06324), Vector3(-0.87820, -0.14680, -0.45528)), Vector3(0.14762, 0.31292, 0.35660)),
	"pistol": Transform3D(Basis(Vector3(-0.98539, 0.00000, 0.17029), Vector3(0.00000, 1.00000, 0.00000), Vector3(-0.17029, 0.00000, -0.98539)), Vector3(-0.08149, 0.46500, 0.43927)),
}

## Прицельные приспособления в системе координат модели оружия (x вправо, y вверх, z назад):
## [целик, мушка]. Взято с моделей: по ним оружие в прицеливании ставится так, чтобы
## мушка была ровно в центре экрана, а пуля летела по линии «целик — мушка».
const SIGHTS := {
	"rifle": [Vector3(0.0, 0.0, 0.042), Vector3(0.0, 0.008, -0.393)],
	"machine_gun": [Vector3(-0.0186, 0.0310, 0.137), Vector3(-0.0186, 0.0203, -0.4138)],
	"shotgun": [Vector3(0.0, 0.076, 0.056), Vector3(0.0, 0.037, -0.384)],
	"pistol": [Vector3(0.0, 0.0, 0.013), Vector3(0.0, -0.003, -0.187)],
}


enum Mode { SINGLE, AUTO }

## Положение «руки» относительно камеры-рычага (SpringArm3D), а не мира: так оружие
## не смещается на экране при повороте камеры. x вправо, y вверх, z вперёд (минус).
@export var fp_offset: Vector3 = Vector3(0.12, -0.11, 0.0)
@export var tp_offset: Vector3 = Vector3(0.30, -0.35, 0.0)

var current: Weapon = null

var _player: CharacterBody3D
var _inventory: Inventory
var _mags: Dictionary = {}    # id оружия -> патронов в магазине
var _modes: Dictionary = {}   # id оружия -> Mode
var _cooldown: float = 0.0
var _reloading: bool = false
var _reload_left: float = 0.0
var _bloom: float = 0.0
var _kick: float = 0.0
var _flash_time: float = 0.0
var _empty_notice_cd: float = 0.0
var _holes: Array[Node3D] = []

var _model_holder: Node3D
var _tp_attach: BoneAttachment3D
var _tp_model: Node3D
var _muzzle: Node3D
var _flash_light: OmniLight3D
var _flash_quad: MeshInstance3D
var _flash_extra: Node3D
var _shot_player: AudioStreamPlayer3D
var _click_player: AudioStreamPlayer3D
var _reload_player: AudioStreamPlayer3D
var _scene_cache: Dictionary = {}
var _offset: Vector3 = Vector3(0.30, -0.35, 0.0)

var _camera: Camera3D
var _base_fov: float = 75.0
var _hands: Node3D
var _aiming: bool = false
var _aim_blend: float = 0.0
var _tp_aim_blend: float = 0.0   # быстрый вход в прицел для модели от третьего лица
## Комбо ножом: 1) режущий слева, 2) режущий справа, 3) колющий. Длительность хода, секунды
const ATK_DUR := [0.46, 0.46, 0.55]
## Доля хода, на которой удар наносит урон
const ATK_HIT := [0.52, 0.48, 0.46]
## Множитель урона: режущие слабее, колющий сильнее
const ATK_DMG := [0.8, 0.8, 1.5]
const ATK_CHAIN := 0.8      # после этой доли хода можно начинать следующий удар
const COMBO_WINDOW := 0.5   # сколько секунд после удара комбо ещё не сбрасывается
## Движение ножа от первого лица: [доля хода, x, y, z (сдвиг), наклон, поворот, крен (рад)]
## Нож стоит клинком вверх: «поворот» разворачивает лезвие (влево/вправо), «наклон» отгибает кисть
const ATK_FP := [
	[   # режущий слева: замах вправо, взмах поперёк тела, выход влево (от камеры не ближе исходного, иначе клинок мелькает перед глазами)
		[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.28, 0.20, 0.03, -0.02, -0.10, 0.20, -0.25],
		[0.52, -0.04, 0.0, -0.16, -0.05, 0.30, 0.15],
		[0.72, -0.22, -0.03, -0.10, 0.0, 0.40, 0.30],
		[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[   # режущий справа: замах влево, взмах обратно, выход вправо
		[0.0, -0.22, -0.03, -0.10, 0.0, 0.40, 0.30],
		[0.22, -0.24, 0.0, -0.04, -0.08, 0.35, 0.25],
		[0.48, 0.0, 0.0, -0.16, -0.05, -0.25, -0.15],
		[0.70, 0.22, -0.03, -0.10, 0.0, -0.35, -0.30],
		[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[   # колющий: кисть отгибается назад, потом наклоняется вперёд вместе с уколом
		[0.0, 0.22, -0.03, -0.10, 0.0, -0.35, -0.30],
		[0.28, 0.06, 0.04, -0.02, 0.12, 0.0, 0.0],
		[0.46, 0.05, -0.03, -0.30, -0.65, 0.0, 0.0],
		[0.64, 0.04, -0.02, -0.22, -0.45, 0.0, 0.0],
		[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
]
## От первого лица нож повёрнут вокруг хвата клинком вверх (градусы); руки запечены под этот же угол (gen_knife)
const KNIFE_FP_PITCH := 60.0
const KNIFE_FP_PIVOT := Vector3(0.0004, -0.0434, -0.0168)   # точка хвата в координатах модели ножа
var _atk_step: int = -1      # какой удар сейчас идёт (-1 — никакой)
var _atk_p: float = 1.0      # ход удара 0..1
var _atk_serial: int = 0     # растёт с каждым ударом: по нему модель от третьего лица включает анимацию
var _atk_hit_done: bool = true
var _atk_buffer: float = 0.0 # нажатие, сделанное чуть раньше, чем можно бить
var _combo_next: int = 0
var _combo_left: float = 0.0
var _atk_pos: Vector3 = Vector3.ZERO
var _atk_rot: Vector3 = Vector3.ZERO
var _draw_t: float = 1.0   # 0 — оружие только достают, 1 — готово
# Наклон/поворот ствола в расслабленной позе (градусы): дуло вниз, у автомата ещё и влево
## Пистолет на бегу: опущен и уведён вправо (позиция в координатах груди, наклон, поворот в градусах)
const TP_RUN := {"pistol": [Vector3(-0.20, -0.142, 0.22), 40.0, -25.0]}
## Бег с длинным оружием (Mixamo Rifle Run): положение модели относительно кости Chest
const TP_RUN_TF := {
	"rifle": Transform3D(Basis(Vector3(0.01861, 0.42060, 0.90706), Vector3(0.05947, 0.90514, -0.42093), Vector3(-0.99806, 0.06177, -0.00817)), Vector3(0.08212, 0.20503, 0.33752)),
	"machine_gun": Transform3D(Basis(Vector3(0.00550, 0.44880, 0.89362), Vector3(0.09793, 0.88909, -0.44713), Vector3(-0.99518, 0.08997, -0.03906)), Vector3(0.09831, 0.21972, 0.33386)),
	"shotgun": Transform3D(Basis(Vector3(-0.00378, 0.58671, 0.80979), Vector3(-0.04673, 0.80881, -0.58621), Vector3(-0.99890, -0.04006, 0.02436)), Vector3(0.08224, 0.15778, 0.32722)),
}
var _tp_run_blend: float = 0.0
## «Оружие наготове» (ожидание и ходьба без прицела): поза прицеливания, повёрнутая вниз вокруг линии плеч
const LOW_READY_KINDS := ["rifle", "machine_gun", "shotgun"]
var aim_tfs: Dictionary = {}     # положения оружия в прицеле и «наготове» (считает player.gd)
var ready_tfs: Dictionary = {}
var grips: Dictionary = {}       # кисти относительно оружия: [правая, левая наготове, левая в прицеле]
var follow: SkeletonModifier3D   # weapon_follow.gd
var _follow_w: float = 0.0
var _lr_w: float = 0.0   # 0..1 — включён ли режим «наготове» (выключается при перезарядке, доставании, беге, осмотре...)
const TP_LOW_PITCH := {"rifle": 11.0, "machine_gun": 11.0, "shotgun": 11.0, "pistol": 12.0, "knife": -25.0}
const TP_LOW_YAW := {"rifle": 35.0, "machine_gun": 35.0, "shotgun": 35.0, "pistol": 0.0, "knife": -8.0}
const DRAW_TIME := {"rifle": 0.38, "machine_gun": 0.48, "shotgun": 0.4, "pistol": 0.3, "knife": 0.3}
# Путь оружия при доставании (координаты рига: x вбок, y вперёд-минус, z вверх; как в Blender-тексте gen_tp):
# пистолет — из кармана, автомат — из-за спины. [старт, середина дуги, начальный наклон ствола в градусах]
const DRAW_PATH := {
	"pistol": [Vector3(-0.24, -0.02, 0.88), Vector3(-0.17, -0.24, 1.06), 85.0],
	"knife": [Vector3(-0.26, -0.02, 0.92), Vector3(-0.24, -0.22, 1.04), 70.0],
	"rifle": [Vector3(-0.22, 0.16, 1.55), Vector3(-0.30, -0.10, 1.45), -80.0],
	"machine_gun": [Vector3(-0.24, 0.18, 1.55), Vector3(-0.32, -0.10, 1.45), -80.0],
	"shotgun": [Vector3(-0.22, 0.16, 1.55), Vector3(-0.30, -0.10, 1.45), -80.0],
}
# Доп. наклон ствола вверх при прицеливании (рад), пули при этом всё равно летят в центр
const ADS_EXTRA_TILT := {"rifle": 0.06, "machine_gun": 0.065, "shotgun": 0.06}
var _sprint_blend: float = 0.0
# Осмотр оружия: если долго стоять без дела, оружие неспешно поворачивается перед глазами (только от первого лица)
const INSPECT_DUR := [5.5, 4.5]   # длительность осмотров (сек): «со стороны» и «проверка затвора/магазина»
var _idle_t: float = 0.0
var _next_insp: float = 14.0
var _insp_p: float = -1.0
var _insp_kind: int = 0
var _insp_k: float = 0.0
var _insp_pos := Vector3.ZERO
var _insp_rot := Vector3.ZERO
# Осмотр от третьего лица: оружие висит на кости Chest, поэтому повторяем движение кисти Hand.R относительно груди
var _sway: Vector2 = Vector2.ZERO
var _last_rot: Vector2 = Vector2.ZERO
var _bob_t: float = 0.0
var _kick_rot: float = 0.0
var _recoil_accum: float = 0.0   # сколько градусов камера ушла вверх от стрельбы (часть вернётся)
var _since_shot: float = 10.0
var _reload_total: float = 1.0
var _reload_serial: int = 0      # растёт с каждой перезарядкой: по нему игрок включает анимацию рук
var _rl_stage: int = 0           # 0 — магазин в оружии, 1 — старый в руке, 2 — выброшен, 3 — новый в руке, 4 — вставлен
var _fp_model: Node3D
var _fp_mag: Node3D
var _tp_mag: Node3D
var _tp_hand_l: BoneAttachment3D
var _falling_mags: Array = []
const RL_GRAB := 0.14
const RL_DROP := 0.46
const RL_NEW := 0.60
const RL_SEAT := 0.90


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	_inventory = _player.get_node_or_null("Inventory") as Inventory
	if _inventory != null:
		_inventory.changed.connect(_on_inventory_changed)
		_inventory.equipment_changed.connect(_on_equipment_changed)
	_camera = _player.get_node("SpringArm3D/Camera3D") as Camera3D
	_base_fov = _camera.fov
	_build_nodes()
	_setup_input_map()
	_preload_weapon_assets()


## Тяжёлые модели и текстуры оружия грузим в фоне при старте: иначе первое взятие ножа или дробовика
## в слот читает их с диска прямо в кадре и игра замирает на секунду.
func _preload_weapon_assets() -> void:
	var dir := DirAccess.open("res://resources/items")
	if dir == null:
		return
	var paths: Array[String] = ["res://assets/shotgun_shell.glb"]
	for f in dir.get_files():
		var fn := f.trim_suffix(".remap")
		if not fn.ends_with(".tres"):
			continue
		var res := load("res://resources/items/" + fn)
		if res == null or res.get("model_path") == null:
			continue
		var mp := String(res.get("model_path"))
		if mp == "":
			continue
		paths.append(mp)
		paths.append(mp.replace(".glb", "_mag.glb"))
		paths.append(mp.replace(".glb", "_orm.png"))
		paths.append(String(res.get("hands_path")))
	for pth in paths:
		if pth != "" and ResourceLoader.exists(pth):
			ResourceLoader.load_threaded_request(pth)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or float(_player.get("health")) <= 0.0:
		return
	if event.is_action_pressed("weapon_1"):
		_select_slot(1)
	elif event.is_action_pressed("weapon_2"):
		_select_slot(2)
	elif event.is_action_pressed("weapon_3"):
		_select_slot(3)
	elif event.is_action_pressed("reload"):
		_start_reload()
	elif event.is_action_pressed("fire_mode"):
		_toggle_mode()


var dbg_force_aim := false  # только для отладочных скриптов (принудительное прицеливание)


## Рука «приклеена» к камере: повторяет её поворот вокруг рычага, поэтому на экране
## оружие стоит на месте. При смене вида смещение плавно меняется.
func _process(delta: float) -> void:
	var arm := _player.get_node("SpringArm3D") as Node3D
	var first_person: bool = _player.call("is_fp_settled")
	var armed := current != null
	var sprinting: bool = _player.call("is_sprinting")

	# Прицеливание (ПКМ): не во время бега и перезарядки
	var want_aim := armed and not (armed and current.melee) and not _reloading and not sprinting and _player.is_on_floor() \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (Input.is_action_pressed("aim") or dbg_force_aim)
	if want_aim != _aiming:
		_aiming = want_aim
		aim_changed.emit(_aiming)
	_aim_blend = move_toward(_aim_blend, 1.0 if _aiming else 0.0, delta * 8.0)
	_tp_aim_blend = move_toward(_tp_aim_blend, 1.0 if _aiming else 0.0, delta * 7.0)
	var run_gait: bool = float(_player.call("get_move_speed")) >= float(_player.get("anim_run_threshold"))
	# при перезарядке оружие встаёт в обычную позу груди (под неё записана анимация рук), иначе руки уходят от ствола
	var run_pose := run_gait and not _aiming and not _reloading
	_tp_run_blend = move_toward(_tp_run_blend, 1.0 if run_pose else 0.0, delta * (9.0 if _reloading else 5.0))
	_sprint_blend = move_toward(_sprint_blend, 1.0 if (armed and sprinting) else 0.0, delta * 6.0)
	_sg_reach_update(delta)
	var lr_kind := String(current.fp_pose) if armed else ""
	var lr_ok: bool = armed and LOW_READY_KINDS.has(lr_kind) and not current.melee and not _reloading and _draw_t >= 1.0 and _atk_step < 0 \
		and _player.is_on_floor() and (_aiming or not run_gait) and not sprinting \
		and float(_player.get("_tp_insp_t")) < 0.0
	_lr_w = move_toward(_lr_w, 1.0 if lr_ok else 0.0, delta * 7.0)

	# При прицеливании поворот мыши и шаг медленнее, обзор уже
	_player.set("look_scale", lerpf(1.0, 0.55, _aim_blend))
	_player.set("move_scale", lerpf(1.0, 0.65, _aim_blend))
	var ads_fov := current.ads_fov if armed else _base_fov
	_camera.fov = lerpf(_base_fov, ads_fov, _aim_blend)

	# Положение руки относительно камеры. От первого лица при прицеливании оружие
	# встаёт так, чтобы мушка оказалась на линии взгляда.
	_offset = _offset.lerp(fp_offset if first_person else tp_offset, minf(delta * 12.0, 1.0))
	var offset := _offset
	if armed and first_person:
		offset = _offset.lerp(_sight_ads_offset(), _aim_blend)
	transform = arm.transform * Transform3D(Basis.IDENTITY, offset)

	_update_weapon_motion(delta, arm, first_person)
	_update_tp_weapon(first_person)

	if _flash_time > 0.0:
		_flash_time -= delta
		if _flash_time <= 0.0:
			_flash_light.visible = false
			_flash_quad.visible = false
			_flash_extra.visible = false
	_bloom = move_toward(_bloom, 0.0, delta * 3.0)
	_empty_notice_cd = maxf(_empty_notice_cd - delta, 0.0)


## Живое оружие: инерция при повороте камеры, покачивание при ходьбе, дыхание,
## опущенный ствол на бегу, подъём ствола от отдачи, движение рук при перезарядке.
func _update_weapon_motion(delta: float, arm: Node3D, first_person: bool) -> void:
	# Инерция: оружие чуть отстаёт от поворота камеры
	var rot := Vector2(arm.rotation.x, arm.rotation.y)
	var velocity := Vector2(
		angle_difference(_last_rot.x, rot.x), angle_difference(_last_rot.y, rot.y)
	) / maxf(delta, 0.0001)
	_last_rot = rot
	var sway_target := (-velocity * 0.010).clamp(Vector2(-0.12, -0.12), Vector2(0.12, 0.12))
	_sway = _sway.lerp(sway_target, minf(delta * 9.0, 1.0))

	if current == null:
		return
	_draw_t = move_toward(_draw_t, 1.0, delta / _draw_time())
	var draw_k := 1.0 - smoothstep(0.0, 1.0, _draw_t)

	# Покачивание при ходьбе и дыхание слабеют при прицеливании
	var speed: float = _player.call("get_move_speed")
	var grounded: bool = _player.is_on_floor()
	var move_k := clampf(speed / 7.5, 0.0, 1.0) if grounded else 0.0
	_bob_t += delta * (5.0 + speed * 1.3)
	var calm := 1.0 - 0.8 * _aim_blend
	var bob := Vector3(cos(_bob_t) * 0.008, -absf(sin(_bob_t)) * 0.010, 0.0) * move_k * calm
	bob.y += sin(Time.get_ticks_msec() * 0.0013) * 0.0015 * calm
	# Бег: руки с оружием заметно покачиваются в такт шагам
	var run_sway_pos := Vector3(sin(_bob_t * 0.5) * 0.02, -absf(sin(_bob_t * 0.5)) * 0.022, cos(_bob_t) * 0.008) * _sprint_blend
	var run_sway_rot := Vector3(cos(_bob_t) * 0.035, sin(_bob_t * 0.5) * 0.06, sin(_bob_t * 0.5) * 0.07) * _sprint_blend

	# Перезарядка: руки с оружием уходят вниз и вбок, потом возвращаются
	var reload_k := 0.0
	_sg_tilt = move_toward(_sg_tilt, 1.0 if _sg_active else 0.0, delta * 4.0)
	var sg_gun: bool = String(current.fp_pose) == "shotgun"
	if sg_gun:
		reload_k = smoothstep(0.0, 1.0, _sg_tilt)   # дробовик только наклоняется, с места не двигается
	elif _reloading:
		var progress := 1.0 - clampf(_reload_left / maxf(_reload_total, 0.01), 0.0, 1.0)
		reload_k = smoothstep(0.0, 0.16, progress) * (1.0 - smoothstep(0.84, 1.0, progress))   # поза держится всю перезарядку

	var atk_target := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	if _atk_step >= 0:
		_atk_p = minf(_atk_p + delta / float(ATK_DUR[_atk_step]), 1.0)
		atk_target = _atk_sample(ATK_FP[_atk_step], _atk_p)
		if _atk_p >= 1.0:
			_atk_step = -1
	var atk_k := minf(delta * 16.0, 1.0)   # одна скорость и во время удара, и после него: без рывка в конце
	_atk_pos = _atk_pos.lerp(Vector3(atk_target[0], atk_target[1], atk_target[2]), atk_k)
	_atk_rot = _atk_rot.lerp(Vector3(atk_target[3], atk_target[4], atk_target[5]), atk_k)
	_kick = move_toward(_kick, 0.0, delta * 0.6)
	_kick_rot = move_toward(_kick_rot, 0.0, delta * 0.5)

	# Бег: ствол опущен и уведён в сторону
	var sprint_off := Vector3(-0.06, -0.05, 0.05) * _sprint_blend
	# Для магазинного оружия крен положительный (+0.22), чтобы левое плечо уходило вниз за экран, а не в камеру
	var reload_off := Vector3(0.05, 0.05, -0.05) * reload_k * (0.0 if sg_gun else 1.0)
	var reload_pitch := (0.12 if sg_gun else 0.20) * reload_k
	var reload_roll := (-0.8 if sg_gun else 0.22) * reload_k
	var draw_off := Vector3(0.05, -0.32, 0.12) * draw_k
	var sway_k := 2.5 if current.melee else 1.0   # нож заметнее реагирует на поворот камеры
	var sway_pos := Vector3(-_sway.y * 0.35, _sway.x * 0.35, 0.0) if current.melee else Vector3.ZERO
	# Осмотр оружия при долгом простое
	var calm_now: bool = first_person and speed < 0.2 and not _aiming and not _reloading and _sprint_blend < 0.01 and _atk_step < 0 \
		and _draw_t >= 1.0 and absf(_kick) < 0.002 and not _sg_active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if calm_now:
		_idle_t += delta
	else:
		_idle_t = 0.0
	if _insp_p < 0.0 and _idle_t >= _next_insp:
		_insp_p = 0.0
		_insp_kind = 0 if current.melee else (randi() % 2)
		_idle_t = 0.0
		_next_insp = randf_range(14.0, 24.0)
	_insp_k = move_toward(_insp_k, 1.0 if calm_now else 0.0, delta * 6.0)
	if _insp_p >= 0.0:
		if calm_now:
			_insp_p += delta / float(INSPECT_DUR[_insp_kind])
		if _insp_p >= 1.0 or (not calm_now and _insp_k <= 0.0):
			_insp_p = -1.0
	_insp_pos = Vector3.ZERO
	_insp_rot = Vector3.ZERO
	if _insp_p >= 0.0:
		var bell := (0.5 - 0.5 * cos(_insp_p * TAU))
		bell = smoothstep(0.0, 1.0, bell) * _insp_k
		if _insp_kind == 0:
			# повернуть оружие боком к себе и чуть приблизить
			_insp_pos = Vector3(0.0, 0.03, 0.05) * bell
			_insp_rot = Vector3(0.16, -0.5, 0.18 * sin(_insp_p * TAU * 2.0)) * bell
		else:
			# наклонить, как будто проверяешь затвор или магазин, и слегка покачать
			_insp_pos = Vector3(-0.03, -0.02, 0.07) * bell
			_insp_rot = Vector3(-0.08, 0.15, 0.95 + 0.06 * sin(_insp_p * TAU * 3.0)) * bell
	_model_holder.position = current.hold_offset + sway_pos + Vector3(0.0, 0.0, _kick) + bob + sprint_off + run_sway_pos + reload_off + draw_off + _atk_pos + _insp_pos
	_model_holder.rotation = Vector3(
		_sway.x * sway_k + _kick_rot + deg_to_rad(current.fp_pitch_deg) + _atk_rot.x + _insp_rot.x - 0.35 * _sprint_blend + run_sway_rot.x + reload_pitch - 0.9 * draw_k + _ads_extra() - _sight_tilt() * _aim_blend,
		_sway.y * sway_k + 0.55 * _sprint_blend + run_sway_rot.y + 0.25 * draw_k + _atk_rot.y + _insp_rot.y,
		reload_roll + run_sway_rot.z + 0.3 * draw_k + clampf(-_sway.y * 0.6 * sway_k, -0.25, 0.25) + _atk_rot.z + _insp_rot.z
	)
	if _hands != null and is_instance_valid(_hands):
		_hands.visible = first_person   # руки видны только от первого лица


func _current_spread() -> float:
	var spread := current.spread_deg
	var speed: float = _player.call("get_move_speed")
	spread += clampf(speed / 7.5, 0.0, 1.0) * 2.5   # на ходу и особенно на бегу точность хуже
	if not _player.is_on_floor():
		spread += 3.0
	spread += _bloom
	return spread * lerpf(1.0, 0.35, _aim_blend)    # мушка собирает пули в кучу


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_combo_left = maxf(_combo_left - delta, 0.0)
	_atk_buffer = maxf(_atk_buffer - delta, 0.0)
	# Урон наносится в момент взмаха, а не при нажатии
	if _atk_step >= 0 and not _atk_hit_done and _atk_p >= float(ATK_HIT[_atk_step]):
		_atk_hit_done = true
		_melee_hit(_atk_step)

	# Часть отдачи камера возвращает сама, если стрельба прекратилась
	_since_shot += delta
	if _recoil_accum > 0.0 and _since_shot > 0.12 and not Input.is_action_pressed("fire"):
		var step := minf(_recoil_accum, 4.0 * delta)
		_recoil_accum -= step
		_player.call("add_recoil", -step, 0.0)

	_update_falling_mags(delta)
	if _reloading and _sg_active:
		_sg_update(delta)
		return
	if _reloading:
		_reload_left -= delta
		_reload_step(1.0 - clampf(_reload_left / maxf(_reload_total, 0.01), 0.0, 1.0))
		if _reload_left <= 0.0:
			_finish_reload()
		return

	if current == null or get_tree().paused or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if float(_player.get("health")) <= 0.0:
		return
	if _player.call("is_sprinting"):
		return   # на бегу оружие опущено, стрелять нельзя
	if (String(current.fp_pose) == "rifle" or String(current.fp_pose) == "machine_gun" or String(current.fp_pose) == "shotgun") and not bool(_player.call("is_first_person")) and not (_aiming and _tp_aim_blend > 0.5):
		return   # автомат и пулемёт от третьего лица в расслабленной позе: стрелять нельзя (пистолет можно)

	if current.melee:
		if Input.is_action_just_pressed("fire"):
			_atk_buffer = 0.3   # нажатие чуть раньше времени не пропадает, а ждёт следующего удара
		if _atk_buffer > 0.0 and _cooldown <= 0.0:
			_atk_buffer = 0.0
			_melee_attack()
		return

	var mode: int = _modes.get(current.id, Mode.SINGLE)
	var wants_fire := Input.is_action_pressed("fire") if mode == Mode.AUTO else Input.is_action_just_pressed("fire")
	if wants_fire and _cooldown <= 0.0:
		_try_fire()


# --- Выбор оружия --------------------------------------------------------

## Берёт оружие в руки; если оно уже в руках, убирает.
func toggle_weapon(weapon: Weapon) -> void:
	if current != null and current.id == weapon.id:
		holster()
	else:
		equip(weapon)


func equip(weapon: Weapon) -> void:
	if _inventory == null or not _inventory.is_equipped(weapon):
		return   # в руки можно взять только то, что лежит в слоте снаряжения
	_cancel_reload()
	current = weapon
	if not _mags.has(weapon.id):
		_mags[weapon.id] = 0
	if not _modes.has(weapon.id):
		_modes[weapon.id] = Mode.AUTO if weapon.can_auto else Mode.SINGLE
	_draw_t = 0.0
	_cooldown = _draw_time()   # пока оружие достают, стрелять нельзя
	_build_model()
	weapon_changed.emit(weapon)
	_emit_ammo()


func _clear_hand_weapon() -> void:
	var arms := _player.get_node_or_null("FpArms")
	if arms != null and arms.has_method("clear_weapon"):
		arms.call("clear_weapon")


func holster() -> void:
	_clear_hand_weapon()
	_cancel_reload()
	current = null
	_hands = null
	if _tp_model != null and is_instance_valid(_tp_model):
		_tp_model.queue_free()
	_tp_model = null
	if _aiming:
		_aiming = false
		aim_changed.emit(false)
	if _model_holder != null:
		for child in _model_holder.get_children():
			if child.is_in_group("weapon_model"):
				child.queue_free()
		_model_holder.visible = false
	weapon_changed.emit(null)


## Узел, в котором лежит модель оружия: руки от первого лица привязываются к нему.
func get_holder() -> Node3D:
	return _model_holder


## true, если у игрока есть руки модели (тогда старые руки-заглушки не показываются)
func _has_arm_model() -> bool:
	var arms := _player.get_node_or_null("FpArms")
	return arms != null and bool(arms.call("is_ready_ok"))


func _select_slot(slot: int) -> void:
	if _inventory == null:
		return
	# Клавиши 1/2 переключают между оружием, которое лежит в слотах снаряжения
	for equipped: Item in _inventory.equipment.values():
		if equipped is Weapon and (equipped as Weapon).slot == slot:
			toggle_weapon(equipped as Weapon)
			return
	notice.emit("В слоте %d нет оружия. Перетащите его в слот снаряжения (Tab)" % slot)


func _toggle_mode() -> void:
	if current == null or not (current.can_single and current.can_auto):
		return
	var mode: int = _modes.get(current.id, Mode.SINGLE)
	_modes[current.id] = Mode.SINGLE if mode == Mode.AUTO else Mode.AUTO
	_emit_ammo()


func _on_inventory_changed() -> void:
	if current != null and not _inventory.is_equipped(current):
		holster()   # оружие сняли или выбросили
	elif current != null:
		_emit_ammo()


## Оружие, положенное в слот снаряжения, сразу берётся в руки.
func _on_equipment_changed(slot_name: StringName) -> void:
	var item := _inventory.get_equipped(slot_name)
	if item is Weapon:
		equip(item as Weapon)


# --- Стрельба ------------------------------------------------------------

func _try_fire() -> void:
	var in_mag: int = _mags.get(current.id, 0)
	if in_mag <= 0:
		if _reserve() > 0:
			_start_reload()
		else:
			_cooldown = 0.25
			_click_player.play()
			if _empty_notice_cd <= 0.0:
				notice.emit("Нет патронов")
				_empty_notice_cd = 1.5
		return

	_mags[current.id] = in_mag - 1
	_cooldown = 60.0 / maxf(current.fire_rate, 1.0)
	_fire_bullet()
	_emit_ammo()


func _fire_bullet() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var arm := _player.get_node("SpringArm3D") as Node3D
	var cam_xf := camera.global_transform
	var forward := -cam_xf.basis.z
	# Луч начинается на уровне глаз игрока, чтобы не цеплять предметы позади него
	var start := cam_xf.origin + forward * cam_xf.origin.distance_to(arm.global_position)

	# В прицеливании пуля летит туда, куда смотрит само оружие (по линии прицела),
	# а не в центр экрана: при качании и отдаче оружие чуть отстаёт от камеры
	var base_dir := forward
	var base_right := cam_xf.basis.x
	var base_up := cam_xf.basis.y
	if _aim_blend > 0.01 and _player.call("is_first_person") and _model_holder != null:
		var holder_xf := _model_holder.global_transform
		var weapon_dir := (-holder_xf.basis.z).normalized()
		var sight_start := holder_xf.origin
		var kind := String(current.fp_pose)
		if SIGHTS.has(kind):
			var rear: Vector3 = SIGHTS[kind][0]
			var front: Vector3 = SIGHTS[kind][1]
			sight_start = holder_xf * rear
			weapon_dir = (holder_xf.basis * (Basis(Vector3.RIGHT, -_ads_extra()) * (front - rear))).normalized()
		base_dir = forward.slerp(weapon_dir, _aim_blend).normalized()
		start = start.lerp(sight_start, _aim_blend)
		base_right = base_dir.cross(Vector3.UP).normalized()
		base_up = base_right.cross(base_dir).normalized()

	for _pellet in maxi(current.pellets, 1):
		var cone := deg_to_rad(_current_spread())
		var angle := randf() * TAU
		var radius := sqrt(randf()) * tan(cone)
		var dir := (base_dir + base_right * cos(angle) * radius + base_up * sin(angle) * radius).normalized()
		var end := start + dir * current.max_range

		var query := PhysicsRayQueryParameters3D.create(start, end, 1)
		query.exclude = [_player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)

		var tracer_end := end
		if not hit.is_empty():
			tracer_end = hit["position"]
			_apply_hit(hit)

		_spawn_tracer(_muzzle.global_position, tracer_end)
	_muzzle_flash()
	_shot_player.play()
	get_tree().call_group("enemy", "hear_noise", _player.global_position, 38.0)

	# Отдача: камера подпрыгивает, оружие дёргается назад
	_bloom = minf(_bloom + current.spread_deg * 0.4, current.spread_deg * 3.0)
	var recoil_scale := lerpf(1.0, 0.6, _aim_blend)   # прицеливание смягчает отдачу
	if String(current.fp_pose) == "pistol":
		# пистолет подбрасывает вместе с кистями: откат назад и вверх, потом возвращается
		_kick = minf(_kick + 0.05, 0.09)
		_kick_rot = minf(_kick_rot + 0.10 * recoil_scale, 0.2)
	else:
		_kick = minf(_kick + 0.04, 0.08)
		_kick_rot = minf(_kick_rot + 0.03 * recoil_scale, 0.12)
	var pitch := current.recoil_pitch_deg * recoil_scale * randf_range(0.8, 1.2)
	var yaw_dir := 1.0 if randf() < 0.5 else -1.0
	_player.call("add_recoil", pitch, current.recoil_yaw_deg * recoil_scale * yaw_dir * randf())
	_recoil_accum += pitch * 0.6   # 60% подъёма камера потом вернёт сама
	_since_shot = 0.0
	_player.call("on_weapon_fired", clampf(current.recoil_pitch_deg / 1.2, 0.6, 2.0) * (0.7 if String(current.fp_pose) == "pistol" else 1.0))


## Следующий удар комбо: режущий слева -> режущий справа -> колющий.
func _melee_attack() -> void:
	var step := _combo_next if _combo_left > 0.0 else 0
	_combo_next = (step + 1) % 3
	_atk_step = step
	_atk_p = 0.0
	_atk_hit_done = false
	_atk_serial += 1
	_cooldown = float(ATK_DUR[step]) * ATK_CHAIN
	_combo_left = float(ATK_DUR[step]) + COMBO_WINDOW


func atk_duration(step: int) -> float:
	return float(ATK_DUR[clampi(step, 0, ATK_DUR.size() - 1)])


## Попадание удара: режущие бьют веером из трёх лучей, колющий — одним, но дальше.
func _melee_hit(step: int) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or current == null:
		return
	var arm := _player.get_node("SpringArm3D") as Node3D
	var cam_xf := camera.global_transform
	var forward := -cam_xf.basis.z
	var start := cam_xf.origin + forward * cam_xf.origin.distance_to(arm.global_position)
	var dirs: Array[Vector3] = [forward]
	if step < 2:
		dirs.append(forward.rotated(cam_xf.basis.y, 0.5))
		dirs.append(forward.rotated(cam_xf.basis.y, -0.5))
	var reach := current.melee_range + (0.25 if step == 2 else 0.0)
	var best := {}
	var best_dist := INF
	for dir: Vector3 in dirs:
		var query := PhysicsRayQueryParameters3D.create(start, start + dir * reach, 1)
		query.exclude = [_player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var d := start.distance_to(hit["position"] as Vector3)
		if d < best_dist:
			best_dist = d
			best = hit
	if best.is_empty():
		return
	var collider := best["collider"] as Node
	var point: Vector3 = best["position"]
	var normal: Vector3 = best["normal"]
	var dmg := current.damage * float(ATK_DMG[step])
	if collider != null and collider.has_method("apply_hit"):
		var result: Variant = collider.call("apply_hit", dmg, point, normal)
		hit_confirmed.emit(result is bool and result)
	elif collider != null and collider.has_method("take_damage"):
		collider.call("take_damage", dmg)
		hit_confirmed.emit(false)
	_spawn_sparks(point, normal, Color(0.9, 0.85, 0.7))


## Кривая Эрмита по ключам [доля, 6 значений]: плавное движение без остановок на ключах.
func _atk_sample(keys: Array, p: float) -> Array:
	var n := keys.size()
	if p <= float(keys[0][0]):
		return (keys[0] as Array).slice(1)
	if p >= float(keys[n - 1][0]):
		return (keys[n - 1] as Array).slice(1)
	var i := 0
	while i < n - 2 and float(keys[i + 1][0]) <= p:
		i += 1
	var t0 := float(keys[i][0])
	var t1 := float(keys[i + 1][0])
	var h := t1 - t0
	var u := (p - t0) / h
	var u2 := u * u
	var u3 := u2 * u
	var out: Array = []
	for c in range(1, 7):
		var p0 := float(keys[i][c])
		var p1 := float(keys[i + 1][c])
		var m0 := 0.0
		var m1 := 0.0
		if i > 0:
			m0 = (p1 - float(keys[i - 1][c])) / (t1 - float(keys[i - 1][0])) * h
		if i + 1 < n - 1:
			m1 = (float(keys[i + 2][c]) - p0) / (float(keys[i + 2][0]) - t0) * h
		out.append((2.0 * u3 - 3.0 * u2 + 1.0) * p0 + (u3 - 2.0 * u2 + u) * m0 + (-2.0 * u3 + 3.0 * u2) * p1 + (u3 - u2) * m1)
	return out


func _apply_hit(hit: Dictionary) -> void:
	var collider := hit["collider"] as Node
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	if collider != null and collider.has_method("apply_hit"):
		var result: Variant = collider.call("apply_hit", current.damage, point, normal)
		hit_confirmed.emit(result is bool and result)
		return
	if collider != null and collider.has_method("take_damage"):
		collider.call("take_damage", current.damage)
		hit_confirmed.emit(false)
	ShotFx.impact(_scene_root(), point, normal)
	_spawn_hole(point, normal)


# --- Перезарядка ---------------------------------------------------------

func _reserve() -> int:
	if _inventory == null or current == null:
		return 0
	return _inventory.get_count(current.ammo_id)


func _start_reload() -> void:
	if current == null or current.melee:
		return
	if _reloading:
		if _sg_active:
			_sg_end(true)   # повторное нажатие R останавливает зарядку дробовика
		return
	if int(_mags.get(current.id, 0)) >= current.magazine_size:
		return
	if _reserve() <= 0:
		if _empty_notice_cd <= 0.0:
			notice.emit("Нет патронов")
			_empty_notice_cd = 1.5
		return
	if String(current.fp_pose) == "shotgun":
		_sg_begin()
		return
	# Стресс замедляет перезарядку: мало здоровья или только что попали, руки торопятся и дрожат
	var health_fraction := float(_player.get("health")) / maxf(float(_player.get("max_health")), 1.0)
	var trauma: float = _player.call("get_trauma")
	var stress := clampf((1.0 - health_fraction) * 0.6 + trauma * 0.6, 0.0, 1.0)
	_reload_total = current.reload_time * 0.75 * (1.0 + stress * 0.8)   # 0.75: перезарядка бодрее
	if randf() < trauma * 0.5:
		_reload_total += 0.5   # выронил или замешкался
	_reloading = true
	_reload_left = _reload_total
	_rl_stage = 0
	_reload_serial += 1
	_reload_player.play()
	reload_started.emit(_reload_total)


func _finish_reload() -> void:
	_reload_step(1.0)
	_reloading = false
	if current == null:
		return
	var need := current.magazine_size - int(_mags.get(current.id, 0))
	var taken := _inventory.remove_item(current.ammo_id, mini(need, _reserve()))
	_mags[current.id] = int(_mags.get(current.id, 0)) + taken
	_cooldown = 0.15
	_emit_ammo()


func _cancel_reload() -> void:
	if _sg_active:
		_sg_active = false
		_free_shells()
	if _reloading:
		_reloading = false
		_reload_player.stop()
		_rl_restore()


func _emit_ammo() -> void:
	if current == null:
		return
	if current.melee:
		ammo_changed.emit(0, 0, "БЛИЖНИЙ БОЙ")
		return
	var mode: int = _modes.get(current.id, Mode.SINGLE)
	var text := "ОЧЕРЕДЬ" if mode == Mode.AUTO else "ОДИНОЧНЫЕ"
	ammo_changed.emit(int(_mags.get(current.id, 0)), _reserve(), text)


# --- Построение и эффекты -------------------------------------------------

func _build_nodes() -> void:
	_model_holder = Node3D.new()
	_model_holder.visible = false
	add_child(_model_holder)

	_muzzle = Node3D.new()
	_model_holder.add_child(_muzzle)

	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.8, 0.5)
	_flash_light.light_energy = 3.0
	_flash_light.omni_range = 6.0
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	_muzzle.add_child(_flash_light)

	_flash_quad = ShotFx.make_star(_muzzle)
	_flash_extra = ShotFx.make_flames(_muzzle)

	_shot_player = _make_audio(null, -14.0)
	_shot_player.max_polyphony = 4
	_click_player = _make_audio(Fx.load_stream(CLICK_SOUND, false), -14.0)
	_reload_player = _make_audio(Fx.load_stream(RELOAD_SOUND, false), -16.0)


func _make_audio(stream: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.unit_size = 10.0
	p.max_distance = 150.0
	_model_holder.add_child(p)
	return p


func _build_model() -> void:
	_clear_hand_weapon()
	for child in _model_holder.get_children():
		if child.is_in_group("weapon_model"):
			child.queue_free()

	var model: Node3D = null
	if current.model_path != "" and ResourceLoader.exists(current.model_path):
		if not _scene_cache.has(current.model_path):
			_scene_cache[current.model_path] = load(current.model_path)
		var scene := _scene_cache[current.model_path] as PackedScene
		if scene != null:
			model = scene.instantiate() as Node3D
	if model == null:
		# Запасной вариант, если модели нет: простой брусок
		var fallback := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.04, 0.06, 0.3)
		fallback.mesh = box
		model = fallback
	model.add_to_group("weapon_model")
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_polish_knife(model)
	_polish_gun(model, current.model_path)
	var in_hand := false
	if current.melee:
		# Нож от первого лица лежит в руке модели так же, как у третьего лица (TP_HAND): привязан к кости кисти
		var arms := _player.get_node_or_null("FpArms")
		if arms != null and bool(arms.call("is_ready_ok")):
			in_hand = bool(arms.call("attach_weapon", model, TP_HAND[String(current.fp_pose)]))
		if not in_hand:
			var tilt := Basis(Vector3.RIGHT, deg_to_rad(KNIFE_FP_PITCH))
			model.transform = Transform3D(tilt, KNIFE_FP_PIVOT - tilt * KNIFE_FP_PIVOT)
	if not in_hand:
		_model_holder.add_child(model)
	_fp_model = model
	_fp_mag = _make_mag(model)
	_model_holder.visible = true
	_build_tp_model()
	_muzzle.position = current.muzzle_offset

	# Временные руки: стоят в тех же координатах, что и модель оружия
	_hands = null
	if not _has_arm_model() and current.hands_path != "" and ResourceLoader.exists(current.hands_path):
		if not _scene_cache.has(current.hands_path):
			_scene_cache[current.hands_path] = load(current.hands_path)
		var hands_scene := _scene_cache[current.hands_path] as PackedScene
		if hands_scene != null:
			_hands = hands_scene.instantiate() as Node3D
			_hands.add_to_group("weapon_model")
			for node in _hands.find_children("*", "GeometryInstance3D", true, false):
				(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_model_holder.add_child(_hands)

	_shot_player.stream = Fx.load_stream(current.shot_sound_path, false)
	_shot_player.volume_db = current.shot_volume_db


func _muzzle_flash() -> void:
	var kind := String(current.fp_pose)
	ShotFx.flash(_flash_quad, _flash_extra, _flash_light, kind)
	_flash_time = 0.055
	ShotFx.muzzle_burst(_scene_root(), _muzzle, kind, _player)


func _scene_root() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	ShotFx.tracer(_scene_root(), from, to)


func _spawn_sparks(point: Vector3, normal: Vector3, color: Color) -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.emitting = false
	sparks.amount = 8
	sparks.lifetime = 0.35
	sparks.explosiveness = 1.0
	sparks.direction = normal
	sparks.spread = 55.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 4.0
	sparks.gravity = Vector3(0.0, -9.0, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, 0.025)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	sparks.mesh = mesh
	_scene_root().add_child(sparks)
	sparks.global_position = point + normal * 0.02
	sparks.emitting = true
	get_tree().create_timer(0.8).timeout.connect(sparks.queue_free)


## Тёмное пятно-след от пули на неподвижных поверхностях (старые исчезают).
func _spawn_hole(point: Vector3, normal: Vector3) -> void:
	var hole := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.85)
	mat.albedo_texture = Fx.soft_dot()
	quad.material = mat
	hole.mesh = quad
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scene_root().add_child(hole)
	hole.global_position = point + normal * 0.015
	var up := Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT
	hole.look_at(point - normal, up)   # лицевая сторона квадрата смотрит вдоль нормали
	_holes.append(hole)
	if _holes.size() > MAX_HOLES:
		var old: Node3D = _holes.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# --- Управление ----------------------------------------------------------

func _setup_input_map() -> void:
	var keys: Dictionary = {
		"weapon_1": KEY_1,
		"weapon_2": KEY_2,
		"weapon_3": KEY_3,
		"reload": KEY_R,
		"fire_mode": KEY_B,
	}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key_event := InputEventKey.new()
		key_event.physical_keycode = keys[action]
		InputMap.action_add_event(action, key_event)
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire")
		var mouse_event := InputEventMouseButton.new()
		mouse_event.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("fire", mouse_event)
	if not InputMap.has_action("aim"):
		InputMap.add_action("aim")
		var aim_event := InputEventMouseButton.new()
		aim_event.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("aim", aim_event)


# --- Оружие в руках у модели (третье лицо) --------------------------------

## Копия оружия на кости груди: едет вместе с телом, руки в анимациях лежат на ней.
func _build_tp_model() -> void:
	if _tp_model != null and is_instance_valid(_tp_model):
		_tp_model.queue_free()
	_tp_model = null
	var skeleton := _find_player_skeleton()
	if skeleton == null:
		return
	if _tp_attach == null or not is_instance_valid(_tp_attach):
		_tp_attach = BoneAttachment3D.new()
		_tp_attach.name = "TpWeaponAttach"
		skeleton.add_child(_tp_attach)
		_tp_attach.bone_name = "Chest"
	_tp_attach.bone_name = "Hand.R" if current.melee else "Chest"
	var model: Node3D = null
	if current.model_path != "" and _scene_cache.has(current.model_path):
		model = (_scene_cache[current.model_path] as PackedScene).instantiate() as Node3D
	if model == null:
		return
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_polish_knife(model)
	_polish_gun(model, current.model_path)
	_tp_attach.add_child(model)
	_tp_model = model
	_tp_mag = _make_mag(model)


## Лезвие ножа блестит как сталь: гладкая поверхность, высокая металличность, светлее исходной текстуры.
## Материал knife_blade задан в knife.glb; рукоять остаётся матовой.
func _polish_knife(model: Node) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null and mat.resource_name == "knife_blade":
				mat.metallic = 0.95
				mat.metallic_specular = 1.0
				mat.roughness = 0.16
				mat.albedo_color = Color(1.9, 1.9, 1.95)


## Металл огнестрельного оружия блестит: маска металла/шероховатости (R = металл, G = шероховатость)
## построена по текстуре: серые части — сталь, дерево и пластик остаются матовыми.
func _polish_gun(model: Node, model_path: String) -> void:
	var orm_path := model_path.replace(".glb", "_orm.png")
	if not ResourceLoader.exists(orm_path):
		return
	var orm := load(orm_path) as Texture2D
	if orm == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null and mat.metallic_texture == null:
				# Делаем металл автомата светлее и отчётливее
				mat.albedo_color = Color(1.35, 1.35, 1.4)
				mat.metallic = 1.0
				mat.metallic_texture = orm
				mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				mat.metallic_specular = 0.95
				mat.roughness = 0.85
				mat.roughness_texture = orm
				mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN


func _find_player_skeleton() -> Skeleton3D:
	var mesh := _player.get_node_or_null("Mesh")
	if mesh == null:
		return null
	return mesh.find_child("Skeleton3D", true, false) as Skeleton3D


func _update_tp_weapon(first_person: bool) -> void:
	if current == null:
		if _tp_model != null and is_instance_valid(_tp_model):
			_tp_model.queue_free()
		_tp_model = null
		_follow_w = 0.0
		if follow != null:
			follow.set("w", 0.0)
		return
	if _tp_model == null or not is_instance_valid(_tp_model):
		return
	var kind := String(current.fp_pose)
	if not TP_LOW.has(kind):
		kind = "rifle"
	_tp_model.visible = not first_person
	_tp_model.transform = (TP_LOW[kind] as Transform3D).interpolate_with(_aim_tf(kind), smoothstep(0.0, 1.0, _tp_aim_blend))
	if TP_RUN_TF.has(kind) and _tp_run_blend > 0.001:
		_tp_model.transform = _tp_model.transform.interpolate_with(TP_RUN_TF[kind] as Transform3D, smoothstep(0.0, 1.0, _tp_run_blend))
	elif TP_RUN.has(kind) and _tp_run_blend > 0.001:
		var rr: Array = TP_RUN[kind]
		var run_tf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(rr[2]))) * Basis(Vector3.RIGHT, deg_to_rad(float(rr[1]))) * Basis(Vector3.UP, PI), rr[0] as Vector3)
		_tp_model.transform = _tp_model.transform.interpolate_with(run_tf, smoothstep(0.0, 1.0, _tp_run_blend))
	if _draw_t < 1.0 and DRAW_PATH.has(kind):
		# то же движение, что в анимации draw_*: из кармана / из-за спины в позу «наготове»
		var k := smoothstep(0.0, 1.0, _draw_t)
		var low := TP_LOW[kind] as Transform3D
		var pth: Array = DRAW_PATH[kind]
		var r1 := Vector3(low.origin.x, -low.origin.z, low.origin.y + 1.242)   # положение в координатах рига
		var ro: Vector3 = (1.0 - k) * (1.0 - k) * (pth[0] as Vector3) + 2.0 * k * (1.0 - k) * (pth[1] as Vector3) + k * k * r1
		var pitch_low := float(TP_LOW_PITCH.get(kind, 0.0))
		var yaw_low := float(TP_LOW_YAW.get(kind, 0.0)) * k
		var pitch := lerpf(float(pth[2]), pitch_low, k)
		_tp_model.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_low)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.UP, PI), Vector3(ro.x, ro.z - 1.242, -ro.y))
	# Отдача в третьем лице: оружие толкает назад и подбрасывает ствол (у автомата слабее)
	if _lr_w > 0.001 and LOW_READY_KINDS.has(kind):
		_tp_model.transform = _tp_model.transform.interpolate_with(_low_ready_tf(kind), _lr_w)
	var rk := 1.0 if kind == "pistol" else 0.55
	var tpt := _tp_model.transform
	tpt.origin += Vector3(0.0, 0.0, -_kick * 0.5 * rk + 0.0)
	tpt.basis = Basis(Vector3.RIGHT, -_kick_rot * 1.1 * rk) * tpt.basis
	if kind == "pistol" and _player.get("_torso_aim") != null:
		tpt.origin += Vector3(_player.get("_torso_aim").get("arm_delta"))   # руки сдвинуты влево вместе с оружием
	_tp_model.transform = tpt
	if current.melee and TP_HAND.has(kind):
		_tp_model.transform = TP_HAND[kind] as Transform3D
	if follow != null:
		var insp: bool = float(_player.get("_tp_insp_t")) >= 0.0
		var hold: bool = not first_person and not current.melee and grips.has(kind) and (insp or _aiming or _lr_w > 0.5) and not _reloading and _draw_t >= 1.0
		_follow_w = move_toward(_follow_w, 1.0 if hold else 0.0, get_process_delta_time() * 7.0) if _draw_t >= 1.0 else 0.0
		follow.set("model", _tp_model)
		if grips.has(kind):
			var g: Array = grips[kind]
			follow.set("grip", g[0])
			follow.set("grip_l", (g[1] as Transform3D).interpolate_with(g[2], smoothstep(0.0, 1.0, _tp_aim_blend)))
		follow.set("base", _tp_model.transform)
		follow.set("kick", _kick * 0.5 * rk)
		follow.set("kick_rot", _kick_rot * 1.1 * rk)
		follow.set("w", _follow_w)
	for child in _model_holder.get_children():
		if child.is_in_group("weapon_model"):
			(child as Node3D).visible = first_person


	if not first_person:
		# вспышка и звук выстрела идут от настоящего ствола
		_model_holder.global_transform = _tp_model.global_transform


func _aim_tf(kind: String) -> Transform3D:
	return aim_tfs.get(kind, TP_AIM[kind]) as Transform3D


## Положение оружия «наготове» (при входе в прицел переходит в положение прицеливания).
func _low_ready_tf(kind: String) -> Transform3D:
	var aim_tf := _aim_tf(kind)
	var ready := ready_tfs.get(kind, aim_tf) as Transform3D
	return ready.interpolate_with(aim_tf, smoothstep(0.0, 1.0, _tp_aim_blend))


# --- Прицеливание по мушке ----------------------------------------------------

## Угол линии «целик — мушка» к оси оружия (рад). Оружие в прицеливании чуть
## поворачивается на этот угол, чтобы линия прицела легла параллельно взгляду.
func _sight_tilt() -> float:
	if current == null:
		return 0.0
	var kind := String(current.fp_pose)
	if not SIGHTS.has(kind):
		return 0.0
	var rear: Vector3 = SIGHTS[kind][0]
	var front: Vector3 = SIGHTS[kind][1]
	return atan2(front.y - rear.y, -(front.z - rear.z))


## Смещение «руки» в прицеливании: целик встаёт точно на линию взгляда (по центру
## экрана), глубина берётся из ads_offset оружия.
func _sight_ads_offset() -> Vector3:
	var ads := current.ads_offset
	var kind := String(current.fp_pose)
	if SIGHTS.has(kind):
		var rear: Vector3 = SIGHTS[kind][0]
		var rr := Basis(Vector3.RIGHT, -_sight_tilt()) * rear
		ads.x = -rr.x - current.hold_offset.x
		ads.y = -rr.y - current.hold_offset.y
		# доп. наклон ствола поднимает мушку над перекрестием — опускаем оружие, чтобы верх мушки лёг на него
		var full_extra := float(ADS_EXTRA_TILT.get(kind, 0.0))
		var front: Vector3 = SIGHTS[kind][1]
		var mult := 0.72 if kind == "machine_gun" else 0.95
		ads.y -= sin(full_extra) * absf(front.z - rear.z) * mult
	return ads


func _draw_time() -> float:
	if current == null:
		return 0.5
	return float(DRAW_TIME.get(String(current.fp_pose), DRAW_TIME["rifle"]))


func _ads_extra() -> float:
	if current == null:
		return 0.0
	return float(ADS_EXTRA_TILT.get(String(current.fp_pose), 0.0)) * _aim_blend


# --- Магазины и перезарядка ------------------------------------------------------

## Магазин лежит в отдельном файле (<оружие>_mag.glb) в той же системе координат, что и оружие.
func _make_mag(model: Node3D) -> Node3D:
	if current == null or current.melee:
		return null
	var path := current.model_path.replace(".glb", "_mag.glb")
	if not ResourceLoader.exists(path):
		return null
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path)
	var scene := _scene_cache[path] as PackedScene
	if scene == null:
		return null
	var mag := scene.instantiate() as Node3D
	for node in mag.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_polish_gun(mag, current.model_path)
	# В магазине есть открытые срезы (модель отрезана от оружия): рисуем обе стороны граней,
	# чтобы вместо дыры была видна внутренняя стенка
	for node in mag.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src != null:
				var dm := src.duplicate() as BaseMaterial3D
				dm.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(i, dm)
	model.add_child(mag)
	return mag


func _get_tp_hand_l() -> BoneAttachment3D:
	if _tp_hand_l != null and is_instance_valid(_tp_hand_l):
		return _tp_hand_l
	var skeleton := _find_player_skeleton()
	if skeleton == null or skeleton.find_bone("Hand.L") < 0:
		return null
	_tp_hand_l = BoneAttachment3D.new()
	_tp_hand_l.name = "TpHandL"
	_tp_hand_l.bone_name = "Hand.L"
	skeleton.add_child(_tp_hand_l)
	return _tp_hand_l


func _get_fp_hand_l() -> Node3D:
	var arms := _player.get_node_or_null("FpArms")
	if arms != null and arms.has_method("get_hand_l"):
		return arms.call("get_hand_l") as Node3D
	return null


func _reparent_keep(node: Node3D, new_parent: Node) -> void:
	if node == null or not is_instance_valid(node) or new_parent == null:
		return
	node.reparent(new_parent, true)


## Ход перезарядки по доле времени: рука берёт магазин, старый падает, из подсумка достаётся новый и вставляется.
func _reload_step(p: float) -> void:
	if current == null or current.melee:
		return
	if _rl_stage == 0 and p >= RL_GRAB:
		_rl_stage = 1
		_reparent_keep(_fp_mag, _get_fp_hand_l())
		_reparent_keep(_tp_mag, _get_tp_hand_l())
		_fp_grip = _fp_mag.transform if _fp_mag != null and is_instance_valid(_fp_mag) else Transform3D.IDENTITY
		_tp_grip = _tp_mag.transform if _tp_mag != null and is_instance_valid(_tp_mag) else Transform3D.IDENTITY
	if _rl_stage == 1 and p >= RL_DROP:
		_rl_stage = 2
		var fp_active: bool = _player.call("is_first_person")
		_drop_mag(_fp_mag if fp_active else _tp_mag)
		if fp_active:
			if _tp_mag != null and is_instance_valid(_tp_mag): _tp_mag.queue_free()
		else:
			if _fp_mag != null and is_instance_valid(_fp_mag): _fp_mag.queue_free()
		_fp_mag = null
		_tp_mag = null
	if _rl_stage == 2 and p >= RL_NEW:
		_rl_stage = 3
		_fp_mag = _make_mag_in_hand(_fp_model, _get_fp_hand_l(), _fp_grip)
		_tp_mag = _make_mag_in_hand(_tp_model, _get_tp_hand_l(), _tp_grip)
	if _rl_stage == 3 and p >= RL_SEAT:
		_rl_stage = 4
		_seat_mag(_fp_mag, _fp_model)
		_seat_mag(_tp_mag, _tp_model)


var _fp_grip: Transform3D = Transform3D.IDENTITY
var _tp_grip: Transform3D = Transform3D.IDENTITY

func _make_mag_in_hand(model: Node3D, hand: Node3D, grip: Transform3D) -> Node3D:
	if model == null or not is_instance_valid(model):
		return null
	var mag := _make_mag(model)
	if mag != null and hand != null:
		mag.reparent(hand, false)
		mag.transform = grip
	return mag


func _seat_mag(mag: Node3D, model: Node3D) -> void:
	if mag == null or not is_instance_valid(mag) or model == null or not is_instance_valid(model):
		return
	mag.reparent(model, false)
	mag.transform = Transform3D.IDENTITY


func _drop_mag(mag: Node3D) -> void:
	if mag == null or not is_instance_valid(mag):
		return
	var xf := mag.global_transform
	mag.get_parent().remove_child(mag)
	get_tree().current_scene.add_child(mag)
	mag.global_transform = xf
	var side := (_player as Node3D).global_transform.basis.x
	_falling_mags.append({"node": mag, "vel": Vector3(0.0, -0.4, 0.0) + side * randf_range(-0.3, 0.3), "spin": Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-4, 4)), "t": 0.0, "landed": 0.0})


func _update_falling_mags(delta: float) -> void:
	for i in range(_falling_mags.size() - 1, -1, -1):
		var d: Dictionary = _falling_mags[i]
		var n := d["node"] as Node3D
		if n == null or not is_instance_valid(n):
			_falling_mags.remove_at(i)
			continue
		var floor_y := _player.global_position.y + 0.03
		if float(d["landed"]) <= 0.0:
			d["vel"] = (d["vel"] as Vector3) + Vector3(0.0, -9.8 * delta, 0.0)
			n.global_position += (d["vel"] as Vector3) * delta
			n.rotate_x((d["spin"] as Vector3).x * delta)
			n.rotate_z((d["spin"] as Vector3).z * delta)
			if n.global_position.y <= floor_y:
				n.global_position.y = floor_y
				d["landed"] = 0.001
		else:
			d["landed"] = float(d["landed"]) + delta
			if float(d["landed"]) > 0.6:
				n.queue_free()
				_falling_mags.remove_at(i)


## Возвращает магазин на место (отмена перезарядки).
func _rl_restore() -> void:
	_free_shells()
	for m in [_fp_mag, _tp_mag]:
		if m != null and is_instance_valid(m):
			m.queue_free()
	_fp_mag = null
	_tp_mag = null
	if _fp_model != null and is_instance_valid(_fp_model) and current != null:
		_fp_mag = _make_mag(_fp_model)
	if _tp_model != null and is_instance_valid(_tp_model) and current != null:
		_tp_mag = _make_mag(_tp_model)
	_rl_stage = 0


# --- Дробовик: патроны в барабан по одному -------------------------------------

## Анимация перезарядки (120 кадров) — это вход + цикл «достал патрон из подсумка — вставил»:
## первая вставка на 0.31, дальше каждые 0.27. Время анимации ведёт код, поэтому цикл можно
## крутить столько раз, сколько нужно патронов, и остановить в любой момент.
const SG_RATE := 1.0 / 3.0      # доля анимации в секунду
const SG_PERIOD := 0.27
const SG_TAKE0 := 0.17          # рука достаёт патрон из подсумка
const SG_IN0 := 0.31            # патрон вставлен в барабан
const SG_LOOP_START := 0.35
## Положение патрона в пальцах относительно кости Hand.L (рассчитано в Blender)
const SG_SHELL_HAND := Transform3D(Basis(Vector3(-0.10603, 0.06029, -0.99253), Vector3(-0.98940, -0.10603, 0.09925), Vector3(-0.09925, 0.99253, 0.07090)), Vector3(-0.03618, 0.00045, -0.05660))
## Во сколько раз патрон в руке крупнее модели на земле (в руках мелкий патрон плохо виден)
const SG_SHELL_SCALE := 1.5
var _sg_shells: Array = []
var _sg_active: bool = false
var _sg_u: float = 0.0
var _sg_total: int = 0
var _sg_k_take: int = 0
var _sg_k_in: int = 0
var _sg_tilt: float = 0.0


func _sg_begin() -> void:
	_sg_total = mini(current.magazine_size - int(_mags.get(current.id, 0)), _reserve())
	_sg_u = 0.0
	_sg_k_take = 0
	_sg_k_in = 0
	_sg_active = true
	_reloading = true
	_reload_serial += 1
	_reload_player.play()
	reload_started.emit((SG_IN0 + SG_PERIOD * float(_sg_total - 1)) / SG_RATE + 0.4)


func _sg_update(delta: float) -> void:
	if _sg_u > 0.05 and (Input.is_action_just_pressed("fire") or Input.is_action_just_pressed("reload") or Input.is_action_pressed("aim") or bool(_player.call("is_sprinting"))):
		_sg_end(true)
		return
	_sg_u += delta * SG_RATE
	while _sg_k_take < _sg_total and _sg_u >= SG_TAKE0 + SG_PERIOD * float(_sg_k_take):
		_free_shells()
		_sg_shells.append(_make_shell(_get_fp_hand_l()))
		_sg_shells.append(_make_shell(_get_tp_hand_l()))
		_sg_k_take += 1
	while _sg_k_in < _sg_total and _sg_u >= SG_IN0 + SG_PERIOD * float(_sg_k_in):
		_free_shells()
		var taken := _inventory.remove_item(current.ammo_id, mini(1, _reserve()))
		_mags[current.id] = int(_mags.get(current.id, 0)) + taken
		_emit_ammo()
		_sg_k_in += 1
	if _sg_k_in >= _sg_total:
		_sg_end(false)


func _sg_end(interrupted: bool) -> void:
	_sg_active = false
	_reloading = false
	_free_shells()
	_cooldown = 0.15
	if interrupted:
		_reload_player.stop()
	_emit_ammo()


## Время анимации перезарядки дробовика (доля 0..1): вход, потом цикл
## Куда сместить левую кисть при вставке дроби, чтобы патрон попал в барабан (точка в системе меша SG_export, м)
const SG_REACH_TARGET := Vector3(-0.037, 0.005, 0.041)
var _sg_reach_s: float = 0.0


## Вес «кисть тянется к барабану»: растёт перед вставкой каждого патрона и спадает после.
func sg_shell_off() -> Vector3:
	return SG_SHELL_HAND.origin


func sg_reach_w() -> float:
	return _sg_reach_s


func _sg_reach_update(delta: float) -> void:
	var target := 0.0
	if _sg_active and current != null and String(current.fp_pose) == "shotgun":
		var x := _sg_u - SG_IN0
		x -= roundf(maxf(x, 0.0) / SG_PERIOD) * SG_PERIOD
		target = smoothstep(-0.09, -0.04, x) * (1.0 - smoothstep(-0.005, 0.045, x))
	_sg_reach_s = move_toward(_sg_reach_s, target, delta * 10.0)
	var hr: Object = _player.get("_hand_reach")
	if hr != null:
		hr.set("w", _sg_reach_s)
		if _sg_reach_s > 0.001:
			hr.set("target_world", sg_reach_world(true))
			hr.set("hold_off", SG_SHELL_HAND.origin)


## Точка барабана в мировых координатах для модели оружия от первого (tp=false) или третьего лица.
func sg_reach_world(tp: bool) -> Vector3:
	var root: Node = _tp_model if tp else _model_holder
	if root == null or not is_instance_valid(root):
		return Vector3.ZERO
	var mi := root.find_child("SG_export", true, false) as Node3D
	if mi == null:
		return Vector3.ZERO
	return mi.global_transform * SG_REACH_TARGET


func sg_anim_u() -> float:
	if _sg_u <= SG_LOOP_START:
		return _sg_u
	return SG_LOOP_START + fmod(_sg_u - SG_LOOP_START, SG_PERIOD)


func _make_shell(hand: Node3D) -> Node3D:
	var path := "res://assets/shotgun_shell.glb"
	if hand == null or not ResourceLoader.exists(path):
		return null
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path)
	var shell := (_scene_cache[path] as PackedScene).instantiate() as Node3D
	for node in shell.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.add_child(shell)
	shell.transform = SG_SHELL_HAND.scaled_local(Vector3.ONE * SG_SHELL_SCALE)
	return shell


func _free_shells() -> void:
	for sh in _sg_shells:
		if sh != null and is_instance_valid(sh):
			sh.queue_free()
	_sg_shells.clear()
