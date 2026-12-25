extends SceneTree
## Мутанты: стая, фланги, укусы и толчок, смерть, трофеи. -- <папка>
var _dir := ""
var _fail := 0
var _player: CharacterBody3D
var _dogs: Array = []
var _cam: Camera3D

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_player = level.get_node("Player")
	_dogs = [level.get_node("Dog1"), level.get_node("Dog2"), level.get_node("Dog3")]
	_run.call_deferred()

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fail += 1
	print("SCRIPT ", "PASS " if cond else "FAIL ", what)

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _view(name: String, from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir + "/" + name + ".png")

func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, current_scene.get_node("Terrain").call("get_height", x, z), z)

func _run() -> void:
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.fov = 60.0
	await _wait(3.0)
	_ok(_dogs.all(func(d): return int(d.get("state")) == 0), "стая спит у логова, старт игрока не видит")
	var d0: Node3D = _dogs[0]
	await _view("d0_close", d0.global_position + d0.global_basis.x * 2.0 + d0.global_basis.z * 0.8 + Vector3.UP * 0.9, d0.global_position + Vector3.UP * 0.45)
	await _view("d1_road", _ground(-4, 16) + Vector3.UP * 9.0, _ground(-10, 38))
	await _view("d2_hangar", _ground(-12, 30) + Vector3.UP * 3.5, _ground(-20, 43) + Vector3.UP * 1.5)
	# игрок выходит к дороге
	var spot := _ground(-10, 27)
	_player.global_position = spot + Vector3.UP * 0.3
	await _wait(2.5)
	_ok(_dogs.all(func(d): return int(d.get("state")) == 2), "заметили и пошли стаей: %s" % str(_dogs.map(func(d): return d.get("state"))))
	var bites := 0
	var hp := 100.0
	var angles := 0.0
	var shot := 0
	var in_anomaly := 0
	var moved := 0.0
	var last := _player.global_position
	for i in 80:
		await _wait(0.2)
		var now := float(_player.get("health"))
		if now < hp - 5.0:
			bites += 1
		_player.set("health", 100.0)
		hp = 100.0
		moved += Vector2(_player.global_position.x - last.x, _player.global_position.z - last.z).length()
		last = _player.global_position
		var dirs: Array = _dogs.map(func(d): return (d.global_position - _player.global_position))
		for a in 3:
			angles = maxf(angles, rad_to_deg(Vector2(dirs[a].x, dirs[a].z).angle_to(Vector2(dirs[(a + 1) % 3].x, dirs[(a + 1) % 3].z))))
		for d in _dogs:
			for an: Node3D in get_nodes_in_group("anomaly"):
				if Vector2(d.global_position.x - an.global_position.x, d.global_position.z - an.global_position.z).length() < float(an.get("radius")):
					in_anomaly += 1
		if i % 16 == 8:
			shot += 1
			var p := _player.global_position
			await _view("d3_hunt%d" % shot, p + Vector3(6.0, 6.5, -6.0), p + Vector3.UP * 0.3)
	print("SCRIPT info укусов ", bites, ", игрока сдвинули на ", snappedf(moved, 0.1), " м, макс. угол между псами ", snappedf(angles, 1.0), ", заходов в аномалию ", in_anomaly)
	_ok(bites >= 2, "кусают")
	_ok(moved > 1.0, "выталкивают с места")
	_ok(angles > 90.0, "заходят с разных сторон")
	_ok(in_anomaly == 0, "сами в аномалии не лезут")
	# попадания, смерть, трофеи
	var dog: Node3D = _dogs[1]
	dog.set("tail_chance", 1.0)
	dog.set("fang_chance", 1.0)
	dog.call("apply_hit", 20.0, dog.global_position + Vector3.UP * 0.5, Vector3.BACK)
	_ok(float(dog.get("health")) == 50.0, "получает урон")
	dog.call("apply_hit", 200.0, dog.global_position + Vector3.UP * 0.5, Vector3.BACK)
	for d in _dogs:
		d.set("ai_enabled", false)
	await _wait(1.6)
	_ok(bool(dog.get("_dead")), "убит")
	var loot := get_nodes_in_group("mutant_loot")
	_ok(loot.size() == 2, "выпали хвост и клык: %d" % loot.size())
	await _view("d4_dead", dog.global_position + Vector3(1.6, 1.4, 1.6), dog.global_position + Vector3.UP * 0.15)
	var inv := _player.get_node("Inventory") as Inventory
	for item: Node in loot:
		item.call("interact", _player)
	await _wait(0.2)
	_ok(get_nodes_in_group("mutant_loot").is_empty(), "трофеи подбираются в рюкзак")
	_player.call("take_damage", 1000.0, true)
	await _wait(5.0)
	_ok(not bool(dog.get("_dead")) and int(dog.get("state")) == 0, "после гибели игрока стая вернулась")
	print("SCRIPT итог: ошибок ", _fail)
	quit()
