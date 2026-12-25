extends SceneTree
## Дальний враг крупным планом при разных настройках. -- <папка>
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_run.call_deferred(level)

func _run(level: Node) -> void:
	var e := level.get_node("EnemyMedium") as Node3D
	for n in ["EnemyEgregor", "EnemyMedium"]:
		level.get_node(n).set("ai_enabled", false)
	(level.get_node("HUD") as CanvasLayer).visible = false
	await create_timer(1.0).timeout
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.fov = 70
	for dist: float in [15.0, 35.0]:
		cam.global_position = e.global_position + Vector3(0, 1.7, dist)
		cam.look_at(e.global_position + Vector3(0, 1.0, 0))
		cam.current = true
		for v: Array in [["a", 1.0, Viewport.MSAA_2X], ["b", 0.0, Viewport.MSAA_2X], ["c", 0.0, Viewport.MSAA_4X]]:
			root.mesh_lod_threshold = v[1]
			root.msaa_3d = v[2]
			for i in 12:
				await process_frame
			await RenderingServer.frame_post_draw
			var at := Vector2i(cam.unproject_position(e.global_position + Vector3(0, 1.0, 0)))
			var half := Vector2i(30, 45) if dist > 20.0 else Vector2i(65, 100)
			var img := root.get_texture().get_image().get_region(Rect2i(at - half, half * 2))
			img.resize(260, 400, Image.INTERPOLATE_NEAREST)
			img.save_png(OS.get_cmdline_user_args()[0] + "/%s%d.png" % [v[0], int(dist)])
	quit()
