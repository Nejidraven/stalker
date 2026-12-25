extends CharacterBody3D
## Враг «Эгрегор». Стоит на посту, замечает игрока (зрение, выстрелы, попадания), сближается,
## стреляет очередями из АК, ищет потерянного игрока и возвращается. Падает и через время встаёт на посту.
## Анимации, хват и положения оружия берутся у игрока (у них общий риг).
## Попадание в голову наносит двойной урон.

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const MODEL_PATH := "res://assets/enemy_egregor.glb"
const PLAYER_MODEL_PATH := "res://assets/stalker_character.glb"
const BloodFx := preload("res://scripts/fx/blood_fx.gd")
const Ragdoll := preload("res://scripts/fx/ragdoll.gd")
const HIT_SOUND := "res://assets/audio/bullet_hit.wav"
const HEAD_HEIGHT := 1.5
const WEAPON_RES := "res://resources/items/ak74.tres"
const ShotFx := preload("res://scripts/fx/shot_fx.gd")
const AimStance := preload("res://scripts/player/aim_stance.gd")
const ArmClip := preload("res://scripts/player/arm_clip.gd")
const WeaponFollow := preload("res://scripts/player/weapon_follow.gd")
const WeaponCtl := preload("res://scripts/weapons/weapon_controller.gd")

## GUARD — на посту, ALERT — заметил и вскидывает оружие, COMBAT — бой,
## SEARCH — идёт туда, где видел или слышал игрока, RETURN — назад на пост
const Tactics := preload("res://scripts/world/enemy_tactics.gd")
const BodyStance := preload("res://scripts/player/body_stance.gd")
const MAG := 24
enum Move { OPEN, TO_COVER, HIDE, PEEK }

enum State { GUARD, ALERT, COMBAT, SEARCH, RETURN }

@export var max_health: float = 150.0
@export var respawn_time: float = 15.0
@export_group("ИИ")
## Выключить, чтобы враг снова стал неподвижной мишенью
@export var ai_enabled: bool = true
@export var sight_range: float = 32.0
@export var sight_fov_deg: float = 130.0
@export var walk_speed: float = 1.4
@export var run_speed: float = 3.2
## Урон одной пули (до брони игрока)
@export var damage: float = 6.0
## Разброс стрельбы, градусы
@export var spread_deg: float = 3.2
@export_group("")
@export var idle_animation: String = "idle_loop"
@export var model_path: String = MODEL_PATH

var health: float
var _dead: bool = false
var _label: Label3D
var _hit_sound: AudioStreamPlayer3D
var _anim: AnimationPlayer
var _stagger_tween: Tween
var _last_hit: Vector3 = Vector3.ZERO
var _last_dir: Vector3 = Vector3.FORWARD
var _skeleton: Skeleton3D
var _react: SkeletonModifier3D   # откидывание торса и рук при попадании
var _react_gap := 0.0

var state: State = State.GUARD
var _home := Vector3.ZERO
var _home_yaw := 0.0
var _ready_done := false
var _sees := false
var _sense_t := 0.0
var _react_t := 0.0
var _lost_t := 0.0
var _search_t := 0.0
var _last_known := Vector3.ZERO
var _fire_t := 0.0
var _burst_left := 0
var _strafe_t := 2.0
var _strafe := 0.0
var _avoid_side := 1.0
var _idle_clock := 0.0
var _aim_w := 0.0       # 0..1 — оружие вскинуто
var _aim_off := 0.0     # доворот корпуса, чтобы ствол смотрел точно в цель
var _weapon: Weapon
var _gun: Node3D
var _gun_base := Transform3D.IDENTITY
var _muzzle: Node3D
var _flash_star: MeshInstance3D
var _flash_flames: Node3D
var _flash_light: OmniLight3D
var _flash_t := 0.0
var _shot_sound: AudioStreamPlayer3D
var _stance_mod: SkeletonModifier3D
var _clip_mod: SkeletonModifier3D
var _follow_mod: SkeletonModifier3D
var _dropped: RigidBody3D
var _aim_tfs: Dictionary = {}
var _ready_tfs: Dictionary = {}
var _grips: Dictionary = {}

@onready var _pivot: Node3D = $Pivot
@onready var _shape: CollisionShape3D = $CollisionShape3D


var _body: SkeletonModifier3D      # присед, наклон, разворот ног
var tactic: int = Move.OPEN
var cover := {}
var _crouch := 0.0
var _crouch_goal := 0.0
var _lean := 0.0
var _lean_goal := 0.0
var _twist := 0.0
var _tactic_t := 0.0
var _peeks := 0
var _mag := MAG
var _blind_t := 0.0
var _path := PackedVector3Array()
var _path_to := Vector3.INF
var _stuck_t := 0.0
var _patrol_t := 9.0
var _patrol_to := Vector3.INF


