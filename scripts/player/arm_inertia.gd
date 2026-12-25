extends SkeletonModifier3D
## Гасит рывки рук на стыках анимаций. Слой рук (draw/reload/attack) включается и выключается без перехода,
## и руки на кадр прыгают в позу основной анимации. Модификатор замечает смену состояния слоя и плавно
## (за duration секунд) «догоняет» новую позу от последней показанной.

var layer: AnimationPlayer   # слой рук (DrawLayer)
var duration := 0.16

const BONES := ["Shoulder", "UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Pinky"]

var _ids: Array[int] = []
var _last: Dictionary = {}
var _off: Dictionary = {}
var _t := 99.0
var _state := ""
var _last_us := 0
var _kick_now := false
var _win := 0
var _prev_target: Dictionary = {}
# скелет пересчитывается по нескольку раз за кадр (сначала поза основной анимации, потом слоя рук),
# на экран попадает только последний проход: с ним и сравниваем следующий кадр
var _frame := -1
var _cur_target: Dictionary = {}
var _cur_out: Dictionary = {}
var _kick_frame := -1
const JUMP_DEG := 10.0   # скачок позы кости за кадр, который считаем рывком (обычное движение — до ~3°)


func kick(d: float = 0.16) -> void:
	duration = d
	_kick_now = true


func _collect(sk: Skeleton3D) -> void:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		for p: String in BONES:
			if n.begins_with(p):
				_ids.append(i)
				break


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _ids.is_empty():
		_collect(sk)
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _last_us) / 1000000.0, 0.0, 0.05) if _last_us > 0 else 0.0
	_last_us = now
	# анимационная поза этого кадра (до наших правок)
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		_prev_target = _cur_target.duplicate()
		_last = _cur_out.duplicate()
		_win = maxi(_win - 1, 0)
	var target: Dictionary = {}
	var jump := 0.0
	for b: int in _ids:
		var q := sk.get_bone_pose_rotation(b)
		target[b] = q
		if _prev_target.has(b):
			jump = maxf(jump, rad_to_deg((_prev_target[b] as Quaternion).angle_to(q)))
	if layer != null:
		var st := String(layer.current_animation) if layer.is_playing() else ""
		# слой рук включился или выключился: рывок случается в этом кадре или в следующем, поэтому окно из 3 кадров
		if (st == "") != (_state == ""):
			_win = 3
		_state = st
	if _kick_now:
		_kick_now = false
		_win = 0
		_start_kick(target)
	elif _win > 0:
		if jump > JUMP_DEG:
			_win = 0
			_start_kick(target, jump)
	if f == _kick_frame:
		# в кадре рывка смещение считаем заново на каждом проходе: на экран попадёт последний
		for b: int in _ids:
			if _last.has(b):
				_off[b] = (_last[b] as Quaternion) * (target[b] as Quaternion).inverse()
		_t = 0.0
	if _t < duration:
		_t += dt
		var k := 1.0 - smoothstep(0.0, 1.0, clampf(_t / duration, 0.0, 1.0))
		for b: int in _ids:
			if _off.has(b):
				sk.set_bone_pose_rotation(b, Quaternion.IDENTITY.slerp(_off[b] as Quaternion, k) * (target[b] as Quaternion))
	for b: int in _ids:
		_cur_out[b] = sk.get_bone_pose_rotation(b)
	_cur_target = target


func _start_kick(target: Dictionary, jump: float = 60.0) -> void:
	duration = clampf(0.08 + jump / 180.0 * 0.25, 0.1, 0.3)   # чем больше скачок, тем дольше догоняем
	for b: int in _ids:
		if _last.has(b):
			_off[b] = (_last[b] as Quaternion) * (target[b] as Quaternion).inverse()
	_t = 0.0
	_kick_frame = Engine.get_process_frames()
