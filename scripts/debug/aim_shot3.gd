extends SceneTree
## Отладка: хват оружия с бронёй и без. Запуск: --script res://scripts/debug/grip_shot.gd -- <папка> <0|1 броня> <оружие>

var _t := 0.0
var _out := "."
var _armor := false
var _weapon := "ak74"
var _player: Node
var _cam: Camera3D
var _done := []
var _lo := Vector3.ZERO
var _lt := Vector3.ZERO
var _use := false
var _hand := ""

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	_armor = a[1] == "1"
	_weapon = a[2]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _look(offset: Vector3, target: Vector3) -> void:
	_lo = offset; _lt = target; _use = true
	_apply_cam()

func _apply_cam() -> void:
	if not _use:
		return
	var p: Vector3 = _player.global_position
	var tgt: Vector3 = p + _lt
	if _hand != "":
		var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		tgt = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(_hand)).origin
		_cam.global_position = tgt + _lo
	else:
		_cam.global_position = p + _lo
	_cam.look_at(tgt, Vector3.UP)
	_cam.fov = 40.0
	_cam.make_current()

func _process(delta: float) -> bool:
	_t += delta
	_apply_cam()
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w: Resource = null
		if _weapon != "none":
			w = load("res://resources/items/%s.tres" % _weapon) as Resource
			var slot := &"pistol" if _weapon == "pistol" else &"primary"
			inv.call("dev_equip", slot, w)
		if _armor:
			inv.call("dev_equip", &"armor", load("res://resources/items/%s.tres" % ("armor_stalker_medium" if OS.get_cmdline_user_args().size()>3 else "armor_egregor_light")))
		if w != null:
			wc.call("equip", w)
	if _t >= 0.6:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Input.action_press("aim")
		_player.get_node("WeaponController").set("dbg_force_aim", true)
	if _t >= 2.0 and not _done.has("s1"):
		_done.append("s1")
		_look(Vector3(2.2, 1.35, 0.0), Vector3(0, 1.3, 0.0)); _shot("a_right")
	if _t >= 2.2 and not _done.has("s2"):
		_done.append("s2")
		_look(Vector3(0.0, 3.2, 0.3), Vector3(0, 1.3, 0.0)); _shot("b_left")
	if _t >= 2.4 and not _done.has("s3"):
		_done.append("s3")
		_look(Vector3(1.3, 1.7, -1.3), Vector3(0, 1.3, -0.2)); _shot("c_right_back")
	if _t >= 2.6 and not _done.has("s4"):
		_done.append("s4")
		_look(Vector3(0.0, 1.5, 2.2), Vector3(0, 1.3, 0.0)); _shot("d_left_back")
	var hs := [["Chest", Vector3(0.0, 0.1, -1.0), "h1"], ["Chest", Vector3(0.6, 0.2, -0.8), "h2"], ["Hand.R", Vector3(0.25, 0.1, -0.55), "h3"], ["Hand.L", Vector3(-0.25, 0.1, -0.55), "h4"]]
	for i in 4:
		if _t >= 2.8 + 0.2 * i and not _done.has(hs[i][2]):
			_done.append(hs[i][2])
			_hand = hs[i][0]; _look(hs[i][1], Vector3.ZERO)
		if _t >= 3.0 + 0.2 * i and not _done.has(hs[i][2] + "s"):
			_done.append(hs[i][2] + "s"); _shot(hs[i][2])
	if _t >= 3.8 and not _done.has("fp"):
		_done.append("fp")
		_use = false
		_hand = ""
		_cam.current = false
		_player.call("_set_view", true, true)
	if _t >= 4.6 and not _done.has("s5"):
		_done.append("s5"); _shot("e_fp")
	if _t >= 4.8 and not _done.has("dn"):
		_done.append("dn")
		_player.get_node("SpringArm3D").rotation.x = deg_to_rad(-75)
	if _t >= 5.4 and not _done.has("dns"):
		_done.append("dns"); _shot("f_down")
	if _t >= 3.0 and not _done.has("pr"):
		_done.append("pr")
		var an := _player.get("_anim") as AnimationPlayer
		print("CUR ", an.current_animation, " pos=", an.current_animation_position, " len=", an.current_animation_length)
		for nm in ["aim_idle_rifle", "aim_walk_rifle", "idle_rifle"]:
			var a := an.get_animation(nm)
			var kc := a.track_get_key_count(0)
			print("ANIM ", nm, " len=", a.length, " keys0=", kc, " t=", a.track_get_key_time(0, 0), "..", a.track_get_key_time(0, kc - 1), " loop=", a.loop_mode)
	if _t > 5.8:
		quit()
	return false

func _shot(n: String) -> void:
	print("SHOT ", n, " cam=", _cam.global_position, " cur=", _cam.is_current(), " use=", _use, " player=", _player.global_position)
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, n])