func _ready() -> void:
	add_to_group("target_dummy")
	add_to_group("enemy")
	health = max_health
	_build_model()
	_build_label()
	_hit_sound = AudioStreamPlayer3D.new()
	_hit_sound.stream = Fx.load_stream(HIT_SOUND, false)
	_hit_sound.volume_db = -10.0
	_hit_sound.unit_size = 8.0
	add_child(_hit_sound)
	floor_snap_length = 0.4
	_build_weapon()
	await _snap_to_ground()
	_home = global_position
	_home_yaw = atan2(-_home.x, -_home.z) if Vector2(_home.x, _home.z).length() > 1.0 else 0.0
	_pivot.rotation.y = _home_yaw
	Tactics.build(self)
	_patrol_t = randf_range(8.0, 14.0)
	_ready_done = true


func _build_model() -> void:
	if not ResourceLoader.exists(model_path):
		push_warning("Enemy: нет модели %s" % model_path)
		return
	var scene := load(model_path) as PackedScene
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_pivot.add_child(model)
	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	AnimTweak.soften_walk(_anim)
	_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_stance_mod = AimStance.new()
		_skeleton.add_child(_stance_mod)
		_body = BodyStance.new()
		_body.set("forward", Vector3(0.0, 0.0, 1.0))
		_skeleton.add_child(_body)
		_react = SkeletonModifier3D.new()
		_react.set_script(load("res://scripts/player/body_react.gd"))
		_skeleton.add_child(_react)
		_clip_mod = ArmClip.new()
		_skeleton.add_child(_clip_mod)
		_follow_mod = WeaponFollow.new()   # последним: оружие по итоговой позе правой кисти
		_skeleton.add_child(_follow_mod)
	_borrow_player_idle(model)
	_play_idle()


## Берём анимации у игрока (stalker_character.glb): у манекена тот же риг, так что он стоит и двигается точно так же.
func _borrow_player_idle(model: Node) -> void:
	if _anim == null or not ResourceLoader.exists(PLAYER_MODEL_PATH):
		return
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var src_scene := load(PLAYER_MODEL_PATH) as PackedScene
	if sk == null or src_scene == null:
		return
	var src_root := src_scene.instantiate()
	var src_player := src_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# у живого игрока анимации уже дополнены и с запечённым хватом оружия — берём их
	var live := get_tree().get_first_node_in_group("player")
	if live != null and live.get("_anim") != null:
		src_player = live.get("_anim")
	if src_player != null:
		var base_path := String(_anim.get_node(_anim.root_node).get_path_to(sk))
		var lib: AnimationLibrary
		if _anim.has_animation_library(""):
			lib = _anim.get_animation_library("")
		else:
			lib = AnimationLibrary.new()
			_anim.add_animation_library("", lib)
		for an_name in src_player.get_animation_list():
			if String(an_name).begins_with("fp_"):
				continue
			var anim := src_player.get_animation(an_name).duplicate() as Animation
			var i := 0
			while i < anim.get_track_count():
				var tp := String(anim.track_get_path(i))
				var bone := tp.get_slice(":", 1) if ":" in tp else ""
				if bone == "" or sk.find_bone(bone) < 0:
					anim.remove_track(i)
					continue
				anim.track_set_path(i, NodePath(base_path + ":" + bone))
				i += 1
			if lib.has_animation(an_name):
				lib.remove_animation(an_name)
			lib.add_animation(an_name, anim)
	_apply_base_material(model, src_root)
	src_root.free()


## Лицо и кисти в glb брони — заглушка без текстуры; как и у игрока (SuitSkin), ставим материал модели игрока.
func _apply_base_material(model: Node, src_root: Node) -> void:
	var base_mat: Material = null
	for mi: Node in src_root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var sm := m.get_active_material(i)
			if sm != null and String(sm.resource_name).contains("f685e55a"):
				base_mat = sm
				break
		if base_mat != null:
			break
	if base_mat == null:
		return
	for mi2: Node in model.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi2 as MeshInstance3D
		if m2.mesh == null:
			continue
		for i in m2.mesh.get_surface_count():
			var s2 := m2.mesh.surface_get_material(i)
			if s2 != null and String(s2.resource_name).contains("f685e55a"):
				m2.set_surface_override_material(i, base_mat)


func _anim_name(base: String) -> String:
	if _anim.has_animation(base):
		return base
	if _anim.has_animation(base + "_loop"):
		return base + "_loop"
	return ""


