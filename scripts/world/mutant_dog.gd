extends CharacterBody3D
## Пёс-загонщик. Стая заходит с флангов, облаивает и кусает так, чтобы выгнать игрока
## из укрытия к краю аномалии или на открытую дорогу: сами встают с противоположной стороны.

const Tactics := preload("res://scripts/world/enemy_tactics.gd")
const Layout := preload("res://scripts/world/zone_layout.gd")
const UiStyle := preload("res://scripts/ui/ui_style.gd")
const MODEL := "res://assets/mutant_dog.glb"
const PICKUP := "res://scenes/items/item_pickup.tscn"
const SOUND := "res://assets/audio/dog_%s.wav"
## на сколько метров в секунду рассчитаны анимации
const WALK_PACE := 0.77
const RUN_PACE := 2.95
## по кругу вокруг игрока: первый гонит, остальные заходят с боков
const SLOTS: Array[float] = [0.0, 78.0, -78.0, 140.0, -140.0]

enum State { IDLE, ALERT, HUNT, SEARCH, RETURN }
enum Act { MOVE, CHARGE, BITE, RETREAT }

@export var max_health: float = 70.0
@export var damage: float = 9.0
@export var walk_speed: float = 1.2
@export var run_speed: float = 4.6
@export var sight_range: float = 28.0
@export var respawn_time: float = 90.0
@export var ai_enabled: bool = true
## шанс выпадения трофеев
@export var tail_chance: float = 0.3
@export var fang_chance: float = 0.35

## кто из стаи сейчас имеет право броситься
static var _next_attack := 0.0
static var _attacker := 0

var health := 0.0
var state: int = State.IDLE
var act: int = Act.MOVE
var push_target := Vector3.ZERO
var _dead := false
var _ready_done := false
var _home := Vector3.ZERO
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _shapes: Array[CollisionShape3D] = []
var _label: Label3D
var _voice: AudioStreamPlayer3D
var _last_known := Vector3.ZERO
var _sense_t := 0.0
var _lost_t := 0.0
var _state_t := 0.0
var _act_t := 0.0
var _bark_t := 0.0
var _wander_t := 3.0
var _wander_to := Vector3.INF
var _one_shot := 0.0
var _bitten := false
var _camp_t := 0.0
var _player_was := Vector3.ZERO
var _path := PackedVector3Array()
var _path_to := Vector3.INF


func _ready() -> void:
	add_to_group("target_dummy")
	add_to_group("enemy")
	add_to_group("mutant")
	health = max_health
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(52.0)
	_build_body()
	_build_model()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 30.0, global_position + Vector3.DOWN * 30.0, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position.y = (hit["position"] as Vector3).y
	_home = global_position
	rotation.y = randf() * TAU
	Tactics.build(self)
	_wander_t = randf_range(1.0, 6.0)
	_ready_done = true


func _build_body() -> void:
	# туловище лежачей капсулой и отдельно голова: попадания по форме пса
	var body := CapsuleShape3D.new()
	body.radius = 0.25
	body.height = 1.15
	var trunk := CollisionShape3D.new()
	trunk.shape = body
	trunk.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, 0.47, -0.02))
	add_child(trunk)
	var ball := SphereShape3D.new()
	ball.radius = 0.17
	var head := CollisionShape3D.new()
	head.shape = ball
	head.position = Vector3(0.0, 0.54, 0.68)
	add_child(head)
	_shapes = [trunk, head]
	_label = Label3D.new()
	_label.position = Vector3(0.0, 1.15, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_label)
	UiStyle.style_label3d(_label, 36, UiStyle.BONE)
	_update_label()
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 9.0
	_voice.max_distance = 60.0
	_voice.position = Vector3(0.0, 0.6, 0.6)
	add_child(_voice)


func _build_model() -> void:
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	for node: Node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	for n: String in ["idle", "walk", "run"]:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_play("idle")
	_anim.seek(randf() * 2.0, true)


func _play(anim_name: String, speed: float = 1.0, blend: float = 0.18) -> void:
	if _anim.current_animation != anim_name:
		_anim.play(anim_name, blend)
	_anim.speed_scale = speed


