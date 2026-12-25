extends SceneTree
## Бег врага: снимок. -- <папка>
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_run.call_deferred(level)

func _run(level: Node) -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var player: CharacterBody3D = level.get_node("Player")
	var e: CharacterBody3D = level.get_node("EnemyEgregor")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 45.0
	await create_timer(2.0).timeout
	player.global_position = Vector3(40, 1.5, 0)
	e.call("hear_noise", Vector3(8, 0, -8), 50.0)
	await create_timer(1.6).timeout
	var p := e.global_position
	var f := Vector3(sin(e.get_node("Pivot").rotation.y), 0, cos(e.get_node("Pivot").rotation.y))
	cam.global_position = p + f * 4.6 - f.cross(Vector3.UP) * 1.6 + Vector3.UP * 1.4
	cam.look_at(p + f * 0.3 + Vector3.UP * 1.0)
	cam.current = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/run.png")
	var gun := e.get("_gun") as Node3D
	print("SCRIPT автомат виден=", gun.visible, " смещение от центра ", gun.global_position - e.global_position)
	print("SCRIPT скорость ", Vector2(e.velocity.x, e.velocity.z).length(), " анимация ", (e.get("_anim") as AnimationPlayer).current_animation)
	quit()
