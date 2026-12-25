extends SkeletonModifier3D
## Левая рука тянется к точке: кисть смещается на d (в системе скелета) с весом w двухкостным IK,
## ориентация кисти сохраняется. Нужна, чтобы дробь в перезарядке ложилась точно в барабан.

var w: float = 0.0
var target_world := Vector3.ZERO   # куда должна прийти точка в руке (мировые координаты)
var hold_off := Vector3.ZERO       # эта точка в системе кисти (где у кисти лежит патрон)


func _process_modification() -> void:
	if w < 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var ua := sk.find_bone("UpperArm.L")
	var la := sk.find_bone("LowerArm.L")
	var ha := sk.find_bone("Hand.L")
	if ua < 0 or la < 0 or ha < 0:
		return
	var S := sk.get_bone_global_pose(ua).origin
	var E := sk.get_bone_global_pose(la).origin
	var Hg := sk.get_bone_global_pose(ha)
	var H := Hg.origin
	var L1 := S.distance_to(E)
	var L2 := E.distance_to(H)
	# сколько не хватает патрону до цели при текущей (неизменённой) позе — на столько и сдвигаем кисть
	var held := (Hg * hold_off)
	var goal := sk.global_transform.affine_inverse() * target_world
	var d := goal - held
	if d.length() > 0.4:
		d = d.normalized() * 0.4
	var T := H + d * w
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
	_rot_global(sk, ha, (Hg.basis * Hn.basis.inverse()).get_rotation_quaternion())


func _rot_global(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	var parent := sk.get_bone_parent(bone)
	var g := sk.get_bone_global_pose(bone)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := pg.affine_inverse() * Transform3D(Basis(q) * g.basis, g.origin)
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