## Разовая анимация поверх движения
func _once(anim_name: String, speed: float = 1.0) -> void:
	_anim.stop()
	_anim.play(anim_name, 0.1)
	_anim.speed_scale = speed
	_one_shot = _anim.get_animation(anim_name).length / speed


func _say(sound: String, pitch: float = 1.0) -> void:
	var stream := Fx.load_stream(SOUND % sound, false)
	if stream == null:
		return
	_voice.stream = stream
	_voice.pitch_scale = pitch * randf_range(0.9, 1.12)
	_voice.play()


func _player() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("player") as CharacterBody3D


func _pack() -> Array:
	var out := get_tree().get_nodes_in_group("mutant").filter(func(n: Node) -> bool:
		return not bool(n.get("_dead")) and int(n.get("state")) == State.HUNT)
	out.sort_custom(func(a: Node, b: Node) -> bool: return a.get_instance_id() < b.get_instance_id())
	return out


# --- чувства ------------------------------------------------------------------
func _sense(delta: float, player: CharacterBody3D) -> void:
	_sense_t -= delta
	if _sense_t > 0.0:
		return
	_sense_t = 0.15
	if player == null or float(player.get("health")) <= 0.0:
		return
	var dist := global_position.distance_to(player.global_position)
	var crouched := bool(player.call("is_crouching"))
	# чуют вблизи даже за стеной; дальше нужен взгляд
	var found := dist < (5.0 if crouched else 10.0) or (state == State.HUNT and dist < 20.0)
	if not found and dist < sight_range * (0.6 if crouched else 1.0) * (1.3 if state == State.HUNT else 1.0):
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.7, player.global_position + Vector3.UP * (0.8 if crouched else 1.3), 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		found = hit.is_empty() or hit["collider"] == player or (hit["collider"] as Node).is_in_group("mutant")
	if found:
		_last_known = player.global_position
		_lost_t = 0.0
		if state != State.HUNT and state != State.ALERT:
			_alert()
			get_tree().call_group("mutant", "pack_alert", global_position, _last_known)


func _alert() -> void:
	state = State.ALERT
	_state_t = randf_range(0.7, 1.3)
	act = Act.MOVE
	_once("bark")
	_say("bark")
	_update_label()


## Один из стаи заметил цель: остальные подхватывают
func pack_alert(from: Vector3, target: Vector3) -> void:
	if _dead or not _ready_done or global_position.distance_to(from) > 30.0:
		return
	_last_known = target
	_lost_t = 0.0
	if state == State.IDLE or state == State.RETURN or state == State.SEARCH:
		_alert()


## Выстрел слышно: бегут проверить
func hear_noise(pos: Vector3, radius: float) -> void:
	if _dead or not ai_enabled or not _ready_done or global_position.distance_to(pos) > radius * 1.2:
		return
	if state == State.IDLE or state == State.RETURN or state == State.SEARCH:
		_last_known = pos
		state = State.SEARCH
		_state_t = 9.0
		_update_label()


## Тревоги людей пса не касаются
func ally_alert(_from: Vector3, _target: Vector3) -> void:
	pass


# --- куда гнать ---------------------------------------------------------------
## Ближайшая аномалия, а если их рядом нет — дорога.
func _pick_push_target(player: CharacterBody3D) -> Vector3:
	var p := player.global_position
	var best := Vector3.INF
	var best_d := 16.0
	for a: Node3D in get_tree().get_nodes_in_group("anomaly"):
		var d := Vector2(a.global_position.x - p.x, a.global_position.z - p.z).length()
		if d < best_d:
			best_d = d
			best = a.global_position
	if best != Vector3.INF:
		return best
	var road := Layout.road_nearest(Vector2(p.x, p.z))
	if road.distance_to(Vector2(p.x, p.z)) > 2.0:
		return Vector3(road.x, p.y, road.y)
	# уже на дороге: гонят дальше от того места, откуда пришла стая
	var away := p - _home
	away.y = 0.0
	return p + away.normalized() * 6.0


