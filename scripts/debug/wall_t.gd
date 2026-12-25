extends SceneTree
## Наклон у стены, вставание под потолком, ходьба в приседе, отпускание клавиш. -- <папка>
var _t := 0.0
var _player: CharacterBody3D
var _done := []
var _box: StaticBody3D
var _probe: SkeletonModifier3D
var _track := []

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_cmdline_user_args()[0])
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")

func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false

func _box_at(pos: Vector3, size: Vector3, basis: Basis) -> void:
	_box = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	_box.add_child(cs)
	root.add_child(_box)
	_box.global_transform = Transform3D(basis, pos)

func _state(tag: String) -> void:
	var cam := _player.get("camera") as Camera3D
	var lp := _player.to_local(cam.global_position)
	print("R ", tag, " crouch=", _player.call("is_crouching"), " lean=", snappedf(_player.call("get_lean"), 0.01), " cap=", snappedf(((_player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D).height, 0.01), " cam=", lp.snappedf(0.01), " spd=", snappedf(_player.call("get_move_speed"), 0.01))

func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	if _once("eq", 0.5):
		_player.call("_set_view", true, true)
		_probe = SkeletonModifier3D.new()
		_probe.set_script(load("res://scripts/debug/probe.gd"))
		_player.get_node("Mesh").find_child("Skeleton3D", true, false).add_child(_probe)
		var wc: Node = _player.get_node("WeaponController")
		var w := load("res://resources/items/ak74.tres") as Resource
		wc.get("_inventory").call("dev_equip", &"primary", w)
		wc.call("equip", w)
	if _t > 1.3:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var cam := _player.get("camera") as Camera3D
	if _once("wall", 2.0):
		_state("start")
		var b := Basis(Vector3.UP, cam.global_rotation.y)
		_box_at(cam.global_position + b.x * 0.55, Vector3(0.2, 3.0, 3.0), b)
		Input.action_press("lean_right")
	if _once("wall_s", 3.0):
		_state("lean_into_wall")
		Input.action_release("lean_right")
		Input.action_press("lean_left")
	if _once("free", 4.0):
		_state("lean_free_side")
		Input.action_release("lean_left")
		_box.queue_free()
	if _once("rel", 5.0):
		_state("released")
		Input.action_press("crouch")
	if _once("ceil", 6.0):
		_state("crouched")
		_box_at(_player.global_position + Vector3(0, 1.55, 0), Vector3(2.0, 0.2, 2.0), Basis.IDENTITY)
	if _once("up", 6.5):
		Input.action_release("crouch")
	if _once("up_s", 7.5):
		_state("release_under_ceiling")
		_box.queue_free()
	if _once("up2", 8.5):
		_state("ceiling_removed")
		_player.call("_set_view", false, true)
		Input.action_press("crouch")
		Input.action_press("move_forward")
	if _t > 9.3 and _t < 10.5 and _done.size() > 0:
		_track.append(str(_probe.get("txt")))
		var n := int((_t - 9.3) / 0.2)
		if not _done.has("w%d" % n):
			_done.append("w%d" % n)
			root.get_texture().get_image().save_png("%s/w%d.png" % [a[0], n])
	if _once("walk_s", 10.6):
		_state("crouch_walk")
		Input.action_press("sprint")
		Input.action_press("jump")
	if _once("spr", 11.6):
		_state("crouch_sprint_jump")
		print("R y=", _player.global_position.y)
		var lo := 9.0
		var hi := -9.0
		for s: String in _track:
			var i := s.find("footL=(")
			var z := float(s.substr(i + 7).split(")")[0].split(",")[2])
			lo = minf(lo, z)
			hi = maxf(hi, z)
		print("R foot z range while crouch walking: ", lo, " .. ", hi)
		quit()
	return false
