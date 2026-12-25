extends Node3D
## Руки от первого лица: это руки самой модели сталкера (assets/stalker_arms.glb), а не
## отдельная заглушка. Анимации те же, что у тела: стоит, идёт, бежит; с оружием в руках
## включаются позы fp_rifle_* / fp_pistol_*, где обе руки лежат на оружии.
##
## С оружием руки жёстко привязаны к нему (стоят в системе координат оружия), поэтому качание,
## отдача, прицеливание и перезарядка двигают руки вместе с оружием. Без оружия руки
## привязаны к телу и видны, если посмотреть вниз.

const ARMS_SCENE := "res://assets/stalker_arms.glb"
## Позы рук в Blender запечены под эти числа и под положение оружия (fp_offset + hold_offset)
const EYE_HEIGHT := 1.6   # высота камеры над ногами модели
const BODY_BACK := 0.07   # камера стоит на столько впереди центра тела
const BLEND := 0.35

var _player: CharacterBody3D
var _weapons: Node3D
var _spring_arm: Node3D
var _anim: AnimationPlayer
var _ok: bool = false
var _skeleton: Skeleton3D
var _left_bones: Array[int] = []
var _hand_attach: BoneAttachment3D
var _run_k: float = 0.0   # 1 — нож и бег: руки стоят на теле, как у третьего лица, а не на оружии
var _reload_on: bool = false
var _hand_l_attach: BoneAttachment3D
var _pda_on: bool = false
var _suit_state: Dictionary = {}
var _pda_sway := Transform3D.IDENTITY
var _reach: SkeletonModifier3D   # левая кисть тянется к барабану при вставке дроби
var _hand_tweak: SkeletonModifier3D   # левая кисть левее, мизинец убран
var _react: SkeletonModifier3D   # тряска рук от выстрелов
var _left_hide: float = 0.0   # 1 — левая рука свёрнута (удар ножом: рука едет вместе с ножом и мелькала бы перед камерой)


func _ready() -> void:
	process_priority = 100   # после WeaponController: к этому моменту оружие уже стоит на месте
	visible = false
	_player = get_parent() as CharacterBody3D
	_weapons = _player.get_node_or_null("WeaponController") as Node3D
	_spring_arm = _player.get_node("SpringArm3D") as Node3D
	if not ResourceLoader.exists(ARMS_SCENE):
		push_warning("FpArms: нет %s, руки от первого лица отключены" % ARMS_SCENE)
		set_process(false)
		return
	var scene := load(ARMS_SCENE) as PackedScene
	if scene == null:
		set_process(false)
		return
	var model := scene.instantiate() as Node3D
	model.basis = Basis(Vector3.UP, PI)   # модель из glb смотрит в +Z, а игра вперёд в -Z
	add_child(model)
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	AnimTweak.soften_walk(_anim)
	_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_react = SkeletonModifier3D.new()
		_react.set_script(load("res://scripts/player/body_react.gd"))
		_react.set("fp_mode", true)
		_skeleton.add_child(_react)
		_hand_tweak = SkeletonModifier3D.new()
		_hand_tweak.set_script(load("res://scripts/player/fp_hand_tweak.gd"))
		_skeleton.add_child(_hand_tweak)
		_reach = SkeletonModifier3D.new()
		_reach.set_script(load("res://scripts/player/hand_reach.gd"))
		_skeleton.add_child(_reach)
		for bone_name in ["Shoulder.L", "UpperArm.L"]:
			var bi := _skeleton.find_bone(bone_name)
			if bi >= 0:
				_left_bones.append(bi)
	if _anim != null:
		for anim_name: StringName in _anim.get_animation_list():
			var anim := _anim.get_animation(anim_name)
			if anim != null:
				var s := String(anim_name)
				var one_shot := s.ends_with("_reload") or s.begins_with("jump") or s.begins_with("draw_") or s.begins_with("attack_") or s.begins_with("pda_")
				anim.loop_mode = Animation.LOOP_NONE if one_shot else Animation.LOOP_LINEAR
		play("idle", 1.0)
	_ok = true


## Встряска рук от выстрела
func shake(strength: float) -> void:
	if _react != null:
		_react.call("shake", strength)


## true, если модель рук загрузилась (тогда старые руки-заглушки не нужны)
func is_ready_ok() -> bool:
	return _ok


