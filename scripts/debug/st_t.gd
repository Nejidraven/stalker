extends SceneTree
## Присед и наклон. -- <папка> <оружие|none> <crouch 0|1> <lean -1|0|1> <walk 0|1> <fp 0|1> <aim 0|1>
var _t := 0.0
var _player: Node
var _cam: Camera3D
var _done := []
var _probe: SkeletonModifier3D

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_cmdline_user_args()[0])
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false

func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	var fp := a[5] == "1"
	if _once("eq", 0.5):
		_probe = SkeletonModifier3D.new()
		_probe.set_script(load("res://scripts/debug/probe.gd"))
		_player.get_node("Mesh").find_child("Skeleton3D", true, false).add_child(_probe)
		_player.call("_set_view", fp, true)
		if a[1] != "none":
			var wc: Node = _player.get_node("WeaponController")
			var w := load("res://resources/items/%s.tres" % a[1]) as Resource
			wc.get("_inventory").call("dev_equip", &"pistol" if a[1] == "pistol" else &"primary", w)
			wc.get("_inventory").call("dev_equip", &"armor", load("res://resources/items/armor_egregor_light.tres"))
			wc.call("equip", w)
	if _t >= 1.5:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if a[2] == "1":
			Input.action_press("crouch")
		if a[3] == "1":
			Input.action_press("lean_right")
		elif a[3] == "-1":
			Input.action_press("lean_left")
		if a[6] == "1":
			_player.get_node("WeaponController").set("dbg_force_aim", true)
		if a[4] == "1":
			Input.action_press("move_forward")
	if not fp:
		var views := [[2.6, "back"], [2.9, "side"], [3.2, "front"]]
		for v in views:
			if _once(v[1], v[0]):
				pass
			if _done.has(v[1]) and not _done.has(v[1] + "s") and _t >= v[0] + 0.2:
				_done.append(v[1] + "s")
				root.get_texture().get_image().save_png("%s/%s.png" % [a[0], v[1]])
			if _done.has(v[1]) and not _done.has(v[1] + "s"):
				var p: Vector3 = _player.global_position
				var vr: Node3D = _player.get("visual")
				var fwd := -vr.global_transform.basis.z
				var right := vr.global_transform.basis.x
				var off: Vector3 = -fwd * 2.6 + Vector3(0, 1.5, 0)
				if v[1] == "side":
					off = right * 2.8 + Vector3(0, 1.1, 0)
				elif v[1] == "front":
					off = fwd * 2.4 + right * 1.1 + Vector3(0, 1.3, 0)
				_cam.global_position = p + off
				_cam.look_at(p + Vector3(0, 0.9, 0), Vector3.UP)
				_cam.fov = 45.0
				_cam.make_current()
		if _once("g", 3.6):
			(_player.get("camera") as Camera3D).make_current()
		if _once("gs", 3.9):
			root.get_texture().get_image().save_png("%s/game.png" % a[0])
	elif _once("fps", 3.0):
		root.get_texture().get_image().save_png("%s/game.png" % a[0])
	if _t > 4.2:
		var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		print("R crouch=", _player.call("is_crouching"), " lean=", _player.call("get_lean"), " cap=", ((_player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D).height, " y=", snappedf(_player.global_position.y, 0.01), " cam_y=", snappedf((_player.get("camera") as Camera3D).global_position.y - _player.global_position.y, 0.01))
		print("R ", _probe.get("txt"))
		quit()
	return false