func _play(base: String, speed: float = 1.0, blend: float = 0.25) -> void:
	if _anim == null:
		return
	var n := _anim_name(base)
	if n == "":
		n = _anim_name(idle_animation.trim_suffix("_loop"))
	if n == "":
		return
	if _anim.current_animation != n:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_anim.play(n, blend)
	_anim.speed_scale = speed


func _play_idle() -> void:
	_play("idle_rifle" if _gun != null else idle_animation.trim_suffix("_loop"))


## Ставит врага на землю: рельеф за пределами ровной площадки неровный.
func _snap_to_ground() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 40.0, global_position + Vector3.DOWN * 40.0, 1
	)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position.y = (hit["position"] as Vector3).y


# --- оружие -----------------------------------------------------------------

func _build_weapon() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if _skeleton == null or player == null:
		return
	var ctl := player.get_node_or_null("WeaponController")
	_weapon = load(WEAPON_RES) as Weapon
	if ctl == null or _weapon == null or not ResourceLoader.exists(_weapon.model_path):
		return
	_aim_tfs = ctl.get("aim_tfs")
	_ready_tfs = ctl.get("ready_tfs")
	_grips = ctl.get("grips")
	var pstance: Variant = player.get("_aim_stance")
	if pstance != null and _stance_mod != null:
		_stance_mod.set("deg", pstance.get("deg"))
	var attach := BoneAttachment3D.new()
	attach.name = "EnemyWeapon"
	_skeleton.add_child(attach)
	attach.bone_name = "Chest"
	_gun = (load(_weapon.model_path) as PackedScene).instantiate() as Node3D
	ctl.call("_polish_gun", _gun, _weapon.model_path)
	attach.add_child(_gun)
	_gun_base = _ready_tfs.get("rifle", WeaponCtl.TP_LOW["rifle"])
	_gun.transform = _gun_base
	_muzzle = Node3D.new()
	_muzzle.position = _weapon.muzzle_offset
	_gun.add_child(_muzzle)
	_flash_star = ShotFx.make_star(_muzzle)
	_flash_flames = ShotFx.make_flames(_muzzle)
	_flash_light = OmniLight3D.new()
	_flash_light.visible = false
	_muzzle.add_child(_flash_light)
	_shot_sound = AudioStreamPlayer3D.new()
	_shot_sound.stream = Fx.load_stream(_weapon.shot_sound_path, false)
	_shot_sound.volume_db = -8.0
	_shot_sound.unit_size = 14.0
	_shot_sound.max_polyphony = 4
	_muzzle.add_child(_shot_sound)
	_play_idle()


func _update_weapon(delta: float, running: bool) -> void:
	if _gun == null:
		return
	var goal: Transform3D = _ready_tfs.get("rifle", WeaponCtl.TP_LOW["rifle"])
	if running:
		goal = WeaponCtl.TP_RUN_TF["rifle"]
	else:
		goal = goal.interpolate_with(_aim_tfs.get("rifle", WeaponCtl.TP_AIM["rifle"]), smoothstep(0.0, 1.0, _aim_w))
	_gun_base = _gun_base.interpolate_with(goal, minf(delta * 10.0, 1.0))
	_gun.transform = _gun_base
	if _follow_mod != null and _grips.has("rifle"):
		var g: Array = _grips["rifle"]
		_follow_mod.set("model", _gun)
		_follow_mod.set("grip", g[0])
		_follow_mod.set("grip_l", (g[1] as Transform3D).interpolate_with(g[2], _aim_w))
		_follow_mod.set("base", _gun_base)
		_follow_mod.set("w", move_toward(float(_follow_mod.get("w")), 0.0 if running else 1.0, delta * 6.0))
	if _stance_mod != null:
		_stance_mod.set("w", _aim_w)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash_star.visible = false
			_flash_flames.visible = false
			_flash_light.visible = false


func _shoot(delta: float, player: CharacterBody3D, moving: bool) -> void:
	_fire_t -= delta
	if _gun == null or _fire_t > 0.0 or _aim_w < 0.85:
		return
	if _mag <= 0:
		return
	_mag -= 1
	var first := _burst_left <= 0
	if first:
		_burst_left = randi_range(2, 4)
	_fire_bullet(player, moving)
	_burst_left -= 1
	_fire_t = 0.11 if _burst_left > 0 else randf_range(1.0, 1.9)


