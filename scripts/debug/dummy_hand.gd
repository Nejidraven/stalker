extends SceneTree
## Отладка: кисти болванчиков крупным планом. Запуск: --script res://scripts/debug/dummy_hand.gd -- <папка>
var _t := 0.0
var _out := "."
var _cam: Camera3D
var _step := 0
var _shots: Array = []
func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.fov = 35.0
func _find_sk(n: Node) -> Skeleton3D:
	return n.find_child("Skeleton3D", true, false) as Skeleton3D
func _process(delta: float) -> bool:
	_t += delta
	if _t < 1.5:
		return false
	if _shots.is_empty():
		for nm in ["EnemyEgregor", "EnemyMedium"]:
			var e: Node3D = root.find_child(nm, true, false) as Node3D
			if e == null:
				continue
			var sk := _find_sk(e)
			for side in ["L", "R"]:
				var bi := sk.find_bone("Hand." + side)
				var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(bi).origin
				var sx := 1.0 if side == "R" else -1.0
				var fwd: Vector3 = e.global_transform.basis.z
				var rt: Vector3 = e.global_transform.basis.x
				_shots.append([nm + "_" + side + "_out", p + rt * 0.55 * sx * 1.0 + Vector3(0, 0.05, 0), p])
				_shots.append([nm + "_" + side + "_front", p - fwd * 0.6 + Vector3(0, 0.1, 0), p])
				_shots.append([nm + "_" + side + "_back", p + fwd * 0.6 + Vector3(0, 0.1, 0), p])
			_shots.append([nm + "_body", e.global_position + Vector3(1.8, 1.2, -2.2), e.global_position + Vector3(0, 0.9, 0)])
		print("shots ", _shots.size())
	if _step < _shots.size():
		var s: Array = _shots[_step]
		_cam.global_position = s[1]
		_cam.look_at(s[2], Vector3.UP)
		_cam.make_current()
		if _t > 1.5 + 0.35 * (_step + 1):
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, s[0]])
			_step += 1
		return false
	quit()
	return false
