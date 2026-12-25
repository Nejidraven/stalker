extends SceneTree
## Отладка: перезарядка в беге / ходьбе от 3-го лица. -- <папка> <оружие> <скорость> <старт перезарядки>
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _spd := 5.5
var _side := -1.0
var _player: Node
var _wc: Node
var _cam: Camera3D
var _done := []

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]; _spd = float(a[2])
	if a.size() > 3: _side = float(a[3])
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
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % _weapon) as Resource
		inv.call("dev_equip", &"pistol" if _weapon == "pistol" else &"primary", w)
		_wc.call("equip", w)
		inv.call("dev_give", load("res://resources/items/%s.tres" % String(w.get("ammo_id"))), 60)
		var sk0 := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		if OS.get_cmdline_user_args().size() > 4:
			for c in sk0.get_children():
				var sc: Script = c.get_script()
				if sc != null and sc.resource_path.get_file() == OS.get_cmdline_user_args()[4] + ".gd":
					c.set("active", false); print("DISABLED ", sc.resource_path)
	if _t >= 1.3 and not _done.has("frz"):
		_done.append("frz")
		_player.set_process(false); _player.set_physics_process(false)
	if _t >= 1.5:
		_player.velocity = Vector3(0, 0, -_spd)
		_player.call("_update_animation")
		var p: Vector3 = _player.global_position
		var vr: Node3D = _player.get("visual")
		var fwd := -vr.global_transform.basis.z
		var right := vr.global_transform.basis.x
		if _side == 2.0:
			_cam.global_position = p + fwd * 2.4 - right * 1.3 + Vector3(0, 1.5, 0)
		else:
			_cam.global_position = p + fwd * 1.3 + right * 2.0 * _side + Vector3(0, 1.4, 0)
		_cam.look_at(p + Vector3(0, 1.15, 0), Vector3.UP)
		_cam.fov = 40.0
		_cam.make_current()
	if _t >= 2.4 and not _done.has("rl"):
		_done.append("rl")
		_wc.call("_start_reload")
		print("RELOAD reloading=", _wc.get("_reloading"), " total=", _wc.get("_reload_total"))
	for k in 10:
		var tk := 2.3 + 0.22 * k
		if _t >= tk and not _done.has("s%d" % k):
			_done.append("s%d" % k)
			root.get_texture().get_image().save_png("%s/r%02d.png" % [_out, k])
			if k == 4:
				var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
				for bn in ["Chest","Shoulder.R","UpperArm.R","LowerArm.R","Hand.R","Shoulder.L","UpperArm.L","LowerArm.L","Hand.L"]:
					var gp := sk.get_bone_global_pose(sk.find_bone(bn))
					print("B ", bn, " o=", gp.origin, " scl=", gp.basis.get_scale())
				print("W ", (_wc.get("_tp_model") as Node3D).global_position, " chest=", (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Chest")).origin))
			print("SHOT ", k, " lr_w=", _wc.get("_lr_w"), " floor=", _player.is_on_floor(), " draw=", _wc.get("_draw_t"), " insp=", _player.get("_tp_insp_t"), " tpi=", _wc.get("_tpi_on"), " deg=", _player.get("_low_ready").get("deg"), " anim=", (_player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer).current_animation, " run_blend=", _wc.get("_tp_run_blend"), " reloading=", _wc.get("_reloading"))
	if _t > 5.0:
		quit()
	return false
