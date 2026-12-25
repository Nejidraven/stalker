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
	if _t >= 1.5 and not _done.has("wk"):
		_done.append("wk")
		_player.set_process(false); _player.set_physics_process(false)
		_hand = "Head"; _look(Vector3(0.9, 0.05, 0.25), Vector3.ZERO)
	var pos := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7]
	for k in 8:
		if _t >= 1.8 + 0.3 * k and not _done.has("p" + str(k)):
			_done.append("p" + str(k))
			var an := _player.get("_anim") as AnimationPlayer
			if an.current_animation != "run":
				an.play("run")
			an.pause()
			an.seek(pos[k], true)
		if _t >= 1.95 + 0.3 * k and not _done.has("q" + str(k)):
			_done.append("q" + str(k)); _shot("r" + str(k))
	if _t > 4.8:
		quit()
	return false

func _shot(n: String) -> void:
	print("SHOT ", n, " cam=", _cam.global_position, " cur=", _cam.is_current(), " use=", _use, " player=", _player.global_position)
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, n])