## Отодвигает точку из аномалии: сами псы туда не лезут.
func _safe(point: Vector3) -> Vector3:
	for a: Node3D in get_tree().get_nodes_in_group("anomaly"):
		var d := Vector3(point.x - a.global_position.x, 0.0, point.z - a.global_position.z)
		var keep := float(a.get("radius")) + 0.9
		if d.length() < keep:
			var out := d.normalized() if d.length() > 0.05 else Vector3.RIGHT
			point = Vector3(a.global_position.x, point.y, a.global_position.z) + out * keep
	return point


func _direction_to(goal: Vector3) -> Vector3:
	var flat := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	if flat.length() < 0.25:
		return Vector3.ZERO
	var dir: Vector3
	if Tactics.segment_clear(global_position, goal):
		dir = flat.normalized()
		_path_to = Vector3.INF
	else:
		if _path_to == Vector3.INF or goal.distance_to(_path_to) > 1.5 or _path.is_empty():
			_path = Tactics.path(global_position, goal)
			_path_to = goal
		while _path.size() > 1 and Vector2(_path[0].x - global_position.x, _path[0].z - global_position.z).length() < 0.6:
			_path.remove_at(0)
		var next := _path[0] - global_position
		next.y = 0.0
		dir = next.normalized()
	# перед аномалией отворачивает в сторону
	for turn: float in [0.0, 50.0, -50.0, 100.0, -100.0]:
		var d := dir.rotated(Vector3.UP, deg_to_rad(turn))
		var ahead := global_position + d * 1.1
		if _safe(ahead).distance_to(ahead) < 0.05:
			return d
	return Vector3.ZERO


# --- поведение ----------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if _dead or not _ready_done or not ai_enabled:
		return
	var player := _player()
	_sense(delta, player)
	_one_shot -= delta
	_bark_t -= delta
	var goal := global_position
	var speed := 0.0
	var face := Vector3.ZERO
	match state:
		State.IDLE:
			_wander_t -= delta
			if _wander_to != Vector3.INF:
				goal = _wander_to
				speed = walk_speed
				if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.4 or _wander_t < -8.0:
					_wander_to = Vector3.INF
					_wander_t = randf_range(3.0, 9.0)
			elif _wander_t <= 0.0:
				var a := randf() * TAU
				_wander_to = _safe(_home + Vector3(sin(a), 0.0, cos(a)) * randf_range(2.0, 6.0))
				_wander_t = 0.0
		State.ALERT:
			_state_t -= delta
			face = _last_known - global_position
			if _state_t <= 0.0:
				state = State.HUNT
				_next_attack = maxf(_next_attack, Time.get_ticks_msec() / 1000.0 + 2.0)
				_update_label()
		State.HUNT:
			if player == null or float(player.get("health")) <= 0.0:
				state = State.RETURN
				_update_label()
			else:
				var res := _hunt(delta, player)
				goal = res[0]
				speed = res[1]
				face = res[2]
		State.SEARCH:
			_state_t -= delta
			goal = _last_known
			speed = run_speed * 0.8
			if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 2.0:
				speed = 0.0
				face = Vector3(sin(_state_t * 1.7), 0.0, cos(_state_t * 1.7))
			if _state_t <= 0.0:
				state = State.RETURN
				_update_label()
		State.RETURN:
			goal = _home
			speed = walk_speed * 1.6
			if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 1.2:
				state = State.IDLE
				_wander_t = randf_range(2.0, 6.0)
				_wander_to = Vector3.INF
				_update_label()

	var dir := _direction_to(goal) if speed > 0.0 else Vector3.ZERO
	# не сбиваются в кучу
	var apart := Vector3.ZERO
	for other: Node3D in get_tree().get_nodes_in_group("mutant"):
		if other != self and not bool(other.get("_dead")):
			var d := global_position - other.global_position
			d.y = 0.0
			if d.length() < 1.2 and d.length() > 0.01:
				apart += d.normalized() * (1.2 - d.length())
	var want := dir * speed + apart * 2.5
	velocity.x = move_toward(velocity.x, want.x, delta * 14.0)
	velocity.z = move_toward(velocity.z, want.z, delta * 14.0)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity += get_gravity() * delta
	move_and_slide()

	if face.length() < 0.05 and dir != Vector3.ZERO:
		face = dir
	face.y = 0.0
	if face.length() > 0.05:
		var turn := angle_difference(rotation.y, atan2(face.x, face.z))
		rotation.y += clampf(turn * minf(delta * 10.0, 1.0), -delta * 7.0, delta * 7.0)
	if _one_shot <= 0.0:
		var ground := Vector2(velocity.x, velocity.z).length()
		if ground > 2.0:
			_play("run", ground / RUN_PACE)
		elif ground > 0.15:
			_play("walk", clampf(ground / WALK_PACE, 0.5, 2.2))
		else:
			_play("idle")


