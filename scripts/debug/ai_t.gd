extends SceneTree
## ИИ врагов: посты, обнаружение, стрельба, поиск, смерть, возрождение игрока. -- <папка>
var _dir := ""
var _fail := 0
var _player: CharacterBody3D
var _e: CharacterBody3D
var _e2: CharacterBody3D
var _cam: Camera3D

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_player = level.get_node("Player")
	_e = level.get_node("EnemyEgregor")
	_e2 = level.get_node("EnemyMedium")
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
	(_player.get_node("SpringArm3D/Camera3D") as Camera3D).current = true

func _state(e: Node) -> int:
	return int(e.get("state"))

func _aim_error(e: Node3D) -> float:
	var gun := e.get("_gun") as Node3D
	var f := -gun.global_transform.basis.z
	var t := _player.global_position - e.global_position
	return rad_to_deg(absf(Vector2(f.x, f.z).angle_to(Vector2(t.x, t.z))))

func _place(dist: float, side: float = 0.0) -> void:
	var fwd := (-Vector3(_e.global_position.x, 0, _e.global_position.z)).normalized()
	var p := _e.global_position + fwd * dist + fwd.cross(Vector3.UP) * side
	_player.global_position = p + Vector3.UP * 0.6
	_player.velocity = Vector3.ZERO