func _fire_bullet(player: CharacterBody3D, moving: bool) -> void:
	var eye := _eye()
	var crouched := bool(player.call("is_crouching"))
	var aim_at := player.global_position + Vector3(0.0, 0.85 if crouched else 1.15, 0.0)
	var dir := (aim_at - eye).normalized()
	var right := dir.cross(Vector3.UP).normalized()
	var up := right.cross(dir)
	var cone := deg_to_rad(spread_deg + float(player.call("get_move_speed")) * 0.45 + (1.5 if moving else 0.0))
	var angle := randf() * TAU
	var radius := sqrt(randf()) * tan(cone)
	dir = (dir + right * cos(angle) * radius + up * sin(angle) * radius).normalized()
	var end := eye + dir * 90.0
	var query := PhysicsRayQueryParameters3D.create(eye, end, 1)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var world := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	if not hit.is_empty():
		end = hit["position"]
		if hit["collider"] == player:
			player.call("take_damage", damage)
		elif not (hit["collider"] as Object).has_method("apply_hit"):
			ShotFx.impact(world, hit["position"], hit["normal"])
	ShotFx.tracer(world, _muzzle.global_position, end)
	ShotFx.flash(_flash_star, _flash_flames, _flash_light, "rifle")
	_flash_light.light_energy *= 0.3   # свет вспышки не должен заливать всю фигуру
	_flash_light.omni_range = 4.0
	_flash_t = 0.055
	ShotFx.muzzle_burst(world, _muzzle, "rifle", self)
	if _shot_sound.stream != null:
		_shot_sound.play()
	if _react != null:
		_react.call("shake", 0.6)


func _eye() -> Vector3:
	var yaw := _pivot.rotation.y
	var right := Vector3(-cos(yaw), 0.0, sin(yaw))
	return global_position + Vector3(0.0, 1.62 - 0.45 * _crouch, 0.0) + right * 0.38 * _lean


# --- чувства ----------------------------------------------------------------

func _player_node() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("player") as CharacterBody3D


func _clear_line(from: Vector3, to: Vector3, player: Node) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["collider"] == player


func _sense(delta: float, player: CharacterBody3D) -> void:
	_sense_t -= delta
	if _sense_t > 0.0:
		return
	_sense_t = 0.12
	_sees = false
	if player == null or float(player.get("health")) <= 0.0:
		return
	var to := player.global_position - global_position
	var dist := to.length()
	var calm := state == State.GUARD or state == State.RETURN
	var crouched := bool(player.call("is_crouching"))
	var reach := sight_range * (0.65 if crouched else 1.0) * (1.0 if calm else 1.3)
	if dist > reach:
		return
	if calm and dist > 4.0:
		var fwd := Vector2(sin(_pivot.rotation.y), cos(_pivot.rotation.y))
		if rad_to_deg(absf(fwd.angle_to(Vector2(to.x, to.z)))) > sight_fov_deg * 0.5:
			return
	var eye := _eye()
	var head := 1.05 if crouched else 1.6
	_sees = _clear_line(eye, player.global_position + Vector3(0.0, head, 0.0), player) \
		or _clear_line(eye, player.global_position + Vector3(0.0, head * 0.65, 0.0), player)
	if not _sees:
		return
	_last_known = player.global_position
	_lost_t = 0.0
	if calm or state == State.SEARCH:
		_set_state(State.ALERT)
		_react_t = 0.75 if calm else 0.35
		get_tree().call_group("enemy", "ally_alert", global_position, _last_known)


## Выстрел игрока слышно в радиусе radius: идём проверить
func hear_noise(pos: Vector3, radius: float) -> void:
	if _dead or not ai_enabled or global_position.distance_to(pos) > radius:
		return
	if state == State.GUARD or state == State.RETURN or state == State.SEARCH:
		_last_known = pos
		_search_t = 0.0
		_set_state(State.SEARCH)


## Напарник рядом заметил игрока или ранен
func ally_alert(from: Vector3, target: Vector3) -> void:
	if global_position.distance_to(from) > 25.0 or global_position.distance_to(from) < 0.1:
		return
	hear_noise(target, INF)


func _set_state(next: State) -> void:
	if state == next:
		return
	state = next
	if next == State.ALERT:
		_fire_t = 0.1
		_burst_left = 0
	if next == State.COMBAT:
		tactic = Move.OPEN
		_tactic_t = randf_range(2.8, 3.8)
		_blind_t = 0.0
	if next != State.COMBAT:
		cover = {}
		_lean_goal = 0.0
		_crouch_goal = 0.0
	_path_to = Vector3.INF
	_update_label()


