extends SceneTree
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _player: Node
var _cam: Camera3D
var _n := -1
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]
	DirAccess.make_dir_recursive_absolute(_out)
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and _n == -1:
		_n = 0
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % _weapon) as Resource
		inv.call("dev_equip", &"pistol" if _weapon == "pistol" else (&"melee" if _weapon == "knife" else &"primary"), w)
		wc.call("equip", w)
		_player.set("_tp_insp_next", 2.0)
	var en: Node3D = get_nodes_in_group("enemy")[0] as Node3D
	var p: Vector3 = en.global_position
	_cam.global_position = p + Vector3(0.0, 1.2, 3.2)
	_cam.look_at(p + Vector3(0, 1.0, 0), Vector3.UP)
	_cam.make_current()
	if _t >= 1.0:
		var step := int((_t - 1.0) / 0.7)
		if step != _n and step <= 11:
			_n = step
			root.get_texture().get_image().save_png("%s/t_%02d.png" % [_out, step])
			print("SHOT ", step, " insp=", _player.get("_tp_insp_t"), " cur=", _player.get("_anim").current_animation)
	if _t > 10.0:
		quit()
	return false
