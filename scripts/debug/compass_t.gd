extends SceneTree
## Значки компаса: все типы меток перед игроком. -- <папка>
var _dir := ""

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_run.call_deferred(level)

func _run(level: Node) -> void:
	var player := level.get_node("Player") as CharacterBody3D
	await create_timer(2.0).timeout
	var pda := player.get_node("Pda")
	pda.set("marks_path", "user://compass_marks_test.json")
	var marks: Array = pda.get("marks")
	marks.clear()
	var fwd := -root.get_camera_3d().global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var at := func(deg: float, dist: float) -> Vector3:
		var r := deg_to_rad(deg)
		return player.global_position + (fwd * cos(r) + right * sin(r)) * dist
	for k in 4:
		var p: Vector3 = at.call(-54.0 + 24.0 * k, 40.0)
		marks.append({"x": p.x, "z": p.z, "kind": k, "text": "тест"})
	var enemy := level.get_node("EnemyEgregor") as Node3D
	enemy.set("ai_enabled", false)
	enemy.global_position = at.call(42.0, 12.0)
	(level.get_node("ShootingRange/Target1") as Node3D).global_position = at.call(64.0, 12.0)
	var rad := level.get_tree().get_first_node_in_group("radiation_zone") as Node3D
	rad.global_position = at.call(8.0, 40.0) + Vector3.ZERO
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var w := img.get_width()
	img.get_region(Rect2i(w / 4, 0, w / 2, img.get_height() / 8)).save_png(_dir + "/compass.png")
	DirAccess.remove_absolute("user://compass_marks_test.json")
	print("SCRIPT готово ", w, "x", img.get_height())
	quit()
