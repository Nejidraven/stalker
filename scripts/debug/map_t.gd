extends SceneTree
## Карта КПК: мышь, метки, набор текста, ползание убрано. -- <папка>
var _dir := ""
var _fail := 0
var _player: CharacterBody3D
var _pda: Node
var _ui: Control

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_player = level.get_node("Player")
	_run.call_deferred()

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fail += 1
	print("SCRIPT ", "PASS " if cond else "FAIL ", what)

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _key(code: int, ch: int = 0) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code as Key
		e.physical_keycode = code as Key
		e.unicode = ch if pressed else 0
		e.pressed = pressed
		root.push_input(e)

func _text(t: String) -> void:
	for i in t.length():
		var c := t.unicode_at(i)
		_key(KEY_A, c)

func _move_to(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.screen_relative = p - (_ui.get("_cursor") as Vector2)
	root.push_input(e)

func _btn(b: int, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b as MouseButton
	e.pressed = pressed
	root.push_input(e)

func _click(b: int) -> void:
	_btn(b, true)
	_btn(b, false)

func _shot(name: String, device_only: bool = true) -> void:
	await _wait(0.2)
	await RenderingServer.frame_post_draw
	var tex: Texture2D = (_pda.get("_viewport") as SubViewport).get_texture() if device_only else root.get_texture()
	tex.get_image().save_png(_dir + "/" + name + ".png")

func _map(x: float, z: float) -> Vector2:
	return _ui.call("_world_to_map", Vector2(x, z))

func _run() -> void:
	await _wait(1.0)
	_pda = _player.get_node("Pda")
	_ui = _pda.get("_ui")
	_pda.set("marks_path", "user://pda_marks_test.json")
	(_pda.get("marks") as Array).clear()
	_ok(not InputMap.has_action("prone"), "нет действия ползания")
	_ok(not _player.has_method("is_prone"), "нет методов ползания")
	_ok(float(_player.get("max_stamina")) == 100.0 and float(_player.get("stamina")) == 100.0, "выносливость 100")
	_key(KEY_T)
	await _wait(2.4)
	_ok(int(_pda.get("state")) == 2, "КПК поднят")
	_key(KEY_3)
	await _wait(0.4)
	_ok(bool(_ui.call("map_open")), "открыта карта")
	var arm := _player.get_node("SpringArm3D") as Node3D
	var rot := arm.rotation
	var cur: Vector2 = _ui.get("_cursor")
	_move_to(cur + Vector2(130, -60))
	await _wait(0.1)
	_ok(arm.rotation.is_equal_approx(rot), "мышь на карте не крутит камеру")
	_ok((_ui.get("_cursor") as Vector2).distance_to(cur + Vector2(130, -60)) < 1.0, "курсор двигается")
	_move_to(_map(10, 4))
	await _shot("m1_hover_anom")
	var hit: Dictionary = _ui.call("_map_pick", _ui.get("_cursor"))
	_ok(String(hit.get("type", "")) == "anom", "под курсором аномалия")
	# метка 1: тайник
	_move_to(_map(-12, -20))
	_click(MOUSE_BUTTON_RIGHT)
	_ok(bool(_pda.call("is_typing")), "ПКМ открывает ввод метки")
	var pos0 := _player.global_position
	Input.action_press("move_forward")
	Input.action_press("jump")
	_text("Тайник под деревом: патроны и бинты")
	_key(KEY_T, 1077)
	_key(KEY_BACKSPACE)
	_key(KEY_TAB)
	await _wait(0.5)
	Input.action_release("move_forward")
	Input.action_release("jump")
	_ok(_player.global_position.distance_to(pos0) < 0.05, "при наборе текста персонаж стоит")
	_ok(int(_pda.get("state")) == 2, "T при наборе не убирает КПК")
	await _shot("m2_edit")
	_key(KEY_ENTER)
	var marks: Array = _pda.get("marks")
	_ok(marks.size() == 1 and int(marks[0]["kind"]) == 1 and String(marks[0]["text"]) == "Тайник под деревом: патроны и бинты", "метка сохранена: %s" % str(marks))
	# метка 2: цель
	_move_to(_map(18, -30))
	_click(MOUSE_BUTTON_RIGHT)
	for i in 3:
		_key(KEY_TAB)
	_text("Дойти сюда")
	_key(KEY_ENTER)
	_ok(marks.size() == 2 and int(marks[1]["kind"]) == 3, "вторая метка — цель")
	# отмена
	_move_to(_map(5, 20))
	_click(MOUSE_BUTTON_RIGHT)
	_text("черновик")
	_key(KEY_ESCAPE)
	_ok(marks.size() == 2 and not bool(_pda.call("is_typing")), "Esc отменяет ввод")
	# выбор щелчком
	_move_to(_map(-12, -20))
	_click(MOUSE_BUTTON_LEFT)
	_ok(int(_ui.get("_sel")) == 0, "щелчок выбирает метку")
	_move_to(Vector2(200, 180))
	await _shot("m3_selected")
	# перетаскивание
	var before: Vector2 = _ui.call("_view_center")
	_move_to(Vector2(300, 300))
	_btn(MOUSE_BUTTON_LEFT, true)
	_move_to(Vector2(400, 330))
	_btn(MOUSE_BUTTON_LEFT, false)
	var after: Vector2 = _ui.call("_view_center")
	_ok(after.x < before.x - 5.0 and not bool(_ui.get("_map_follow")), "перетаскивание двигает карту: %s -> %s" % [before, after])
	_ok(int(_ui.get("_sel")) == 0, "перетаскивание не сбрасывает выбор")
	var h0: float = _ui.get("_map_half")
	var anchor: Vector2 = _ui.call("_map_to_world", _ui.get("_cursor"))
	_click(MOUSE_BUTTON_WHEEL_UP)
	_ok(float(_ui.get("_map_half")) < h0, "колесо приближает")
	_ok((_ui.call("_map_to_world", _ui.get("_cursor")) as Vector2).distance_to(anchor) < 0.5, "масштаб вокруг курсора")
	for i in 3:
		_click(MOUSE_BUTTON_WHEEL_DOWN)
	_move_to(Vector2(700, 200))
	await _shot("m4_panned")
	_move_to((_ui.call("_map_buttons") as Array)[2]["rect"].get_center())
	_click(MOUSE_BUTTON_LEFT)
	_ok(bool(_ui.get("_map_follow")), "кнопка «Ко мне»")
	_key(KEY_UP)
	_ok(not bool(_ui.get("_map_follow")), "стрелки двигают карту")
	_key(KEY_C)
	_ok(bool(_ui.get("_map_follow")), "C возвращает к игроку")
	await _shot("m5_in_hand", false)
	# сохранение и удаление
	_pda.call("load_marks")
	_ok((_pda.get("marks") as Array).size() == 2, "метки читаются из файла")
	marks = _pda.get("marks")
	_move_to(_map(-12, -20))
	_key(KEY_X)
	_ok(marks.size() == 1 and int(marks[0]["kind"]) == 3, "X удаляет метку под курсором")
	_key(KEY_T)
	await _wait(1.0)
	_ok(int(_pda.get("state")) == 0, "T убирает КПК")
	var rot2 := arm.rotation
	var mm := InputEventMouseMotion.new()
	mm.screen_relative = Vector2(60, 0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	root.push_input(mm)
	await _wait(0.1)
	print("SCRIPT info mouse_mode=", Input.mouse_mode, " поворот после КПК: ", not arm.rotation.is_equal_approx(rot2))
	arm.rotation.y = -0.45
	await _shot("m6_compass", false)
	# приседание осталось
	Input.action_press("crouch")
	await _wait(0.6)
	_ok(absf((_player.get_node("CollisionShape3D").shape as CapsuleShape3D).height - 1.38) < 0.02, "приседание работает")
	Input.action_release("crouch")
	await _wait(0.6)
	_ok(absf((_player.get_node("CollisionShape3D").shape as CapsuleShape3D).height - 1.8) < 0.02, "встаёт обратно")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(2.0)
	_ok(float(_player.get("stamina")) < 95.0 and float(_player.get("stamina")) > 75.0, "бег тратит выносливость: %s" % _player.get("stamina"))
	Input.action_release("move_forward")
	Input.action_release("sprint")
	DirAccess.remove_absolute("user://pda_marks_test.json")
	print("SCRIPT итог: ошибок ", _fail)
	quit()
