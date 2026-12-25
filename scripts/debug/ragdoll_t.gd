extends SceneTree
## Отладка: рэгдолл. -- <папка> <индекс врага> <высота попадания 0..1>
var _t := 0.0
var _out := "."
var _idx := 0
var _hh := 0.5
var _cam: Camera3D
var _done := []
var _d: Node3D
var _t_die := -1.0
var _rest := {}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _idx = int(a[1]); _hh = float(a[2])
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_cam = Camera3D.new()
	root.add_child(_cam)

func _stretch() -> String:
	var sk: Skeleton3D = _d.get("_skeleton")
	var sim := sk.get_node_or_null("RagdollSim")
	if sim == null: return "no sim"
	var out := ""
	var hips: Vector3 = sim.get_node("PB_Hips").global_position
	for pb in sim.get_children():
		if pb is PhysicalBone3D:
			var d: float = (pb as Node3D).global_position.distance_to(hips)
			out += "%s:%.2f " % [pb.name.trim_prefix("PB_"), d]
	return out

func _process(delta: float) -> bool:
	_t += delta
	if _d == null:
		var l := get_nodes_in_group("enemy")
		if l.size() > _idx:
			_d = l[_idx] as Node3D
	if _d == null: return false
	if _t >= 1.0 and _t_die < 0.0:
		_t_die = _t
		var pt: Vector3 = _d.global_position + Vector3(0.0, _hh * 1.7, 0.0)
		var dirv := Vector3(0.3, 0.0, 1.0).normalized()
		_d.set("_last_dir", dirv)
		_d.call("apply_hit", 9999.0, pt, -dirv)
		print("KILLED ", _d.name)
	if _t >= 1.0:
		_cam.global_position = _d.global_position + Vector3(2.5, 1.6, 3.5)
		_cam.look_at(_d.global_position + Vector3(0, 0.5, 0), Vector3.UP)
		_cam.fov = 50.0
		_cam.make_current()
	if _t_die > 0.0 and _t - _t_die > 0.55 and _t - _t_die < 1.1:
		var sk2: Skeleton3D = _d.get("_skeleton")
		var sim2 := sk2.get_node_or_null("RagdollSim")
		if sim2 != null:
			var ss := get_root().get_world_3d().direct_space_state
			var names := {}
			var maxd := 0.0
			var hp: Vector3 = sim2.get_node("PB_Hips").global_position
			for pb in sim2.get_children():
				if pb is PhysicalBone3D:
					maxd = maxf(maxd, (pb as Node3D).global_position.distance_to(hp))
					for ch in pb.get_children():
						if ch is CollisionShape3D:
							var q := PhysicsShapeQueryParameters3D.new()
							q.shape = (ch as CollisionShape3D).shape
							q.transform = (ch as Node3D).global_transform
							q.collision_mask = 1
							for r in ss.intersect_shape(q, 8):
								var c = r["collider"]
								names[str(c.name) + "(" + c.get_class() + ")"] = pb.name
			print("F %.2f maxd=%.2f touch=%s" % [_t - _t_die, maxd, str(names)])
	if _t_die > 0.0:
		for s in [0.3, 0.7, 1.0, 1.2, 1.5, 3.0, 5.0]:
			var k := "s%.1f" % s
			if _t - _t_die >= s and not _done.has(k):
				_done.append(k)
				print("T+", s, " ", _stretch())
				root.get_texture().get_image().save_png("%s/%s.png" % [_out, k])
	if _t_die > 0.0 and _t - _t_die > 5.2:
		quit()
	return false
