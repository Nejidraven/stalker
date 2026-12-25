extends RefCounted
## Рэгдолл для любого персонажа с Skeleton3D (риг игрока): кости становятся физическими телами и падают
## под действием гравитации и удара. Использование:
##   Ragdoll.start(skeleton, точка_попадания, импульс)   — при смерти
##   Ragdoll.stop(skeleton)                              — вернуть скелет под управление анимации

# [кость, дочерняя кость для направления (или ""), радиус, длина если нет дочерней, масса, swing°, twist°]
const BONES := [
	["Hips", "Spine", 0.13, 0.0, 10.0, 0, 0],
	["Spine", "Chest", 0.12, 0.0, 6.0, 22, 9],
	["Chest", "Neck", 0.14, 0.0, 12.0, 22, 9],
	["Neck", "Head", 0.05, 0.0, 4.0, 35, 12],
	["Head", "", 0.10, 0.22, 5.0, 35, 15],
	["UpperArm.L", "LowerArm.L", 0.045, 0.0, 3.5, 70, 18],
	["LowerArm.L", "Hand.L", 0.04, 0.0, 3.0, 60, 9],
	["Hand.L", "", 0.04, 0.1, 2.0, 40, 9],
	["UpperArm.R", "LowerArm.R", 0.045, 0.0, 3.5, 70, 18],
	["LowerArm.R", "Hand.R", 0.04, 0.0, 3.0, 60, 9],
	["Hand.R", "", 0.04, 0.1, 2.0, 40, 9],
	["UpperLeg.L", "LowerLeg.L", 0.075, 0.0, 8.0, 48, 12],
	["LowerLeg.L", "Foot.L", 0.06, 0.0, 5.0, 60, 6],
	["Foot.L", "Toes.L", 0.045, 0.0, 2.5, 30, 6],
	["UpperLeg.R", "LowerLeg.R", 0.075, 0.0, 8.0, 48, 12],
	["LowerLeg.R", "Foot.R", 0.06, 0.0, 5.0, 60, 6],
	["Foot.R", "Toes.R", 0.045, 0.0, 2.5, 30, 6],
]
const LAYER := 1 << 6   # тела рэгдолла: сталкиваются только с миром (слой 1), не мешают игроку и пулям


static func start(skeleton: Skeleton3D, hit_point: Vector3, impulse: Vector3) -> void:
	stop(skeleton)
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "RagdollSim"
	skeleton.add_child(sim)
	var bodies: Array[PhysicalBone3D] = []
	for def in BONES:
		var bi := skeleton.find_bone(def[0])
		if bi < 0:
			continue
		var rest := skeleton.get_bone_global_rest(bi)
		var ci := skeleton.find_bone(def[1]) if def[1] != "" else -1
		var dir_w := Vector3.UP * 0.1
		var length := float(def[3])
		if ci >= 0:
			dir_w = skeleton.get_bone_global_rest(ci).origin - rest.origin
			length = maxf(dir_w.length(), 0.08)
		else:
			var par := skeleton.get_bone_parent(bi)
			if par >= 0:
				dir_w = rest.origin - skeleton.get_bone_global_rest(par).origin
		dir_w = dir_w.normalized()
		var dir := (rest.basis.inverse() * dir_w).normalized()
		var radius := float(def[2])
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + String(def[0])
		sim.add_child(pb)
		pb.bone_name = def[0]
		var shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length, radius * 2.0 + 0.01)
		shape.shape = cap
		var q := Quaternion(Vector3.UP, dir) if absf(dir.dot(Vector3.UP)) < 0.9999 else (Quaternion.IDENTITY if dir.y > 0.0 else Quaternion(Vector3.RIGHT, PI))
		shape.transform = Transform3D(Basis(q), dir * length * 0.5)
		pb.add_child(shape)
		pb.mass = float(def[4])
		pb.collision_layer = LAYER
		pb.collision_mask = 1
		# труп не должен взаимодействовать ни с игроком, ни с другими персонажами (только с миром)
		for other in _characters(skeleton):
			pb.add_collision_exception_with(other)
			other.add_collision_exception_with(pb)
		pb.linear_damp = 0.4
		pb.angular_damp = 4.0
		pb.friction = 0.9
		if def[5] == 0:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", float(def[5]))
			# мягкая коррекция лимитов сустава: стандартные значения (bias 0.3) выстреливали труп на несколько метров
			pb.set("joint_constraints/bias", 0.1)
			pb.set("joint_constraints/softness", 1.0)
			pb.set("joint_constraints/relaxation", 1.0)
			pb.set("joint_constraints/twist_span", float(def[6]))
			# ось кручения конусного сустава (X) направляем вдоль кости
			var ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			var z := dir.cross(ref).normalized()
			var y := z.cross(dir)
			pb.joint_offset = Transform3D(Basis(dir, y, z), Vector3.ZERO)
		bodies.append(pb)
	sim.physical_bones_start_simulation()
	var guard := Guard.new()
	guard.bones = bodies
	sim.add_child(guard)
	# удар: основной импульс в ближайшую к точке попадания кость, остальным немного
	var nearest: PhysicalBone3D = null
	var best := 1e9
	for pb in bodies:
		var d := pb.global_position.distance_to(hit_point)
		if d < best:
			best = d
			nearest = pb
	for pb in bodies:
		pb.apply_central_impulse(impulse * (1.0 if pb == nearest else 0.25))


static func stop(skeleton: Skeleton3D) -> void:
	for child in skeleton.get_children():
		if child is PhysicalBoneSimulator3D:
			(child as PhysicalBoneSimulator3D).physical_bones_stop_simulation()
			skeleton.remove_child(child)
			child.queue_free()
	skeleton.reset_bone_poses()


## Все тела-персонажи сцены (игрок и враги), кроме самого трупа
static func _characters(skeleton: Skeleton3D) -> Array[PhysicsBody3D]:
	var out: Array[PhysicsBody3D] = []
	var tree := skeleton.get_tree()
	for n in tree.get_nodes_in_group("player"):
		if n is PhysicsBody3D:
			out.append(n)
	var stack: Array[Node] = [tree.current_scene if tree.current_scene != null else tree.root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CharacterBody3D and not out.has(n) and not n.is_ancestor_of(skeleton):
			out.append(n)
		for c in n.get_children():
			if not (c is Skeleton3D):
				stack.append(c)
	return out


## Страховка: скорость костей ограничена, чтобы случайный контакт не выбрасывал и не растягивал труп
class Guard extends Node:
	var bones: Array[PhysicalBone3D] = []
	var age: float = 0.0

	func _physics_process(delta: float) -> void:
		age += delta
		for pb in bones:
			if not is_instance_valid(pb):
				continue
			var max_lin := 9.0 if age < 0.4 else 6.0
			if pb.linear_velocity.length() > max_lin:
				pb.linear_velocity = pb.linear_velocity.normalized() * max_lin
			if pb.angular_velocity.length() > 14.0:
				pb.angular_velocity = pb.angular_velocity.normalized() * 14.0