## Включает анимацию по имени (с суффиксом «_loop» или без) и задаёт её скорость.
func play(base: String, speed: float) -> void:
	if _anim == null or _reload_on or _pda_on:
		return
	var anim_name := ""
	if _anim.has_animation(base):
		anim_name = base
	elif _anim.has_animation(base + "_loop"):
		anim_name = base + "_loop"
	if anim_name != "" and _anim.current_animation != anim_name:
		var phase := -1.0
		var cur := String(_anim.current_animation)
		var gait_now := cur.contains("walk") or cur.contains("run")
		var gait_next := anim_name.contains("walk") or anim_name.contains("run")
		if gait_now and gait_next and _anim.current_animation_length > 0.0:
			phase = fposmod(_anim.current_animation_position / _anim.current_animation_length, 1.0)
		# Смена оружия (в руки взяли, убрали или сменили на другое): позу рук меняем сразу, без перетекания.
		# Оружие и руки стоят в одной системе координат, и плавный переход виден как отстающие или падающие руки.
		var blend := BLEND
		var cur_fp := cur.begins_with("fp_")
		var next_fp := anim_name.begins_with("fp_")
		if cur_fp != next_fp or (cur_fp and next_fp and cur.get_slice("_", 1) != anim_name.get_slice("_", 1)):
			blend = 0.0
		elif cur.ends_with("_reload"):
			# прерванная перезарядка (ПКМ, бег): сразу в позу оружия; обычное окончание — мягче, без рывка рук
			var cut: bool = Input.is_action_pressed("aim") or bool(_player.call("is_sprinting"))
			blend = 0.06 if cut else 0.2
		_anim.play(anim_name, blend)
		if phase >= 0.0:
			_anim.seek(phase * _anim.current_animation_length, false)
	_anim.speed_scale = speed


## Перезарядка: одноразовая анимация fp_<оружие>_reload на заданное время.
func start_reload(kind: String, duration: float) -> void:
	var n := "fp_%s_reload" % kind
	if _anim == null or not _anim.has_animation(n):
		return
	_reload_on = true
	_anim.play(n, 0.12)
	_anim.speed_scale = _anim.current_animation_length / maxf(duration, 0.1)


## Дробовик: время анимации задаёт код оружия (доля 0..1)
func seek_reload(kind: String, u: float) -> void:
	var n := "fp_%s_reload" % kind
	if _anim == null or not _anim.has_animation(n):
		return
	if not _reload_on or _anim.current_animation != n:
		_reload_on = true
		_anim.play(n, 0.0)   # без перехода: при нулевой скорости переход завис бы и рука стояла на месте
	_anim.speed_scale = 0.0
	_anim.seek(u * _anim.get_animation(n).length, true)


## Броня: руки костюма вместо обычных. Пустой путь возвращает прежние руки.
func set_suit(path: String) -> void:
	SuitSkin.apply(_skeleton, path, _suit_state, false)


## КПК: время анимации pda_up задаёт код КПК (доля 0..1), отрицательное значение выключает режим.
func pda_pose(u: float, sway: Transform3D = Transform3D.IDENTITY) -> void:
	_pda_sway = sway
	if _anim == null or not _anim.has_animation("pda_up"):
		return
	if u < 0.0:
		if _pda_on:
			_pda_on = false
			_anim.speed_scale = 1.0
			play("idle", 1.0)
		return
	if not _pda_on:
		_pda_on = true
		_reload_on = false
		_anim.play("pda_up", 0.0)
	_anim.speed_scale = 0.0
	_anim.seek(clampf(u, 0.0, 1.0) * _anim.get_animation("pda_up").length, true)


func end_reload() -> void:
	_reload_on = false


func get_hand_l() -> Node3D:
	if _skeleton == null or _skeleton.find_bone("Hand.L") < 0:
		return null
	if _hand_l_attach == null:
		_hand_l_attach = BoneAttachment3D.new()
		_hand_l_attach.bone_name = "Hand.L"
		_skeleton.add_child(_hand_l_attach)
	return _hand_l_attach


func set_speed(speed: float) -> void:
	if _anim != null and not _reload_on and not _pda_on:
		_anim.speed_scale = speed


