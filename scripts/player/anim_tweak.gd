class_name AnimTweak
extends RefCounted
## Правки импортированных анимаций без перезаписи glb.

const WEAPON_KINDS := ["rifle", "shotgun", "machine_gun"]
const ARM_BONES := ["UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Pinky"]


static func soften_walk(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	for anim_name: StringName in ap.get_animation_list():
		var s := String(anim_name)
		if s.begins_with("fp_"):
			continue
		var anim := ap.get_animation(anim_name)
		if anim == null or anim.has_meta("walk_softened"):
			continue
		anim.set_meta("walk_softened", true)
		var bone_k := {}
		if s.begins_with("run"):
			## бег: меньше крутится таз, торс остаётся как в оригинале
			bone_k = {"Hips": 0.6}
		elif s == "walk" or s == "walk_loop" or s == "walk_knife":
			bone_k = {"Chest": 0.4, "Spine": 0.4, "Neck": 0.2, "Head": 0.2}
		elif s.begins_with("walk") or s.begins_with("aim_walk"):
			bone_k = {"Chest": 0.7, "Spine": 0.7, "Neck": 0.35, "Head": 0.35}
		elif s == "jump":
			## в прыжке слишком большой размах рук
			bone_k = {"UpperArm.L": 0.5, "UpperArm.R": 0.5, "LowerArm.L": 0.5, "LowerArm.R": 0.5}
		var carry: Animation = null
		if s.begins_with("run_"):
			var kind := s.trim_prefix("run_")
			if WEAPON_KINDS.has(kind):
				carry = ap.get_animation("walk_" + kind)
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var path := String(anim.track_get_path(t))
			var bone := path.get_slice(":", 1) if ":" in path else ""
			if bone == "" or anim.track_get_key_count(t) == 0:
				continue
			if carry != null and _is_arm(bone):
				## бег с оружием: руки держат оружие как при ходьбе, не машут
				var ct := carry.find_track(anim.track_get_path(t), Animation.TYPE_ROTATION_3D)
				if ct >= 0 and carry.track_get_key_count(ct) > 0:
					var hold := _mean(carry, ct)
					for i in anim.track_get_key_count(t):
						anim.track_set_key_value(t, i, hold)
				continue
			var k: float = bone_k.get(bone, 1.0)
			if k >= 1.0:
				continue
			var avg := _mean(anim, t)
			for i in anim.track_get_key_count(t):
				var q2 := anim.track_get_key_value(t, i) as Quaternion
				if q2.dot(avg) < 0.0:
					q2 = -q2
				anim.track_set_key_value(t, i, avg.slerp(q2, k))


static func _is_arm(bone: String) -> bool:
	for a: String in ARM_BONES:
		if bone.begins_with(a):
			return true
	return false


static func _mean(anim: Animation, t: int) -> Quaternion:
	var n := anim.track_get_key_count(t)
	var ref := anim.track_get_key_value(t, 0) as Quaternion
	var sum := Vector4.ZERO
	for i in n:
		var q := anim.track_get_key_value(t, i) as Quaternion
		if q.dot(ref) < 0.0:
			q = -q
		sum += Vector4(q.x, q.y, q.z, q.w)
	return Quaternion(sum.x, sum.y, sum.z, sum.w).normalized()


## Убирает «задержку» на стыке цикла: у Mixamo-ходьбы первые ключи повторяют последний (поза стоит 2 кадра за круг,
## отсюда дёргание раз в шаг). Повторяющиеся ключи сразу после начала и перед концом удаляются.
static func dedupe_loop_keys(anim: Animation) -> void:
	for t in anim.get_track_count():
		var ty := anim.track_get_type(t)
		if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
			continue
		for _pass in 3:
			var n := anim.track_get_key_count(t)
			if n < 8:
				break
			if _same_key(anim, t, 0, 1, ty) and not _same_key(anim, t, 1, 2, ty):
				anim.track_remove_key(t, 1)
				continue
			if _same_key(anim, t, n - 1, n - 2, ty) and not _same_key(anim, t, n - 2, n - 3, ty):
				anim.track_remove_key(t, n - 2)
				continue
			break


static func _same_key(anim: Animation, t: int, i: int, j: int, ty: int) -> bool:
	if ty == Animation.TYPE_ROTATION_3D:
		var a := anim.track_get_key_value(t, i) as Quaternion
		var b := anim.track_get_key_value(t, j) as Quaternion
		return a.angle_to(b) < 0.0004
	return (anim.track_get_key_value(t, i) as Vector3).distance_to(anim.track_get_key_value(t, j) as Vector3) < 0.00005


const POSE_ARM_BONES := ["Shoulder", "UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Pinky"]


## Руки dst становятся статичной позой рук src (среднее по ключам): хват двумя руками из позы прицеливания.
static func copy_arm_pose(dst: Animation, src: Animation) -> void:
	for t in dst.get_track_count():
		if dst.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var path := dst.track_get_path(t)
		var bone := String(path).get_slice(":", 1) if ":" in String(path) else ""
		var arm := false
		for p: String in POSE_ARM_BONES:
			if bone.begins_with(p):
				arm = true
				break
		if not arm:
			continue
		var st := src.find_track(path, Animation.TYPE_ROTATION_3D)
		if st < 0 or src.track_get_key_count(st) == 0:
			continue
		var q := _mean(src, st)
		for i in dst.track_get_key_count(t):
			dst.track_set_key_value(t, i, q)
