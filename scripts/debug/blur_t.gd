extends SceneTree
## Дальний план при разных настройках. -- <папка>
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_run.call_deferred(level)

func _shot(n: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/" + n + ".png")

func _run(level: Node) -> void:
	for n in ["EnemyEgregor", "EnemyMedium"]:
		level.get_node(n).set("ai_enabled", false)
	(level.get_node("HUD") as CanvasLayer).visible = false
	await create_timer(1.0).timeout
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.fov = 70
	cam.global_position = Vector3(0, 1.9, 4)
	cam.look_at(Vector3(-4, 1.0, -30))
	cam.current = true
	var env := (level.get_node("WorldEnvironment") as WorldEnvironment).environment
	await _shot("a_now")
	env.fog_enabled = false
	await _shot("b_nofog")
	root.mesh_lod_threshold = 0.0
	root.msaa_3d = Viewport.MSAA_4X
	root.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	await _shot("c_nofog_lod_aa")
	print("SCRIPT win=", root.size, " vis=", root.get_visible_rect().size, " screen=", DisplayServer.screen_get_size())
	quit()