# --- поведение ----------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if _dead or not _ready_done or not ai_enabled:
		return
	var player := _player_node()
	_sense(delta, player)
	_idle_clock += delta
	var move := Vector3.ZERO
	var speed := 0.0
	var face := Vector3.ZERO
	var aim := false
	match state:
		State.GUARD:
			_patrol_t -= delta
			if _patrol_to != Vector3.INF:
				move = _follow_path(_patrol_to, delta)
				face = move
				speed = walk_speed * 0.85
				if move == Vector3.ZERO or _patrol_t < -12.0:
					_patrol_to = Vector3.INF
					_patrol_t = randf_range(5.0, 11.0)
			else:
				# стоит и лениво осматривается, изредка проходит по округе
				var scan := _home_yaw + sin(_idle_clock * 0.23) * 0.5 + sin(_idle_clock * 0.61) * 0.2
				face = Vector3(sin(scan), 0.0, cos(scan))
				if _patrol_t <= 0.0:
					var a := randf() * TAU
					var to := _home + Vector3(sin(a), 0.0, cos(a)) * randf_range(2.0, 6.0)
					_patrol_to = to if randf() < 0.7 and Tactics.walkable(to) else _home
					_patrol_t = 0.0
					_path_to = Vector3.INF
		State.ALERT:
			aim = true
			face = _last_known - global_position
			_react_t -= delta
			if _react_t <= 0.0:
				_set_state(State.COMBAT)
		State.COMBAT:
			aim = true
			face = _last_known - global_position
			var dist := Vector2(face.x, face.z).length()
			_tactic_t -= delta
			var player_dead := player == null or float(player.get("health")) <= 0.0
			var res := _combat(delta, player, dist, face)
			move = res[0]
			speed = res[1]
			aim = res[2]
			if res[3]:
				face = move
			if _sees:
				_blind_t = 0.0
			elif tactic == Move.OPEN or tactic == Move.PEEK:
				_blind_t += delta
			if player_dead or _blind_t > 1.6:
				_search_t = 0.0
				_set_state(State.SEARCH)
		State.SEARCH:
			var to := _last_known - global_position
			to.y = 0.0
			_search_t += delta
			if to.length() > 2.0 and _search_t < 20.0:
				move = _follow_path(_last_known, delta)
				face = move
				speed = run_speed if to.length() > 12.0 else walk_speed
				aim = to.length() <= 12.0
				_crouch_goal = 0.0
				if move == Vector3.ZERO:
					_search_t = 20.0
			else:
				var a := _idle_clock * 1.1
				face = Vector3(sin(a), 0.0, cos(a))
				aim = true
				_crouch_goal = 1.0 if fmod(_search_t, 6.0) > 3.5 else 0.0
				if _search_t > 26.0 or (to.length() <= 2.0 and _search_t > 7.0):
					_set_state(State.RETURN)
		State.RETURN:
			var back := _home - global_position
			back.y = 0.0
			if back.length() < 0.6:
				_set_state(State.GUARD)
				_patrol_t = randf_range(6.0, 10.0)
				_patrol_to = Vector3.INF
			else:
				move = _follow_path(_home, delta)
				face = move
				speed = walk_speed

	move.y = 0.0
	var dir := _steer(move.normalized()) if speed > 0.0 and move.length() > 0.01 else Vector3.ZERO
	# в приседе и в наклоне быстро не ходят
	speed *= 1.0 - 0.4 * _crouch
	velocity.x = move_toward(velocity.x, dir.x * speed, delta * 7.0)
	velocity.z = move_toward(velocity.z, dir.z * speed, delta * 7.0)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity += get_gravity() * delta
	move_and_slide()

	_aim_w = move_toward(_aim_w, 1.0 if aim else 0.0, delta * 4.0)
	_turn(delta, face, aim)
	_animate(delta)


