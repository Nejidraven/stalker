extends SceneTree
var t := 0.0
var f := 0
var pl: CharacterBody3D
var en: Node
var sk: Skeleton3D
var pbs := []
var maxv := 0.0
var maxd := 0.0
var start_pos := {}
func _initialize():
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	pl = level.get_node("Player")
	en = level.get_node("EnemyMedium")
func _physics_process(d):
	f += 1
	if f == 30:
		en.call("_die")
		sk = en.get("_skeleton")
		for c in sk.get_children():
			if c is PhysicalBoneSimulator3D:
				for b in c.get_children():
					if b is PhysicalBone3D: pbs.append(b)
		print("bones ", pbs.size())
		for b in pbs:
			b.remove_collision_exception_with(pl); pl.remove_collision_exception_with(b)
	if f > 30 and f < 150 and f % 1 == 0 and pbs.size() > 0 and f == 120:
		for b in pbs: start_pos[b] = b.global_position
	if f >= 60 and f <= 240 and pbs.size() > 0:
		# после 60 кадров (оседание) гоним игрока сквозь труп
		if f == 60:
			print("settled hips y=", pbs[0].global_position)
		if f >= 120:
			var hips: Vector3 = pbs[0].global_position
			if f == 120:
				pl.global_position = hips + Vector3(-1.5, 0, 0)
			pl.velocity = Vector3(5, 0, 0)
			pl.set("_ground_snap", 0) if false else null
		for b in pbs:
			maxv = maxf(maxv, b.linear_velocity.length())
	if f == 240:
		var disp := 0.0
		for b in pbs: disp = maxf(disp, b.global_position.distance_to(start_pos.get(b, b.global_position)))
		print("player x ", pl.global_position.x, " max linear speed ", maxv, " max displacement after f120 ", disp)
		for b in pbs: print(b.name, b.global_position, b.linear_velocity.length())
		quit()
	return false
