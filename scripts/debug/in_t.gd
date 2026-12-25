extends SceneTree
## Кадры осмотра оружия от третьего лица. -- <папка> <оружие>
var _t := 0.0
var _player: Node
var _cam: Camera3D
var _done := []
var _start := -1.0
var _shot := 0
var _len := 0.0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_cmdline_user_args()[0])
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
	_cam = Camera3D.new()
	root.add_child(_cam)

func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % a[1]) as Resource
		inv.call("dev_equip", &"primary", w)
		inv.call("dev_equip", &"armor", load("res://resources/items/armor_egregor_light.tres"))
		wc.call("equip", w)
	if _t >= 1.4:
		var p: Vector3 = _player.global_position
		var vr: Node3D = _player.get("visual")
		var fwd := -vr.global_transform.basis.z
		var right := vr.global_transform.basis.x
		_cam.global_position = p + fwd * 2.0 + right * 0.3 + Vector3(0, 1.4, 0)
		_cam.look_at(p + Vector3(0, 1.1, 0), Vector3.UP)
		_cam.fov = 40.0
		_cam.make_current()
	if _t >= 2.5 and not _done.has("go"):
		_done.append("go")
		_player.set("_tp_idle_t", 1000.0)
		_start = _t
		var ap := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
		var an := "inspect_" + String((load("res://resources/items/%s.tres" % a[1]) as Resource).get("fp_pose"))
		_len = ap.get_animation(an).length / float(_player.get("TP_INSP_SPEED")) if ap.has_animation(an) else 0.0
		print("R len=", _len)
	if _start > 0.0:
		var at := _start - 0.1 + (_len + 1.5) * float(_shot) / 11.0
		if _shot < 12 and _t >= at:
			root.get_texture().get_image().save_png("%s/i%02d.png" % [a[0], _shot])
			var wc2: Node = _player.get_node("WeaponController")
			print("R f", _shot, " insp=", snappedf(_player.get("_tp_insp_t"), 0.1), " lr=", snappedf(wc2.get("_lr_w"), 0.01), " an=", (_player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer).current_animation)
			_shot += 1
		if _shot >= 12:
			quit()
	if _t > 25.0:
		quit()
	return false