func _process(delta: float) -> void:
	visible = _ok and _player.call("is_fp_settled") and float(_player.get("health")) > 0.0
	if not visible:
		return
	if _pda_on:
		# КПК: руки жёстко привязаны к камере, как и сам КПК
		var cam := _spring_arm.get_node("Camera3D") as Node3D
		global_transform = cam.global_transform * _pda_sway * Transform3D(Basis.IDENTITY, Vector3(0.0, -EYE_HEIGHT, BODY_BACK))
		return
	var weapon: Variant = _weapons.get("current") if _weapons != null else null
	_update_left_arm(weapon)
	if _reach != null and _weapons != null and _weapons.has_method("sg_reach_w"):
		var rw: float = _weapons.call("sg_reach_w")
		_reach.set("w", rw)
		if rw > 0.001:
			_reach.set("target_world", _weapons.call("sg_reach_world", false))
			_reach.set("hold_off", _weapons.call("sg_shell_off"))
	if _hand_tweak != null:
		var kind_t := String(weapon.get("fp_pose")) if weapon != null else ""
		var tw := 1.0 if (kind_t in ["rifle", "machine_gun", "shotgun"] and not _reload_on and _run_k < 0.01) else 0.0
		_hand_tweak.set("w", move_toward(float(_hand_tweak.get("w")), tw, delta * 8.0))
	# Бег с ножом: руки двигаются как у тела (те же анимации, что от третьего лица), а не держат нож в кадре
	var knife_run: bool = weapon != null and String(weapon.get("fp_pose")) == "knife" \
			and float(_player.call("get_move_speed")) >= float(_player.get("anim_run_threshold"))
	_run_k = move_toward(_run_k, 1.0 if knife_run else 0.0, delta * 5.0)
	var yaw := Basis(Vector3.UP, _spring_arm.global_rotation.y)
	var body_xf := Transform3D(yaw, _player.global_position + yaw * Vector3(0.0, 0.0, BODY_BACK))
	if weapon != null:
		# Руки стоят в системе координат оружия: тело модели сдвинуто так, чтобы камера
		# оказалась там же, где при запекании поз
		var holder: Node3D = _weapons.call("get_holder")
		var nominal_fp: Vector3 = _weapons.get("fp_offset")
		var hold: Vector3 = weapon.get("hold_offset")
		var local := Vector3(0.0, -EYE_HEIGHT, BODY_BACK) - nominal_fp - hold
		var weapon_xf: Transform3D = holder.global_transform * Transform3D(Basis.IDENTITY, local)
		global_transform = weapon_xf.interpolate_with(body_xf, smoothstep(0.0, 1.0, _run_k)) if _run_k > 0.0 else weapon_xf
	else:
		# Без оружия: руки у тела, поворачиваются только по горизонтали, как настоящие
		global_transform = body_xf


## Кладёт оружие в правую руку модели (кость Hand.R) с заданным положением относительно кисти.
func attach_weapon(model: Node3D, xf: Transform3D) -> bool:
	if _skeleton == null or _skeleton.find_bone("Hand.R") < 0:
		return false
	if _hand_attach == null:
		_hand_attach = BoneAttachment3D.new()
		_hand_attach.bone_name = "Hand.R"
		_skeleton.add_child(_hand_attach)
	clear_weapon()
	model.transform = xf
	_hand_attach.add_child(model)
	return true


func clear_weapon() -> void:
	if _hand_attach == null:
		return
	for child in _hand_attach.get_children():
		child.queue_free()


## Во время ударов ножом левая рука сворачивается в точку у плеча (за кадром), потом возвращается.
func _update_left_arm(weapon: Variant) -> void:
	if _skeleton == null or _left_bones.is_empty():
		return
	var want_hide := weapon != null and String(weapon.get("fp_pose")) == "knife" and (int(_weapons.get("_atk_step")) >= 0 or Vector3(_weapons.get("_atk_pos")).length() > 0.03)
	_left_hide = move_toward(_left_hide, 1.0 if want_hide else 0.0, get_process_delta_time() * (30.0 if want_hide else 3.0))
	var k := maxf(1.0 - _left_hide, 0.001)
	for bi: int in _left_bones:
		_skeleton.set_bone_pose_scale(bi, Vector3(k, k, k))
