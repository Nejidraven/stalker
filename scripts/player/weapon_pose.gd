extends RefCounted
## Позы «наготове» (low ready) и прицеливания для длинного оружия. Задаётся положение оружия
## относительно груди, руки ставятся под него IK с локтями вниз. Хват кистей берётся из исходной позы.
## Система кости Chest: x — влево, y — вверх, z — вперёд.

const POCKET := Vector3(-0.13, 0.20, 0.07)    # приклад в правом плече
const BUTT := Vector3(0.0, -0.08, 0.41)       # затыльник приклада в системе модели оружия
const AIM_BLADE := 30.0                        # разворот груди к цели в прицеле, градусы
const AIM_PITCH := 0.0
const READY_YAW := 34.0                        # ствол влево от груди
const READY_PITCH := -38.0                     # ствол вниз
const READY_POCKET := Vector3(-0.12, 0.19, 0.11)
## на сколько левая кисть ближе к магазину, чем в исходной позе
const HOLD_OFFSET := Vector3(0.0, 0.0, 0.0)     # сдвиг всего хвата из анимации
const SLIDE_AIM := {"rifle": 0.13, "machine_gun": 0.11, "shotgun": 0.09}
const SLIDE_READY := {"rifle": 0.16, "machine_gun": 0.14, "shotgun": 0.11}
const POLE_R := Vector3(-0.55, -1.0, -0.15)    # правый локоть вниз и чуть наружу
const POLE_L := Vector3(0.35, -1.0, 0.0)


static func weapon_tf(yaw: float, pitch: float, pocket: Vector3) -> Transform3D:
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	var d := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
	var up := (Vector3.UP - d * d.y).normalized()
	var z := -d
	var b := Basis(up.cross(z), up, z)
	return Transform3D(b, pocket - b * BUTT)


## Ставит кости рук под оружие w_new. grip — кисти относительно оружия {"R": Transform3D, "L": Transform3D}.
static func solve(sk: Skeleton3D, w_new: Transform3D, grip: Dictionary, pole_r := POLE_R, pole_l := POLE_L) -> void:
	var ch := sk.get_bone_global_pose(sk.find_bone("Chest"))
	for side: String in ["R", "L"]:
		var hand: Transform3D = ch * w_new * (grip[side] as Transform3D)
		var pole: Vector3 = ch.basis * (pole_r if side == "R" else pole_l)
		_arm(sk, side, hand, pole.normalized())


## Оружие по направлению ствола (рыскание/тангаж/крен) так, чтобы середина между кистями оказалась в mid.
static func held_tf(yaw: float, pitch: float, roll: float, mid: Vector3, grip: Dictionary) -> Transform3D:
	var b := weapon_tf(yaw, pitch, Vector3.ZERO).basis
	b = Basis((-b.z).normalized(), deg_to_rad(roll)) * b
	var m: Vector3 = ((grip["R"] as Transform3D).origin + (grip["L"] as Transform3D).origin) * 0.5
	return Transform3D(b, mid - b * m)


## Кадр хвата из анимации (hold_data.gd) -> [положение оружия, локоть П, локоть Л]
static func hold_frame(sk: Skeleton3D, row: Array, grip: Dictionary) -> Array:
	var ci := sk.get_bone_global_pose(sk.find_bone("Chest")).affine_inverse()
	var mid := Vector3.ZERO
	for side: String in ["R", "L"]:
		var s := sk.get_bone_global_pose(sk.find_bone("UpperArm." + side)).origin
		var e := sk.get_bone_global_pose(sk.find_bone("LowerArm." + side)).origin
		var h := sk.get_bone_global_pose(sk.find_bone("Hand." + side)).origin
		var arm := s.distance_to(e) + e.distance_to(h)
		mid += (ci * s + (row[0 if side == "R" else 1] as Vector3) * arm) * 0.5
	var d: Vector3 = (row[4] as Vector3).normalized()
	var w := held_tf(rad_to_deg(atan2(d.x, d.z)), rad_to_deg(asin(d.y)), 0.0, mid + HOLD_OFFSET, grip)
	return [w, row[2], row[3]]


static func _arm(sk: Skeleton3D, side: String, hand: Transform3D, pole: Vector3) -> void:
	var ua := sk.find_bone("UpperArm." + side)
	var la := sk.find_bone("LowerArm." + side)
	var ha := sk.find_bone("Hand." + side)
	var S := sk.get_bone_global_pose(ua).origin
	var E := sk.get_bone_global_pose(la).origin
	var H := sk.get_bone_global_pose(ha).origin
	var L1 := S.distance_to(E)
	var L2 := E.distance_to(H)
	var dist := clampf(S.distance_to(hand.origin), absf(L1 - L2) + 0.01, L1 + L2 - 0.004)
	var u := (hand.origin - S).normalized()
	var T := S + u * dist
	var perp := (pole - u * pole.dot(u)).normalized()
	var a := (L1 * L1 - L2 * L2 + dist * dist) / (2.0 * dist)
	var E_new := S + u * a + perp * sqrt(maxf(L1 * L1 - a * a, 0.0))
	# поворачиваем вместе с плоскостью сгиба локтя, чтобы плечо и предплечье не перекручивались
	var n0 := (E - S).cross(H - E).normalized()
	var n1 := (E_new - S).cross(T - E_new).normalized()
	_rot(sk, ua, _frame((E_new - S), n1) * _frame((E - S), n0).inverse())
	var E2 := sk.get_bone_global_pose(la).origin
	var H2 := sk.get_bone_global_pose(ha).origin
	var n2 := n1
	_rot(sk, la, _frame((T - E2), n2) * _frame((H2 - E2), n2).inverse())
	var hg := sk.get_bone_global_pose(ha)
	_rot(sk, ha, hand.basis.orthonormalized() * hg.basis.orthonormalized().inverse())


static func _frame(dir: Vector3, normal: Vector3) -> Basis:
	var x := dir.normalized()
	var z := (normal - x * normal.dot(x)).normalized()
	return Basis(x, z.cross(x), z)


static func _rot(sk: Skeleton3D, bone: int, r: Basis) -> void:
	var parent := sk.get_bone_parent(bone)
	var g := sk.get_bone_global_pose(bone)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := pg.affine_inverse() * Transform3D(r * g.basis, g.origin)
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