## Бой: [куда идти, скорость, целиться, бежать лицом по ходу движения]
func _combat(delta: float, player: CharacterBody3D, dist: float, face: Vector3) -> Array:
	var move := Vector3.ZERO
	var speed := 0.0
	var aim := true
	var turn_away := false
	_lean_goal = 0.0
	match tactic:
		Move.OPEN:
			if dist > 30.0:
				move = _follow_path(_last_known, delta)
				speed = run_speed
				aim = false
				turn_away = true
				_crouch_goal = 0.0
			elif dist > 22.0:
				move = _follow_path(_last_known, delta)
				speed = walk_speed
				_crouch_goal = 0.0
			elif dist < 5.0:
				move = -face
				speed = walk_speed
				_crouch_goal = 0.0
			else:
				_strafe_t -= delta
				if _strafe_t <= 0.0:
					_strafe = 0.0 if _strafe != 0.0 else (1.0 if randf() < 0.5 else -1.0)
					_strafe_t = randf_range(0.7, 1.3) if _strafe != 0.0 else randf_range(1.4, 2.8)
					# стоя на месте на средней дистанции часто садится на колено
					_crouch_goal = 1.0 if _strafe == 0.0 and dist > 10.0 and randf() < 0.55 else 0.0
				if _strafe != 0.0:
					move = Vector3(face.z, 0.0, -face.x) * _strafe
					speed = walk_speed
			if _tactic_t <= 0.0:
				if _take_cover():
					tactic = Move.TO_COVER
					_tactic_t = 9.0
				else:
					_tactic_t = randf_range(2.0, 3.5)
		Move.TO_COVER:
			var hide: Vector3 = cover["hide"]
			move = _follow_path(hide, delta)
			var left := Vector2(hide.x - global_position.x, hide.z - global_position.z).length()
			_crouch_goal = 0.0
			if left > 3.5:
				speed = run_speed
				aim = false
				turn_away = true
			else:
				speed = walk_speed
			if move == Vector3.ZERO or left < 0.3:
				tactic = Move.HIDE
				_tactic_t = randf_range(0.7, 1.8)
				_crouch_goal = 1.0 if cover["low"] or randf() < 0.35 else 0.0
			elif _tactic_t <= 0.0 or _stuck_t > 1.2:
				tactic = Move.OPEN
				_tactic_t = randf_range(1.0, 2.0)
		Move.HIDE:
			var hide: Vector3 = cover["hide"]
			if Vector2(hide.x - global_position.x, hide.z - global_position.z).length() > 0.15:
				move = hide - global_position
				speed = walk_speed
			aim = false
			if _mag <= 0:
				# перезарядка за укрытием
				_mag = MAG
				_tactic_t = maxf(_tactic_t, 2.4)
				_crouch_goal = 1.0
			if dist < 6.0:
				tactic = Move.OPEN
				_tactic_t = 2.0
			elif _tactic_t <= 0.0:
				tactic = Move.PEEK
				_tactic_t = randf_range(1.8, 3.0)
				_blind_t = 0.0
				if cover["low"]:
					_crouch_goal = 0.0
		Move.PEEK:
			var peek: Vector3 = cover["peek"]
			_lean_goal = float(cover["side"])
			if not cover["low"] and _tactic_t > 0.0 and _crouch > 0.5 and randf() < delta:
				_crouch_goal = 0.0
			if Vector2(peek.x - global_position.x, peek.z - global_position.z).length() > 0.12:
				move = peek - global_position
				speed = walk_speed
			if _tactic_t <= 0.0:
				_peeks += 1
				if _peeks >= randi_range(2, 4) and _take_cover():
					tactic = Move.TO_COVER
					_tactic_t = 9.0
				else:
					tactic = Move.HIDE
					_tactic_t = randf_range(0.9, 2.2)
					_crouch_goal = 1.0 if cover["low"] or randf() < 0.35 else 0.0
	if aim and _sees and player != null:
		_shoot(delta, player, speed > 0.0)
	elif tactic == Move.OPEN and _mag <= 0:
		_tactic_t = 0.0
		_mag = MAG
		_fire_t = 2.2
	return [move, speed, aim, turn_away and move != Vector3.ZERO]


## Выбрать новое укрытие (не то же самое и не занятое напарником).
func _take_cover() -> bool:
	var taken: Array[Vector3] = []
	var skip: Array[RID] = []
	for e: Node in get_tree().get_nodes_in_group("enemy"):
		var body := e as CharacterBody3D
		if body == null:
			continue
		skip.append(body.get_rid())
		if body.is_in_group("mutant"):
			continue
		if body != self:
			var other: Dictionary = body.get("cover")
			taken.append(other["hide"] if not other.is_empty() else body.global_position)
	var player := _player_node()
	if player != null:
		skip.append(player.get_rid())
	var found := Tactics.find_cover(self, _last_known, taken, cover.get("hide", Vector3.INF), skip)
	_peeks = 0
	if found.is_empty():
		return false
	cover = found
	_path_to = Vector3.INF
	return true


## Направление к следующей точке пути; ноль — пришли.
func _follow_path(to: Vector3, delta: float) -> Vector3:
	if _path_to == Vector3.INF or Vector2(to.x - _path_to.x, to.z - _path_to.z).length() > 1.0 or _stuck_t > 0.8:
		_path = Tactics.path(global_position, to)
		_path_to = to
		_stuck_t = 0.0
	while not _path.is_empty():
		var next := _path[0] - global_position
		next.y = 0.0
		if next.length() > (0.25 if _path.size() == 1 else 0.6):
			var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
			_stuck_t = _stuck_t + delta if real < 0.25 else 0.0
			return next.normalized()
		_path.remove_at(0)
	_stuck_t = 0.0
	return Vector3.ZERO


