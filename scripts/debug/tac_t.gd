extends SceneTree
## Тактика врагов: укрытия, выглядывание, перемещение. -- <папка>
var _dir := ""
var _player: CharacterBody3D
var _e: CharacterBody3D
var _cam: Camera3D

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_player = level.get_node("Player")
	_e = level.get_node("EnemyEgregor")
	_run.call_deferred()

func _view(name: String) -> void:
	var p := _e.global_position
	var t := _player.global_position - p
	t.y = 0.0
	t = t.normalized()
	_cam.global_position = p + t * 3.2 + t.cross(Vector3.UP) * 2.4 + Vector3.UP * 2.0
	_cam.look_at(p + Vector3.UP * 1.0)
	_cam.current = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir + "/" + name + ".png")

func _run() -> void:
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.fov = 55.0
	await create_timer(3.0).timeout
	var fwd := (-Vector3(_e.global_position.x, 0, _e.global_position.z)).normalized()
	_player.global_position = _e.global_position + fwd * 17.0 + Vector3.UP * 0.8
	_player.velocity = Vector3.ZERO
	var last := -1
	var shots := {}
	var seen := {}
	var t := 0.0
	while t < 30.0:
		await create_timer(0.25).timeout
		t += 0.25
		_player.set("health", 100.0)
		var tac := int(_e.get("tactic"))
		var st := int(_e.get("state"))
		seen[tac] = true
		if tac != last:
			last = tac
			var c: Dictionary = _e.get("cover")
			print("SCRIPT info t=%.1f состояние %d тактика %d патронов %d укрытие %s" % [t, st, tac, _e.get("_mag"), "нет" if c.is_empty() else "сторона %s низкое %s" % [c["side"], c["low"]]])
		if (tac == 2 or tac == 3) and int(shots.get(tac, 0)) < 3 and absf(float(_e.get("_lean")) - (float((_e.get("cover") as Dictionary).get("side", 0.0)) if tac == 3 else 0.0)) < 0.15:
			shots[tac] = int(shots.get(tac, 0)) + 1
			await _view("tac%d_%d" % [tac, shots[tac]])
			t += 0.1
	print("SCRIPT ", "PASS" if seen.has(2) and seen.has(3) else "FAIL", " прячется и выглядывает")
	quit()
