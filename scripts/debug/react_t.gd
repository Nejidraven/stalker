extends SceneTree
var _t := 0.0
var _out := "."
var _player: Node
var _cam: Camera3D
var _done := []
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w: Resource = load("res://resources/items/ak74.tres") as Resource
		inv.call("dev_equip", &"primary", w)
		inv.call("dev_equip", &"armor", load("res://resources/items/armor_egregor_light.tres"))
		wc.call("equip", w)
	if _t >= 1.5 and not _done.has("cam"):
		_done.append("cam")
		_player.set_process(false); _player.set_physics_process(false)
		_player.get_node("SpringArm3D").rotation.x = deg_to_rad(-10)
	if _t >= 1.5:
		_cam.global_position = _player.global_position + Vector3(3.0, 1.2, 0.0)
		_cam.look_at(_player.global_position + Vector3(0, 1.0, 0), Vector3.UP)
		_cam.fov = 40.0
		_cam.make_current()
	var br: Object = _player.get("_body_react")
	if _t >= 2.0 and not _done.has("f"):
		_done.append("f"); br.call("flinch", 1.2)
	if _t >= 3.4 and not _done.has("s"):
		_done.append("s"); br.call("shake", 2.0)
	for k in 6:
		var tt := 1.9 + 0.1 * k
		if _t >= tt and not _done.has("a" + str(k)):
			_done.append("a" + str(k)); _shot("a" + str(k))
	for k in 5:
		var tt := 3.38 + 0.05 * k
		if _t >= tt and not _done.has("b" + str(k)):
			_done.append("b" + str(k)); _shot("b" + str(k))
	if _t > 4.0:
		quit()
	return false
func _shot(n: String) -> void:
	var b: Object = _player.get("_body_react"); print("SHOT ", n, " hit=", b.get("_hit"), " v=", b.get("_hit_v"), " shot=", b.get("_shot"))
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, n])