## Охота: [куда, скорость, куда смотреть]
func _hunt(delta: float, player: CharacterBody3D) -> Array:
	var pp := player.global_position
	var to := pp - global_position
	to.y = 0.0
	var dist := to.length()
	_lost_t += delta
	if _lost_t > 7.0 or dist > 45.0:
		state = State.SEARCH
		_state_t = 8.0
		_update_label()
		return [global_position, 0.0, Vector3.ZERO]
	push_target = _pick_push_target(player)
	var away := push_target - pp           # куда гнать
	away.y = 0.0
	away = away.normalized()
	# засел на месте: стая сжимает кольцо и бросается чаще
	if pp.distance_to(_player_was) > 1.5:
		_player_was = pp
		_camp_t = 0.0
	_camp_t += delta
	var pressing := _camp_t > 4.0
	var pack := _pack()
	var slot := maxi(pack.find(self), 0)
	var now := Time.get_ticks_msec() / 1000.0
	if act == Act.MOVE and now >= _next_attack and dist < 11.0 and not pack.is_empty():
		# чаще бросается тот, кто стоит позади игрока относительно цели
		var pick: Node = pack[0] if randf() < 0.65 else pack[randi() % pack.size()]
		if pick == self:
			act = Act.CHARGE
			_act_t = 3.0
			_attacker = get_instance_id()
			_next_attack = now + (1.8 if pressing else 3.2) + randf()
			_say("growl", 1.15)
	_act_t -= delta
	match act:
		Act.CHARGE:
			if dist < 1.55:
				act = Act.BITE
				_act_t = 0.75
				_bitten = false
				_once("bite", 1.15)
				_say("bite")
			elif _act_t <= 0.0:
				act = Act.MOVE
			return [pp, run_speed, to]
		Act.BITE:
			# челюсти смыкаются примерно на середине броска
			if not _bitten and _act_t < 0.34:
				_bitten = true
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				if dist < 1.9 and fwd.dot(to.normalized()) > 0.4:
					player.call("take_damage", damage)
					player.call("push", (away * 0.8 + to.normalized() * 0.2) * 4.5)
			if _act_t <= 0.0:
				act = Act.RETREAT
				_act_t = randf_range(0.8, 1.4)
			return [pp, 1.6 if dist > 1.3 else 0.0, to]
		Act.RETREAT:
			if _act_t <= 0.0:
				act = Act.MOVE
			return [_safe(global_position - to.normalized() * 3.0), run_speed * 0.75, to]
	# место в кольце: с противоположной от цели стороны
	var ring := 3.6 if pressing else 5.6
	var spot := _safe(pp + (-away).rotated(Vector3.UP, deg_to_rad(SLOTS[slot % SLOTS.size()])) * ring)
	var gap := Vector2(spot.x - global_position.x, spot.z - global_position.z).length()
	# не бежать сквозь игрока на свой фланг: обходить по дуге
	var side_angle := (-to).signed_angle_to(spot - pp, Vector3.UP)
	if absf(side_angle) > deg_to_rad(50.0) and dist < 12.0:
		spot = _safe(pp + (-to).normalized().rotated(Vector3.UP, signf(side_angle) * deg_to_rad(45.0)) * maxf(ring, 4.5))
		gap = 5.0
	if gap < 0.7:
		if _bark_t <= 0.0 and _one_shot <= 0.0:
			_bark_t = randf_range(1.6, 3.4) * (0.7 if pressing else 1.0)
			_once("bark")
			_say("bark")
		return [global_position, 0.0, to]
	var fast := gap > 2.0
	return [spot, run_speed if fast else walk_speed * 1.5, Vector3.ZERO if fast else to]


