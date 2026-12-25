extends SkeletonModifier3D
## Приседание и наклон (выглядывание) поверх любой анимации: таз опускается/смещается,
## корпус наклоняется, а ступни остаются там, где их ставит анимация (двухкостный IK ног).

const DROP := 0.24          # на сколько опускается таз в приседе, м
const BACK := 0.08          # таз назад в приседе, м
const BEND := 24.0          # наклон корпуса вперёд в приседе, градусы
const LEAN := 30.0          # наклон в сторону, градусы
const AIM_HEAD_DOWN := 9.0
const LEAN_HIPS := 0.12     # смещение таза в сторону наклона, м

var crouch: float = 0.0     # 0..1
var lean: float = 0.0       # -1 (влево) .. 1 (вправо)
var forward := Vector3(0, 0, 1)   # куда смотрит камера, в системе скелета
var aim: float = 0.0        # 0..1 — в прицеле корпус почти не наклоняется вперёд (иначе голова задирается)
var twist: float = 0.0      # разворот таза и ног по ходу движения (шаг вбок), корпус остаётся на цели
var stagger: float = 0.0    # 0..1 — стоя на месте в приседе: левая нога вперёд, правая назад


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if absf(twist) > 0.01:
		_turn(sk, "Hips", Basis(Vector3.UP, twist))
		_turn(sk, "Spine", Basis(Vector3.UP, -twist * 0.55))
		_turn(sk, "Chest", Basis(Vector3.UP, -twist * 0.45))
	if crouch < 0.001 and absf(lean) < 0.001:
		return
	var hips := sk.find_bone("Hips")
	if hips < 0:
		return
	var feet := {}
	for side: String in ["L", "R"]:
		feet[side] = sk.get_bone_global_pose(sk.find_bone("Foot." + side))
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var shift := Vector3(0.0, -DROP * crouch, -BACK * crouch) + right * LEAN_HIPS * lean
	var parent := sk.get_bone_parent(hips)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) + pg.basis.inverse() * shift)
	for side: String in ["L", "R"]:
		var foot: Transform3D = feet[side]
		var sgn := 1.0 if side == "L" else -1.0
		foot.origin += Vector3(0.035 * sgn * crouch, 0.0, (0.13 if side == "L" else -0.15) * crouch * stagger)
		_leg(sk, side, foot, Vector3(0.3 * sgn, 0.0, 1.0).normalized())
	# корпус: вперёд в приседе и вбок при наклоне
	var bend := Basis(Vector3.RIGHT, deg_to_rad(BEND * crouch * (1.0 - 0.8 * aim)))
	var roll := Basis(fwd, deg_to_rad(LEAN * lean))
	_turn(sk, "Spine", _part(bend, 0.6) * _part(roll, 0.5))
	_turn(sk, "Chest", _part(bend, 0.4) * _part(roll, 0.5))
	# голова остаётся почти ровной и смотрит вперёд
	_turn(sk, "Neck", (_part(bend, 0.45) * _part(roll, 0.25)).inverse())
	_turn(sk, "Head", (_part(bend, 0.45) * _part(roll, 0.25)).inverse())
	# в приседе с прицеливанием голова чуть наклонена к прицелу
	_turn(sk, "Head", Basis(Vector3.RIGHT, deg_to_rad(AIM_HEAD_DOWN * crouch * aim)))


static func _part(b: Basis, k: float) -> Basis:
	return Basis(Quaternion.IDENTITY.slerp(b.get_rotation_quaternion(), k))


func _turn(sk: Skeleton3D, bone_name: String, r: Basis) -> void:
	var bone := sk.find_bone(bone_name)
	if bone >= 0:
		_rot(sk, bone, r)


func _leg(sk: Skeleton3D, side: String, foot: Transform3D, pole: Vector3) -> void:
	var ul := sk.find_bone("UpperLeg." + side)
	var ll := sk.find_bone("LowerLeg." + side)
	var ft := sk.find_bone("Foot." + side)
	if ul < 0 or ll < 0 or ft < 0:
		return
	var S := sk.get_bone_global_pose(ul).origin
	var E := sk.get_bone_global_pose(ll).origin
	var H := sk.get_bone_global_pose(ft).origin
	var L1 := S.distance_to(E)
	var L2 := E.distance_to(H)
	var dist := clampf(S.distance_to(foot.origin), absf(L1 - L2) + 0.01, L1 + L2 - 0.002)
	var u := (foot.origin - S).normalized()
	var T := S + u * dist
	var bend_now := (E - S) - u * (E - S).dot(u)
	var want := pole - u * pole.dot(u)
	# чем глубже присед, тем увереннее колено смотрит вперёд
	var perp := (bend_now.normalized() if bend_now.length() > 0.001 else want.normalized()).lerp(want.normalized(), clampf(crouch * 1.5, 0.0, 1.0)).normalized()
	var a := (L1 * L1 - L2 * L2 + dist * dist) / (2.0 * dist)
	var E_new := S + u * a + perp * sqrt(maxf(L1 * L1 - a * a, 0.0))
	_rot(sk, ul, Basis(Quaternion((E - S).normalized(), (E_new - S).normalized())))
	var E2 := sk.get_bone_global_pose(ll).origin
	var H2 := sk.get_bone_global_pose(ft).origin
	_rot(sk, ll, Basis(Quaternion((H2 - E2).normalized(), (T - E2).normalized())))
	var fg := sk.get_bone_global_pose(ft)
	_rot(sk, ft, foot.basis.orthonormalized() * fg.basis.orthonormalized().inverse())


func _rot(sk: Skeleton3D, bone: int, r: Basis) -> void:
	var parent := sk.get_bone_parent(bone)
	var g := sk.get_bone_global_pose(bone)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := pg.affine_inverse() * Transform3D(r * g.basis, g.origin)
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