## Поза и анимация по фактической скорости: шаг вбок разворачивает ноги, назад — проигрывается наоборот.
func _animate(delta: float) -> void:
	var vel := Vector2(velocity.x, velocity.z)
	var ground := vel.length()
	var running := ground > 2.2
	var want_twist := 0.0
	var backwards := false
	if ground > 0.25 and not running:
		var rel := angle_difference(_pivot.rotation.y, atan2(velocity.x, velocity.z))
		if absf(rel) > deg_to_rad(110.0):
			backwards = true
			rel -= signf(rel) * PI
		want_twist = clampf(rel, -1.2, 1.2)
	_twist = lerp_angle(_twist, want_twist, minf(delta * 8.0, 1.0))
	_crouch = move_toward(_crouch, 0.0 if running else _crouch_goal, delta * 3.0)
	_lean = lerpf(_lean, _lean_goal, minf(delta * 6.0, 1.0))
	if _body != null:
		_body.set("twist", _twist)
		_body.set("crouch", _crouch)
		_body.set("lean", _lean)
		_body.set("aim", _aim_w)
		_body.set("stagger", 1.0 - clampf(ground / 0.5, 0.0, 1.0))
	if running:
		_play("run_rifle", ground / 1.937 * 0.82)
	elif ground > 0.25:
		_play("aim_walk_rifle" if _aim_w > 0.5 else "walk_rifle", ground / 0.7333 * (-1.0 if backwards else 1.0))
	else:
		_play("aim_idle_rifle" if _aim_w > 0.5 else "idle_rifle", 1.0)
	_update_weapon(delta, running)


func _turn(delta: float, face: Vector3, aim: bool) -> void:
	if Vector2(face.x, face.z).length() < 0.01:
		return
	var want := atan2(face.x, face.z)
	if aim and _gun != null and _aim_w > 0.9 and absf(_lean) < 0.2 and _crouch < 0.2:
		var fwd := -_gun.global_transform.basis.z
		var err := angle_difference(atan2(fwd.x, fwd.z), want)
		if absf(err) < 1.0:
			_aim_off = clampf(_aim_off + err * delta * 4.0, -0.8, 0.8)
	var goal := want + (_aim_off if aim else 0.0)
	# поворот с ограниченной скоростью: без мгновенных разворотов
	var step := angle_difference(_pivot.rotation.y, goal) * minf(delta * 7.0, 1.0)
	_pivot.rotation.y += clampf(step, -delta * 6.0, delta * 6.0)


## Обход препятствий: если прямо занято, пробуем направления по сторонам
func _steer(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.7, 0.0)
	var player := _player_node()
	for a: float in [0.0, 40.0, -40.0, 80.0, -80.0, 125.0, -125.0]:
		var d := dir.rotated(Vector3.UP, deg_to_rad(a * _avoid_side))
		var query := PhysicsRayQueryParameters3D.create(from, from + d * 1.4, 1)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit["collider"] == player or (hit["normal"] as Vector3).y > 0.6:
			return d
		if a == 0.0 and is_on_wall():
			_avoid_side = -_avoid_side
	return Vector3.ZERO


# --- урон и смерть ------------------------------------------------------------