# --- урон и смерть ------------------------------------------------------------
func apply_hit(amount: float, point: Vector3, normal: Vector3) -> bool:
	if _dead:
		return false
	var head := to_local(point).z > 0.5
	var dealt := amount * (2.0 if head else 1.0)
	health = maxf(health - dealt, 0.0)
	var cam := get_viewport().get_camera_3d()
	var dir := (point - cam.global_position).normalized() if cam != null else -normal
	BloodFx.hit(self, point, normal, dir, dealt, head)
	_show_damage(point, dealt, head)
	_update_label()
	if health <= 0.0:
		_die(point)
		return true
	if act != Act.BITE:
		_once("hit", 1.1)
	_say("yelp")
	var player := _player()
	if ai_enabled and player != null:
		_last_known = player.global_position
		_lost_t = 0.0
		if state != State.HUNT and state != State.ALERT:
			_alert()
		get_tree().call_group("mutant", "pack_alert", global_position, _last_known)
	return false


func _show_damage(point: Vector3, dealt: float, head: bool) -> void:
	var num := Label3D.new()
	num.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	get_tree().current_scene.add_child(num)
	num.global_position = point + Vector3.UP * 0.15
	UiStyle.style_label3d(num, 40, UiStyle.AMBER if head else UiStyle.BONE)
	num.text = str(roundi(dealt))
	var tween := num.create_tween().set_parallel()
	tween.tween_property(num, "global_position", num.global_position + Vector3.UP * 0.6, 0.7)
	tween.tween_property(num, "modulate:a", 0.0, 0.7)
	tween.chain().tween_callback(num.queue_free)


func _die(point: Vector3) -> void:
	_dead = true
	velocity = Vector3.ZERO
	for s in _shapes:
		s.set_deferred("disabled", true)
	collision_layer = 0
	BloodFx.death(self, point)
	_once("death")
	_say("death")
	_update_label()
	_drop_loot()
	get_tree().create_timer(respawn_time).timeout.connect(_revive)


## Трофеи: каждый со своим шансом
func _drop_loot() -> void:
	var right := global_transform.basis.x
	for entry: Array in [["trophy_dog_tail", tail_chance, 0.6], ["trophy_dog_fang", fang_chance, -0.6]]:
		if randf() >= float(entry[1]):
			continue
		var pickup := (load(PICKUP) as PackedScene).instantiate() as Node3D
		pickup.set("item", load("res://resources/items/%s.tres" % entry[0]))
		pickup.set("amount", 1)
		pickup.add_to_group("mutant_loot")
		get_tree().current_scene.add_child(pickup)
		var at := global_position + right * float(entry[2])
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 3.0, 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		pickup.global_position = hit["position"] if not hit.is_empty() else at


func _revive() -> void:
	if not _dead:
		return
	_dead = false
	for s in _shapes:
		s.set_deferred("disabled", false)
	collision_layer = 1
	_reset()


## После гибели игрока стая возвращается к логову
func reset_ai() -> void:
	if not _ready_done:
		return
	if _dead:
		_revive()
	else:
		_reset()


func _reset() -> void:
	global_position = _home
	velocity = Vector3.ZERO
	health = max_health
	state = State.IDLE
	act = Act.MOVE
	_one_shot = 0.0
	_wander_to = Vector3.INF
	_wander_t = randf_range(2.0, 6.0)
	_path_to = Vector3.INF
	_anim.stop()
	_play("idle")
	_update_label()


func _update_label() -> void:
	var mark := "  !" if state == State.ALERT or state == State.HUNT else ("  ?" if state == State.SEARCH else "")
	_label.text = "ЗАГОНЩИК  %d / %d%s" % [roundi(health), roundi(max_health), mark]
	_label.visible = not _dead
