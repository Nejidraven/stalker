extends SkeletonModifier3D
## Реакция тела поверх анимации (пружины): откидывание корпуса при уроне и тряска рук/корпуса
## от выстрелов. fp_mode = true — руки от первого лица (тело не трогаем, трясутся только руки).

var fp_mode: bool = false

# x — отклонение в градусах (+ назад / ствол вверх), v — скорость
var _hit := 0.0
var _hit_v := 0.0
var _hit_side := 0.0
var _hit_side_v := 0.0
var _shot := 0.0
var _shot_v := 0.0
var _shot_side := 0.0
var _shot_side_v := 0.0
var _last_us := 0
var _bones: Dictionary = {}

const HIT_K := 170.0
const HIT_C := 15.0
const SHOT_K := 520.0
const SHOT_C := 26.0

# Кость: [вес откидывания от урона, вес выстрела по тангажу, вес выстрела по крену]
const TP_BONES := [
	["Spine", 0.40, 0.35, 0.0],
	["Chest", 0.60, 0.70, 0.3],
	["Neck", 0.08, 0.0, 0.0],
	["Head", 0.10, -0.2, 0.0],
	["UpperArm.R", 0.35, 0.0, 0.0],
	["UpperArm.L", 0.35, 0.0, 0.0],
	["LowerArm.R", 0.20, 0.0, 0.0],
	["LowerArm.L", 0.20, 0.0, 0.0],
]
# От первого лица руки жёстко стоят на оружии, поэтому они не трясутся отдельно (иначе скользят по рукоятке)
const FP_BONES := []


## Откидывание корпуса назад (удар получен). strength ~ 0.4..1.2
func flinch(strength: float) -> void:
	_hit_v += 520.0 * strength
	_hit_side_v += randf_range(-1.0, 1.0) * 150.0 * strength


## Встряска от выстрела. strength ~ 0.6..2.0
func shake(strength: float) -> void:
	_shot_v += 120.0 * strength
	_shot_side_v += randf_range(-1.0, 1.0) * 70.0 * strength


func _step(dt: float) -> void:
	var n := 2
	var h := dt / float(n)
	for i in n:
		_hit_v += (-HIT_K * _hit - HIT_C * _hit_v) * h
		_hit += _hit_v * h
		_hit_side_v += (-HIT_K * _hit_side - HIT_C * _hit_side_v) * h
		_hit_side += _hit_side_v * h
		_shot_v += (-SHOT_K * _shot - SHOT_C * _shot_v) * h
		_shot += _shot_v * h
		_shot_side_v += (-SHOT_K * _shot_side - SHOT_C * _shot_side_v) * h
		_shot_side += _shot_side_v * h


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _last_us) / 1000000.0, 0.0, 0.05) if _last_us > 0 else 0.0
	_last_us = now
	_step(dt)
	if absf(_hit) + absf(_hit_side) + absf(_shot) + absf(_shot_side) + absf(_hit_v) * 0.01 < 0.02:
		return
	var list: Array = FP_BONES if fp_mode else TP_BONES
	for e: Array in list:
		var bone: int = _bones.get(e[0], -2)
		if bone == -2:
			bone = sk.find_bone(e[0])
			_bones[e[0]] = bone
		if bone < 0:
			continue
		var back: float = _hit * float(e[1]) + _shot * float(e[2])
		var roll: float = _hit_side * float(e[1]) * 0.6 + _shot_side * float(e[3])
		if absf(back) < 0.001 and absf(roll) < 0.001:
			continue
		var parent := sk.get_bone_parent(bone)
		var g := sk.get_bone_global_pose(bone)
		var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var r := Basis(Vector3(0, 0, 1), deg_to_rad(roll)) * Basis(Vector3(1, 0, 0), deg_to_rad(-back))
		var local := pg.affine_inverse() * Transform3D(r * g.basis, g.origin)
		sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
