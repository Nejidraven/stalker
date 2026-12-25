extends SkeletonModifier3D
## Анимации торговца поверх idle: руки на прилавке, дыхание, поворот головы, жесты в разговоре, приветствие.

var look_target: Variant = null   # Vector3 в мире
var talking := false
var _talk := 0.0
var _greet := 99.0
var _look := Vector2.ZERO
var _t := 0.0
var _last := 0


func greet() -> void:
	_greet = 0.0


func _process_modification() -> void:
	var sk := get_skeleton()
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _last) / 1000.0, 0.0, 0.1)
	_last = now
	_t += dt
	_greet += dt
	_talk = move_toward(_talk, 1.0 if talking else 0.0, dt * 2.5)
	var breath := sin(_t * 1.7)
	_turn(sk, "Spine", Quaternion(Vector3.RIGHT, deg_to_rad(5.0 + 0.8 * breath)))
	_turn(sk, "Chest", Quaternion(Vector3.UP, deg_to_rad(1.5 * sin(_t * 0.45))))

	var want := Vector2(0.25 * sin(_t * 0.31) * sin(_t * 0.13), 0.04)
	var head := sk.find_bone("Head")
	if look_target != null:
		var d: Vector3 = sk.global_transform.affine_inverse() * (look_target as Vector3) - sk.get_bone_global_pose(head).origin
		want = Vector2(clampf(atan2(d.x, d.z), -0.9, 0.9), clampf(atan2(-d.y, Vector2(d.x, d.z).length()), -0.35, 0.35))
	_look = _look.lerp(want, 1.0 - exp(-6.0 * dt))
	var nod := 0.0
	if _greet < 0.9:
		nod = 0.24 * sin(_greet / 0.9 * PI)
	for b: String in ["Neck", "Head"]:
		_turn(sk, b, Quaternion(Vector3.UP, _look.x * 0.5) * Quaternion(Vector3.RIGHT, (_look.y + nod) * 0.5))

	var wave := smoothstep(0.0, 0.35, _greet) * (1.0 - smoothstep(1.1, 1.6, _greet))
	for side: String in ["L", "R"]:
		var sx := 1.0 if side == "L" else -1.0
		var pos := Vector3(sx * 0.17, 1.1, 0.31)
		var dir := Vector3(-sx * 0.35, -0.12, 1.0)
		var palm := Vector3.DOWN
		if side == "R":
			var gest := Vector3(-0.27 + 0.035 * sin(_t * 3.1), 1.36 + 0.05 * sin(_t * 4.3), 0.38 + 0.025 * sin(_t * 2.2))
			var k := smoothstep(0.0, 1.0, _talk) * (0.55 + 0.45 * sin(_t * 0.9) * sin(_t * 0.9))
			pos = pos.lerp(gest, k)
			dir = dir.lerp(Vector3(0.2, 0.3, 1.0), k)
			palm = palm.lerp(Vector3(0.5, 0.85, 0.0), k)
			pos = pos.lerp(Vector3(-0.4 + 0.04 * sin(_t * 9.0), 1.52, 0.3), wave)
			dir = dir.lerp(Vector3(0.0, 1.0, 0.25), wave)
			palm = palm.lerp(Vector3(0.1, 0.0, 1.0), wave)
		_arm(sk, side, pos, Vector3(sx * 0.2, -0.5, -0.85), dir.normalized(), palm.normalized(), sx)


func _turn(sk: Skeleton3D, bone_name: String, q: Quaternion) -> void:
	var b := sk.find_bone(bone_name)
	_set_basis(sk, b, Basis(q) * sk.get_bone_global_pose(b).basis.orthonormalized())


func _set_basis(sk: Skeleton3D, bone: int, gb: Basis) -> void:
	var p := sk.get_bone_parent(bone)
	var pb := sk.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis()
	sk.set_bone_pose_rotation(bone, (pb.inverse() * gb).get_rotation_quaternion())


func _aim_bone(sk: Skeleton3D, bone: int, child: int, to: Vector3) -> void:
	var g := sk.get_bone_global_pose(bone)
	var from := (sk.get_bone_global_pose(child).origin - g.origin).normalized()
	var want := (to - g.origin).normalized()
	_set_basis(sk, bone, Basis(Quaternion(from, want)) * g.basis.orthonormalized())


func _arm(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3, dir: Vector3, palm: Vector3, sx: float) -> void:
	var up := sk.find_bone("UpperArm." + side)
	var low := sk.find_bone("LowerArm." + side)
	var hand := sk.find_bone("Hand." + side)
	var s := sk.get_bone_global_pose(up).origin
	var a := s.distance_to(sk.get_bone_global_pose(low).origin)
	var b := sk.get_bone_global_pose(low).origin.distance_to(sk.get_bone_global_pose(hand).origin)
	var d := clampf(s.distance_to(target), absf(a - b) + 0.01, a + b - 0.005)
	var axis := (target - s).normalized()
	var perp := (pole - axis * pole.dot(axis)).normalized()
	var c := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	_aim_bone(sk, up, low, s + (axis * c + perp * sqrt(1.0 - c * c)) * a)
	_aim_bone(sk, low, hand, s + axis * d)
	# кисть: пальцы по dir, ладонь в сторону palm (в позе покоя ладони смотрят к телу)
	var palm_local := sk.get_bone_global_rest(hand).basis.orthonormalized().inverse() * Vector3(-sx, 0.0, 0.0)
	var cur := sk.get_bone_global_pose(hand).basis.orthonormalized()
	var nb := Basis(Quaternion(cur.y.normalized(), dir)) * cur
	var n := nb * palm_local
	n = (n - dir * n.dot(dir)).normalized()
	var w := (palm - dir * palm.dot(dir)).normalized()
	_set_basis(sk, hand, Basis(dir, n.signed_angle_to(w, dir)) * nb)
