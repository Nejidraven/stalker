extends SceneTree
## Торговец: подсказка, разговор, покупка, продажа, выход. -- <папка>
var _dir := ""
var _fail := 0
var _level: Node
var _player: Node3D
var _trader: Node3D

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	_level = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(_level)
	current_scene = _level
	_run.call_deferred()

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fail += 1
	print("SCRIPT ", "PASS " if cond else "FAIL ", what)

func _wait(s: float) -> void:
	await create_timer(s, true).timeout

func _shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir + "/" + n + ".png")

func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame

func _click(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	root.push_input(m, true)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)
		await process_frame

func _run() -> void:
	_player = _level.get_node("Player")
	_trader = _level.get_node("Trader")
	for n in ["EnemyEgregor", "EnemyMedium"]:
		_level.get_node(n).set("ai_enabled", false)
	var cam := Camera3D.new()
	_level.add_child(cam)
	await _wait(1.0)
	_player.global_position = _trader.to_global(Vector3(3.0, 0.3, 6.0))
	await _wait(0.5)
	cam.global_position = _trader.to_global(Vector3(2.2, 2.1, 4.2))
	cam.look_at(_trader.to_global(Vector3(0, 1.2, 0)))
	cam.make_current()
	await _wait(0.4)
	await _shot("t1_camp")
	cam.global_position = _trader.to_global(Vector3(1.7, 1.7, 0.5))
	cam.look_at(_trader.to_global(Vector3(0, 1.15, 0.25)))
	await _shot("t2_side")
	cam.global_position = _trader.to_global(Vector3(0.5, 1.75, 2.1))
	cam.look_at(_trader.to_global(Vector3(0, 1.15, 0.2)))
	_trader.set_process(false)
	await _wait(0.4)
	await _shot("t2_front")
	cam.global_position = _trader.to_global(Vector3(0.0, 1.75, -1.7))
	cam.look_at(_trader.to_global(Vector3(0, 1.2, 0.2)))
	await _shot("t2_back")
	cam.global_position = _trader.to_global(Vector3(0.0, 1.55, 1.25))
	cam.look_at(_trader.to_global(Vector3(0, 1.1, 0.3)))
	await _shot("t2_hands")
	_trader.get("anim").set("talking", true)
	await _wait(1.6)
	await _shot("t2_talk")
	_trader.get("anim").set("talking", false)
	_trader.set_process(true)
	(_player.get_node("SpringArm3D/Camera3D") as Camera3D).make_current()
	_player.global_position = _trader.to_global(Vector3(0, 0.1, 1.35))
	await _wait(1.0)
	var hud := _level.get_node("HUD") as CanvasLayer
	await _shot("t3_prompt")
	var e := InputEventAction.new()
	e.action = "interact"
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(0.4)
	var ui := _trader.get("_ui") as CanvasLayer
	_ok(ui != null and ui.visible and paused, "F открывает разговор")
	_ok(not _player.visible and not hud.visible, "игрок и HUD скрыты в разговоре")
	await _wait(2.0)
	await _shot("t4_dialog")
	await _key(KEY_2)
	await _wait(0.5)
	_ok(ui.get("_node") == "zone", "клавиша 2 ведёт к вопросу о месте")
	await _key(KEY_3)
	await _wait(0.3)
	await _click((ui.get("_buttons") as Array)[0])
	await _wait(0.5)
	_ok(ui.get("_trading") == true, "щелчок мышью открывает торговлю")
	var inv: Inventory = _player.get_node("Inventory")
	var money := inv.money
	ui.call("buy", "bandage", false)
	ui.call("buy", "ammo_545", false)
	await _wait(0.3)
	_ok(inv.money == money - 60 - 80 and inv.get_count(&"bandage") == 1 and inv.get_count(&"ammo_545") == 10, "покупка: деньги %d" % inv.money)
	money = inv.money
	ui.call("buy", "machine_gun", false)
	await _wait(0.3)
	_ok(inv.money == money and inv.get_count(&"machine_gun") == 0, "без денег не продаёт")
	for i in inv.slots.size():
		if not inv.is_slot_empty(i) and (inv.slots[i]["item"] as Item).id == &"bandage":
			ui.call("sell", i, false)
			break
	await _wait(0.3)
	_ok(inv.money == money + 30 and inv.get_count(&"bandage") == 0 and _trader.get("stock")["bandage"] == 10, "продажа за половину цены")
	await _shot("t5_trade")
	await _key(KEY_TAB)
	await _wait(0.3)
	_ok(ui.visible and ui.get("_trading") == false, "Tab из торговли возвращает к разговору")
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	_ok(not ui.visible and not paused and _player.visible and hud.visible, "Esc закрывает разговор")
	_ok(root.get_camera_3d() == _player.get_node("SpringArm3D/Camera3D"), "камера игрока вернулась")
	print("SCRIPT итог: ошибок ", _fail)
	quit()
