extends SkeletonModifier3D
## «Оружие наготове»: обе руки с оружием вместе опускаются вокруг линии плеч на deg градусов
## (ствол смотрит вниз), хват выдвигается от корпуса на off, а левая кисть подтягивается
## вдоль ствола ближе к магазину на slide. Положение оружия так же сдвигает weapon_controller.

var deg: float = 0.0
var off := Vector3.ZERO     # сдвиг обеих кистей в системе кости Chest, м
var slide: float = 0.0      # на сколько левая кисть ближе к магазину, м


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk != null:
		apply(sk)


func apply(sk: Skeleton3D) -> void:
	if absf(deg) >= 0.01:
		_tilt(sk)
	if off.length() < 0.001 and slide < 0.001:
		return
	var ch := sk.find_bone("Chest")
	var hl := sk.find_bone("Hand.L")
	var hr := sk.find_bone("Hand.R")
	if ch < 0 or hl < 0 or hr < 0:
		return
	var d := sk.get_bone_global_pose(ch).basis.orthonormalized() * off
	var along := sk.get_bone_global_pose(hl).origin - sk.get_bone_global_pose(hr).origin
	_move_hand(sk, "R", d)
	_move_hand(sk, "L", d - along.normalized() * slide)


func _tilt(sk: Skeleton3D) -> void:
	var sl := sk.find_bone("Shoulder.L")
	var sr := sk.find_bone("Shoulder.R")
	if sl < 0 or sr < 0:
		return
	var axis := sk.get_bone_global_pose(sl).origin - sk.get_bone_global_pose(sr).origin
	if axis.length() < 0.01:
		return
	var r := Basis(axis.normalized(), deg_to_rad(deg))   # + : ствол вниз (ось — влево)
	for bi: int in [sl, sr]:
		_rot_global(sk, bi, r.get_rotation_quaternion())


## двухкостный IK: кисть сдвигается на d, её ориентация сохраняется
func _move_hand(sk: Skeleton3D, side: String, d: Vector3) -> void:
	var ua := sk.find_bone("UpperArm." + side)
	var la := sk.find_bone("LowerArm." + side)
	var ha := sk.find_bone("Hand." + side)
	if ua < 0 or la < 0 or ha < 0:
		return
	var S := sk.get_bone_global_pose(ua).origin
	var E := sk.get_bone_global_pose(la).origin
	var hand0 := sk.get_bone_global_pose(ha)
	var L1 := S.distance_to(E)
	var L2 := E.distance_to(hand0.origin)
	var T := hand0.origin + d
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
	_rot_global(sk, ua, Quaternion((E - S).normalized(), (E_new - S).normalized()))
	var E2 := sk.get_bone_global_pose(la).origin
	var H2 := sk.get_bone_global_pose(ha).origin
	_rot_global(sk, la, Quaternion((H2 - E2).normalized(), (T - E2).normalized()))
	var Hn := sk.get_bone_global_pose(ha)
	_rot_global(sk, ha, (hand0.basis * Hn.basis.inverse()).get_rotation_quaternion())


func _rot_global(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	var parent := sk.get_bone_parent(bone)
	var g := sk.get_bone_global_pose(bone)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := pg.affine_inverse() * Transform3D(Basis(q) * g.basis, g.origin)
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
