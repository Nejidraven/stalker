extends SkeletonModifier3D
## Левая рука не проваливается в торс (перезарядка тянет кисть к поясу, локоть уходит в корпус):
## локоть выталкивается наружу, а кисть двухкостным IK остаётся на прежнем месте, насколько позволяет длина руки.

# Эллипс корпуса в пространстве скелета: полуширина по X, полуглубина по Z, диапазон высот
const HALF_W := 0.22
const HALF_D := 0.16
const Y_LO := 0.78
const Y_HI := 1.50
const MARGIN := 0.03

var _ids: Dictionary = {}


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


## Смещение, которым точку надо вывести из корпуса. Эллипс сдвинут вправо (центр CX), поэтому левая рука всегда
## выталкивается радиально наружу, влево или вперёд, без скачка выбора стороны (раньше «слева или спереди» давало рывок).
const CX := -0.10

func _push(p: Vector3, infl: float) -> Vector3:
	if p.y < Y_LO or p.y > Y_HI:
		return Vector3.ZERO
	var a := HALF_W + infl + 0.10     # правый край остаётся на прежнем месте: центр сдвинут на 0.10
	var c := HALF_D + infl
	var rx := p.x - CX
	var u := (rx * rx) / (a * a) + (p.z * p.z) / (c * c)
	if u >= 1.0:
		return Vector3.ZERO
	var fade := smoothstep(Y_LO, Y_LO + 0.1, p.y) * (1.0 - smoothstep(Y_HI - 0.1, Y_HI, p.y))
	if u < 0.0001:
		return Vector3(a * fade, 0.0, 0.0)
	var k := 1.0 / sqrt(u) - 1.0
	return Vector3(rx * k * fade, 0.0, p.z * k * fade)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	# только стоя: лёжа тело горизонтально, и эллипс корпуса не подходит
	var hb := _bone(sk, "Hips")
	if hb >= 0 and sk.get_bone_global_pose(hb).origin.y < 0.7:
		return
	var ua := _bone(sk, "UpperArm.L")
	var la := _bone(sk, "LowerArm.L")
	var ha := _bone(sk, "Hand.L")
	if ua < 0 or la < 0 or ha < 0:
		return
	var S := sk.get_bone_global_pose(ua).origin
	var E := sk.get_bone_global_pose(la).origin
	var H := sk.get_bone_global_pose(ha).origin
	var pe := _push(E, 0.05)
	var ph := _push(H, 0.04)
	if pe.length() < 0.002 and ph.length() < 0.002:
		return
	var L1 := S.distance_to(E)
	var L2 := E.distance_to(H)
	# 1. целевой локоть: наружу (и чуть вперёд), длина плеча сохраняется
	var e_target := E + pe
	var e_new := S + (e_target - S).normalized() * L1
	var rot1 := Quaternion(( E - S).normalized(), (e_new - S).normalized())
	_rotate_global(sk, ua, rot1)
	# 2. кисть тянем к прежнему месту (если она сама в корпусе, то к точке снаружи)
	var h_target := H + ph
	var E2 := sk.get_bone_global_pose(la).origin
	var H2 := sk.get_bone_global_pose(ha).origin
	var want := (h_target - E2).normalized()
	var have := (H2 - E2).normalized()
	_rotate_global(sk, la, Quaternion(have, want))


## Поворачивает кость вокруг её начала на кватернион q, заданный в пространстве скелета.
func _rotate_global(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	var parent := sk.get_bone_parent(bone)
	var g := sk.get_bone_global_pose(bone)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := pg.affine_inverse() * Transform3D(Basis(q) * g.basis, g.origin)
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
