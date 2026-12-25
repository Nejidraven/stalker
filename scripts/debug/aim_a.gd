extends SceneTree
## Отладка: поза прицеливания от 3-го лица, разные виды. -- <папка> <оружие> <pitch°>
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _pitch := 0.0
var _player: Node
var _cam: Camera3D
var _done := []
var _pend := {}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]; _pitch = float(a[2])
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
		var w := load("res://resources/items/%s.tres" % _weapon) as Resource
		inv.call("dev_equip", &"pistol" if _weapon == "pistol" else &"primary", w)
		var an := OS.get_cmdline_user_args()
		if an.size() > 3 and an[3] != "none":
			inv.call("dev_equip", &"armor", load("res://resources/items/%s.tres" % an[3]))
		wc.call("equip", w)
		if an.size() > 4:
			var sk0 := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
			for c in sk0.get_children():
				var sc: Script = c.get_script()
				if sc != null and an[4].split(",").has(sc.resource_path.get_file().get_basename()):
					c.set("active", false); print("DISABLED ", sc.resource_path)
	if _t >= 0.6:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Input.action_press("aim")
		_player.get_node("WeaponController").set("dbg_force_aim", true)
	var an2 := OS.get_cmdline_user_args()
	if _t >= 1.3 and not _done.has("frz"):
		_done.append("frz")
		_player.set_process(false); _player.set_physics_process(false)
	if _t >= 1.5 and an2.size() > 5:
		var vv := an2[5].split(",")
		_player.velocity = Vector3(float(vv[0]), 0, float(vv[1]))
		_player.call("_update_animation")
	var sa := _player.get_node("SpringArm3D")
	if _t >= 1.6:
		sa.rotation.x = deg_to_rad(_pitch)
	var views := [[2.4, "game"], [2.9, "right"], [3.4, "back"], [3.9, "front"], [4.4, "left"]]
	for v in views:
		if _t >= v[0] and not _done.has(v[1]):
			_done.append(v[1])
			var p: Vector3 = _player.global_position
			var vr: Node3D = _player.get("visual")
			var fwd := -vr.global_transform.basis.z
			var right := vr.global_transform.basis.x
			if v[1] == "right":
				_cam.global_position = p + right * 1.8 + Vector3(0, 1.4, 0) + fwd * 0.3
				_cam.look_at(p + Vector3(0, 1.3, 0), Vector3.UP); _cam.fov = 40; _cam.make_current()
			elif v[1] == "back" or v[1] == "front":
				var sk2 := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
				var tgt: Vector3 = sk2.global_transform * sk2.get_bone_global_pose(sk2.find_bone("UpperArm.R")).origin
				var sgn := -1.0 if v[1] == "back" else 1.0
				_cam.global_position = tgt + fwd * sgn * 0.8 + right * 0.8 + Vector3(0, 0.35, 0)
				_cam.look_at(tgt, Vector3.UP); _cam.fov = 40; _cam.make_current()
			if v[1] == "left":
				_cam.global_position = p - right * 1.7 + fwd * 0.5 + Vector3(0, 1.45, 0)
				_cam.look_at(p + Vector3(0, 1.25, 0), Vector3.UP); _cam.fov = 40; _cam.make_current()
			_pend[v[1]] = _t + 0.25
		if _pend.has(v[1]) and _t >= _pend[v[1]] and not _done.has(v[1] + "s"):
			_done.append(v[1] + "s")
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, v[1]])
			if v[1] == "game":
				var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
				for bn in ["Hips","Spine","Chest","Shoulder.R","Shoulder.L","Hand.R","Hand.L"]:
					var gg := sk.get_bone_global_pose(sk.find_bone(bn))
					print("S ", bn, " pos=", snapped(gg.origin, Vector3(0.001,0.001,0.001)), " fwdyaw=", snappedf(rad_to_deg(atan2(gg.basis.y.x, gg.basis.y.z)),0.1))
				var ci := sk.find_bone("Chest")
				var cinv := sk.get_bone_global_pose(ci).affine_inverse()
				for bn in ["Shoulder.R","UpperArm.R","LowerArm.R","Hand.R","Shoulder.L","UpperArm.L","LowerArm.L","Hand.L"]:
					print("C ", bn, " ", snapped((cinv * sk.get_bone_global_pose(sk.find_bone(bn)).origin), Vector3(0.001,0.001,0.001)))
				for bn in ["Chest","Shoulder.R","UpperArm.R","LowerArm.R","Hand.R","Shoulder.L","UpperArm.L","LowerArm.L","Hand.L"]:
					var i := sk.find_bone(bn)
					print("B ", bn, " loc_rot=", sk.get_bone_pose_rotation(i).get_euler() * 57.2958, " g=", sk.get_bone_global_pose(i).origin)
	if _t > 5.1:
		quit()
	return false