func _run() -> void:
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.fov = 45.0
	await _wait(5.0)
	_ok(_state(_e) == 0 and _state(_e2) == 0, "враги на постах, от лагеря игрока не видят")
	_ok(float(_player.get("health")) == 100.0, "у старта по игроку не стреляют")
	_ok(_e.get("_gun") != null, "у врага есть автомат")
	var p := _e.global_position
	var front := Vector3(sin(_e.get_node("Pivot").rotation.y), 0, cos(_e.get_node("Pivot").rotation.y))
	var side := front.cross(Vector3.UP)
	await _view("a1_guard", p + front * 3.2 + side * 1.2 + Vector3.UP * 1.5, p + Vector3.UP * 1.0)
	_place(16.0)
	await _wait(0.45)
	_ok(_state(_e) == 1 or _state(_e) == 2, "замечает игрока: состояние %d" % _state(_e))
	await _wait(2.2)
	_ok(_state(_e) == 2, "вступает в бой: состояние %d" % _state(_e))
	print("SCRIPT info ошибка наведения ствола, град: ", snappedf(_aim_error(_e), 0.1), " дистанция ", snappedf(_e.global_position.distance_to(_player.global_position), 0.1))
	_ok(_aim_error(_e) < 6.0, "ствол смотрит на игрока")
	front = (_player.global_position - _e.global_position).normalized()
	side = front.cross(Vector3.UP).normalized()
	p = _e.global_position
	await _view("a2_aim_side", p + side * 3.4 + front * 0.6 + Vector3.UP * 1.5, p + Vector3.UP * 1.1)
	await _view("a3_aim_front", p + front * 3.0 + side * 0.9 + Vector3.UP * 1.5, p + Vector3.UP * 1.1)
	_player.set("health", 100.0)
	var hp0 := 100.0
	await _wait(6.0)
	var lost := hp0 - float(_player.get("health"))
	print("SCRIPT info урон за 6 с боя: ", lost, " второй враг: состояние ", _state(_e2))
	_ok(lost > 0.0 and lost < 95.0, "стреляет и попадает не слишком сильно")
	# игрок пропал из виду
	_player.set("health", 100.0)
	var last := _player.global_position
	_player.global_position = Vector3(80, 1, 80)
	for i in 16:   # из-за укрытия он сперва выглянет и только потом пойдёт искать
		if _state(_e) == 3:
			break
		await _wait(0.5)
	_ok(_state(_e) == 3, "потерял из виду — ищет: состояние %d" % _state(_e))
	var d0 := _e.global_position.distance_to(last)
	await _wait(3.0)
	_ok(_e.global_position.distance_to(last) < d0 - 2.0, "идёт к последнему месту: %.1f -> %.1f" % [d0, _e.global_position.distance_to(last)])
	var walk_p := _e.global_position
	front = Vector3(sin(_e.get_node("Pivot").rotation.y), 0, cos(_e.get_node("Pivot").rotation.y))
	await _view("a4_search", walk_p + front.cross(Vector3.UP) * 3.6 + Vector3.UP * 1.5, walk_p + Vector3.UP * 1.0)
	# раненый и убитый
	var chest := _e.global_position + Vector3.UP * 1.2
	_e.call("apply_hit", 20.0, chest, Vector3.BACK)
	_ok(float(_e.get("health")) == 130.0 and _state(_e) == 1, "ранение поднимает тревогу")
	_e.set("respawn_time", 4.0)
	_e.call("apply_hit", 500.0, chest, Vector3.BACK)
	await _wait(2.0)
	_ok(bool(_e.get("_dead")) and not (_e.get("_gun") as Node3D).visible, "убит, автомат выпал")
	var corpse := _e.global_position
	await _view("a5_dead", corpse + Vector3(2.5, 2.2, 2.5), corpse + Vector3.UP * 0.4)
	await _wait(3.0)
	_ok(not bool(_e.get("_dead")) and _state(_e) == 0 and _e.global_position.distance_to(p) < 3.0 and (_e.get("_gun") as Node3D).visible, "возродился на посту")
	# шум выстрела
	_e.call("hear_noise", _e.global_position + Vector3(0, 0, 25), 38.0)
	_ok(_state(_e) == 3, "слышит выстрел и идёт проверять")
	_e.call("reset_ai")
	# настоящий выстрел игрока
	var inv := _player.get_node("Inventory") as Inventory
	var ak := load("res://resources/items/ak74.tres") as Weapon
	inv.dev_equip(inv.target_slot_for(ak), ak)
	var ctl := _player.get_node("WeaponController")
	_place(30.0, 14.0)
	ctl.call("equip", ak)
	await _wait(0.8)
	_e.call("reset_ai")
	if ctl.get("current") != null:
		ctl.call("_fire_bullet")
		_ok(_state(_e) == 3, "выстрел игрока слышен врагу: состояние %d" % _state(_e))
	else:
		_ok(false, "автомат не экипирован")
	# гибель и возрождение игрока
	_place(14.0)
	await _wait(1.0)
	_player.call("take_damage", 1000.0, true)
	await _wait(1.2)
	_ok(float(_player.get("health")) == 0.0, "игрок погиб")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir + "/a6_death.png")
	var dp := _player.global_position
	Input.action_press("move_forward")
	await _wait(0.6)
	Input.action_release("move_forward")
	_ok(_player.global_position.distance_to(dp) < 0.3, "мёртвый не ходит")
	await _wait(3.0)
	_ok(float(_player.get("health")) == 100.0 and _player.global_position.length() < 2.0, "возрождение у старта")
	_ok(_state(_e) == 0 and _e.global_position.distance_to(p) < 3.0 and float(_e.get("health")) == 150.0, "враги вернулись на посты")
	_ok(ctl.get("current") != null, "оружие снова в руках")
	# дальний бой: игрок в 27 м, враг сам подходит; второй враг вблизи
	ctl.call("holster")
	_place(27.0)
	_e.call("hear_noise", _player.global_position, 38.0)
	var far0 := _e.global_position.distance_to(_player.global_position)
	for i in 16:
		await _wait(0.5)
		_player.set("health", 100.0)
	print("SCRIPT info подход: %.1f -> %.1f, состояние %d, y=%.2f на полу=%s" % [far0, _e.global_position.distance_to(_player.global_position), _state(_e), _e.global_position.y, _e.is_on_floor()])
	_ok(_e.global_position.distance_to(_player.global_position) < 25.0 and _state(_e) == 2, "сближается до дистанции боя")
	_ok(_e2.is_on_floor() and _e.is_on_floor(), "враги стоят на земле")
	var q := _e2.global_position
	var f2 := Vector3(sin(_e2.get_node("Pivot").rotation.y), 0, cos(_e2.get_node("Pivot").rotation.y))
	await _view("a7_medium", q + f2 * 2.8 + f2.cross(Vector3.UP) * 1.8 + Vector3.UP * 1.5, q + Vector3.UP * 1.1)
	print("SCRIPT итог: ошибок ", _fail)
	quit()
