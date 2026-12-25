extends SkeletonModifier3D
## Торс следит за камерой от третьего лица: замкнутый контур наводит ствол оружия на точку,
## куда смотрит прицел (поворот и наклон Spine/Chest), чтобы трассер шёл из ствола в перекрестие.

var camera: Camera3D             # камера игрока
var weapon_model: Node3D          # модель оружия в руках от третьего лица (ствол смотрит по -Z)
var target: float = 0.0           # 0..1 — включено ли наведение
var aim_distance: float = 30.0
var yaw_on: bool = false           # поворот корпуса целиком делает игрок (visual) по значению yaw_deg
var arm_shift: float = 0.0         # м, сдвиг рук и оружия влево (пистолет)
var arm_shift_w: float = 0.0
var arm_delta := Vector3.ZERO      # тот же сдвиг в системе кости Chest (для оружия)
var yaw_deg: float = 0.0

const MAX_YAW := 20.0
const MAX_PITCH := 22.0
const BONES := [["Spine", 0.4], ["Chest", 0.6]]

var _yaw := 0.0     # градусы, вокруг мировой вертикали
var _pitch := 0.0   # градусы, + ствол вверх
var _w := 0.0
var _last_us := 0
var _bones: Dictionary = {}


func _measure(sk: Skeleton3D, dt: float) -> void:
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	if cam == null or weapon_model == null or not weapon_model.is_inside_tree():
		return
	var cxf := cam.global_transform
	var fwd := -cxf.basis.z
	var point := cxf.origin + fwd * (cxf.origin.distance_to(sk.global_position) + aim_distance)
	var m := weapon_model.global_transform
	var cur := (-m.basis.z).normalized()
	var want := (point - m.origin).normalized()
	var ch := Vector3(cur.x, 0.0, cur.z)
	var wh := Vector3(want.x, 0.0, want.z)
	if ch.length() < 0.05 or wh.length() < 0.05:
		return
	var k := 1.0 - exp(-dt * 16.0)
	var ey := rad_to_deg(ch.signed_angle_to(wh, Vector3.UP))
	var ep := rad_to_deg(asin(clampf(want.y, -1.0, 1.0)) - asin(clampf(cur.y, -1.0, 1.0)))
	if yaw_on:
		_yaw = clampf(_yaw + ey * (1.0 - exp(-dt * 6.0)), -MAX_YAW, MAX_YAW)
	else:
		_yaw *= exp(-dt * 6.0)
	_pitch = clampf(_pitch + ep * k, -MAX_PITCH, MAX_PITCH)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _last_us) / 1000000.0, 0.0, 0.05) if _last_us > 0 else 0.0
	_last_us = now
	_w = move_toward(_w, target, dt * 6.0)
	if target > 0.5 and dt > 0.0:
		_measure(sk, dt)
	else:
		var d := exp(-dt * 7.0)
		_yaw *= d
		_pitch *= d
	yaw_deg = _yaw
	_apply_arm_shift(sk)
	if absf(_pitch) < 0.05:
		return
	var sb := sk.global_transform.basis
	var fwd_h := (-weapon_model.global_transform.basis.z) if weapon_model != null else sb.z
	fwd_h.y = 0.0
	if fwd_h.length() < 0.05:
		fwd_h = Vector3.FORWARD
	fwd_h = fwd_h.normalized()
	var right_w := fwd_h.cross(Vector3.UP).normalized()
	var ax_p := (sb.inverse() * right_w).normalized()
	for e: Array in BONES:
		var bone: int = _bones.get(e[0], -2)
		if bone == -2:
			bone = sk.find_bone(e[0])
			_bones[e[0]] = bone
		if bone < 0:
			continue
		var f: float = e[1]
		var parent := sk.get_bone_parent(bone)
		var g := sk.get_bone_global_pose(bone)
		var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var r := Basis(ax_p, deg_to_rad(_pitch * f))
		var local := pg.affine_inverse() * Transform3D(r * g.basis, g.origin)
		sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())


## Пистолет: кисти и оружие чуть левее (ближе к линии глаз). Плечи на месте (сдвиг плеч давал горб слева),
## каждая рука двухкостным IK тянет кисть на arm_shift влево, ориентация кисти сохраняется.
func _apply_arm_shift(sk: Skeleton3D) -> void:
	var w := arm_shift_w
	arm_delta = Vector3.ZERO
	if w < 0.001 or absf(arm_shift) < 0.0001:
		return
	var sl := sk.find_bone("Shoulder.L")
	var sr := sk.find_bone("Shoulder.R")
	var ch := sk.find_bone("Chest")
	if sl < 0 or sr < 0 or ch < 0:
		return
	var left := sk.get_bone_global_pose(sl).origin - sk.get_bone_global_pose(sr).origin
	left.y = 0.0
	if left.length() < 0.01:
		return
	var d := left.normalized() * arm_shift * w
	for side: String in ["L", "R"]:
		_shift_arm(sk, side, d)
	arm_delta = sk.get_bone_global_pose(ch).basis.inverse() * d


func _shift_arm(sk: Skeleton3D, side: String, d: Vector3) -> void:
	var ua := sk.find_bone("UpperArm." + side)
	var la := sk.find_bone("LowerArm." + side)
	var ha := sk.find_bone("Hand." + side)
	if ua < 0 or la < 0 or ha < 0:
		return
	var S := sk.get_bone_global_pose(ua).origin
	var E := sk.get_bone_global_pose(la).origin
	var Hg := sk.get_bone_global_pose(ha)
	var H := Hg.origin
	var L1 := S.distance_to(E)
	var L2 := E.distance_to(H)
	var T := H + d
	var dist := clampf(S.distance_to(T), absf(L1 - L2) + 0.01, L1 + L2 - 0.003)
	var u := (T - S).normalized()
	T = S + u * dist
	var pole := (E - S) - u * (E - S).dot(u)
	if pole.length() < 0.001:
		return
	pole = pole.normalized()
	var a := (L1 * L1 - L2 * L2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(L1 * L1 - a * a, 0.0))
	var E_new := S + u * a + pole * h
	var q1 := Quaternion((E - S).normalized(), (E_new - S).normalized())
	_rot_global(sk, ua, q1)
	var E2 := sk.get_bone_global_pose(la).origin
	var H2 := sk.get_bone_global_pose(ha).origin
	var q2 := Quaternion((H2 - E2).normalized(), (T - E2).normalized())
	_rot_global(sk, la, q2)
	# кисть сохраняет прежнюю ориентацию (хват относительно оружия не меняется)
	var Hn := sk.get_bone_global_pose(ha)
	var fix := Hg.basis * Hn.basis.inverse()
	_rot_global(sk, ha, fix.get_rotation_quaternion())


func _rot_global(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	var parent := sk.get_bone_parent(bone)
	var g := sk.get_bone_global_pose(bone)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := pg.affine_inverse() * Transform3D(Basis(q) * g.basis, g.origin)
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