## Кровь и лёгкая отдача тела при попадании.
func _hit_effects(point: Vector3, normal: Vector3, dealt: float, head: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	var dir := (point - cam.global_position).normalized() if cam != null else -normal
	_last_dir = dir
	BloodFx.hit(self, point, normal, dir, dealt, head)
	# Иногда попадание откидывает торс и руки назад (ноги стоят на месте)
	var now := Time.get_ticks_msec() / 1000.0
	if health > 0.0 and _react != null and now - _react_gap > 0.45 and randf() < (0.7 if head else 0.4):
		_react_gap = now
		_react.call("flinch", 0.9 if head else 0.6)


## Вызывается оружием. Возвращает true, если враг убит этим выстрелом.
func apply_hit(damage: float, point: Vector3, normal: Vector3) -> bool:
	if _dead:
		return false
	var head := to_local(point).y >= HEAD_HEIGHT - 0.4 * _crouch
	var dealt := damage * (2.0 if head else 1.0)
	health = maxf(health - dealt, 0.0)
	_last_hit = point
	_hit_effects(point, normal, dealt, head)
	_update_label()
	_show_damage(point, dealt, head)
	if _hit_sound.stream != null:
		_hit_sound.play()
	if health <= 0.0:
		_die()
		return true
	# раненый знает, откуда стреляли, и поднимает тревогу у напарников
	var player := _player_node()
	if ai_enabled and player != null:
		_last_known = player.global_position
		_lost_t = 0.0
		if state != State.ALERT and state != State.COMBAT:
			_set_state(State.ALERT)
			_react_t = 0.4
		get_tree().call_group("enemy", "ally_alert", global_position, _last_known)
		if state == State.COMBAT:
			if tactic == Move.PEEK:
				tactic = Move.HIDE
				_tactic_t = randf_range(1.6, 3.0)
				_crouch_goal = 1.0
			elif tactic == Move.OPEN:
				_tactic_t = minf(_tactic_t, 0.3)
	return false


func _die() -> void:
	_dead = true
	BloodFx.death(self, _last_hit)
	_shape.set_deferred("disabled", true)
	collision_layer = 0
	velocity = Vector3.ZERO
	if _stagger_tween != null and _stagger_tween.is_valid():
		_stagger_tween.kill()
	_pivot.rotation.x = 0.0
	if _anim != null:
		_anim.stop()
	_drop_gun()
	for m: SkeletonModifier3D in [_stance_mod, _body, _clip_mod, _follow_mod]:
		if m != null:
			m.active = false
	if _skeleton != null:
		Ragdoll.start(_skeleton, _last_hit, _last_dir * 5.0)
	_update_label()
	get_tree().create_timer(respawn_time).timeout.connect(_revive)


## Автомат выпадает из рук и лежит рядом с телом до возрождения
func _drop_gun() -> void:
	if _gun == null:
		return
	_dropped = RigidBody3D.new()
	_dropped.collision_layer = 0
	_dropped.collision_mask = 1
	_dropped.mass = 3.5
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.06, 0.14, 0.8)
	shape.shape = box
	_dropped.add_child(shape)
	var copy := (load(_weapon.model_path) as PackedScene).instantiate() as Node3D
	_dropped.add_child(copy)
	get_tree().current_scene.add_child(_dropped)
	_dropped.global_transform = _gun.global_transform.orthonormalized()
	_dropped.linear_velocity = _last_dir * 1.2 + Vector3.UP * 0.6
	_gun.visible = false
	_flash_star.visible = false
	_flash_flames.visible = false
	_flash_light.visible = false


func _revive() -> void:
	if not _dead:
		return
	if _skeleton != null:
		Ragdoll.stop(_skeleton)
	if is_instance_valid(_dropped):
		_dropped.queue_free()
	for m: SkeletonModifier3D in [_stance_mod, _body, _clip_mod, _follow_mod]:
		if m != null:
			m.active = true
	if _gun != null:
		_gun.visible = true
	health = max_health
	_dead = false
	_shape.set_deferred("disabled", false)
	collision_layer = 1
	_return_to_post()
	_play_idle()
	_update_label()


func _return_to_post() -> void:
	tactic = Move.OPEN
	cover = {}
	_crouch = 0.0
	_crouch_goal = 0.0
	_lean = 0.0
	_lean_goal = 0.0
	_twist = 0.0
	_mag = MAG
	_path_to = Vector3.INF
	_patrol_to = Vector3.INF
	_patrol_t = randf_range(8.0, 14.0)
	global_position = _home
	velocity = Vector3.ZERO
	_pivot.rotation.y = _home_yaw
	state = State.GUARD
	_sees = false
	_aim_w = 0.0


## После гибели игрока все возвращаются на посты (убитые встают)
func reset_ai() -> void:
	if not _ready_done:
		return
	if _dead:
		_revive()
		return
	_return_to_post()
	health = max_health
	_update_label()


func _show_damage(point: Vector3, amount: float, head: bool) -> void:
	var label := Label3D.new()
	label.text = ("В ГОЛОВУ! -%d" if head else "-%d") % roundi(amount)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.004
	UiStyle.style_label3d(label, 52 if head else 40, UiStyle.AMBER if head else UiStyle.BONE)
	get_tree().current_scene.add_child(label)
	label.global_position = point + Vector3(0.0, 0.15, 0.0)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", point.y + 0.9, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


func _build_label() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.004
	UiStyle.style_label3d(_label, 30, UiStyle.BONE)
	_label.position = Vector3(0.0, 2.15, 0.0)
	add_child(_label)
	_update_label()


func _update_label() -> void:
	if _label == null:
		return
	var mark := "  !" if state == State.ALERT or state == State.COMBAT else ("  ?" if state == State.SEARCH else "")
	_label.text = "ЭГРЕГОР  %d / %d%s" % [roundi(health), roundi(max_health), mark]
	_label.visible = not _dead
