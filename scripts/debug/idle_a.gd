extends SceneTree
## Отладка: поза ожидания с оружием. -- <папка> <оружие> <броня|none>
var _t := 0.0
var _out := "."
var _player: Node
var _cam: Camera3D
var _done := []
var _pend := {}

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
	var a := OS.get_cmdline_user_args()
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		if a[2] != "none":
			inv.call("dev_equip", &"armor", load("res://resources/items/%s.tres" % a[2]))
		var w := load("res://resources/items/%s.tres" % a[1]) as Resource
		inv.call("dev_equip", &"primary", w)
		wc.call("equip", w)
	var views := [[2.6, "front", 1.8, 0.0], [3.0, "fr", 1.3, 1.3], [3.4, "right", 0.2, 1.8], [3.8, "left", 0.9, -1.6]]
	for v in views:
		if _t >= v[0] and not _done.has(v[1]):
			_done.append(v[1])
			var p: Vector3 = _player.global_position
			var vr: Node3D = _player.get("visual")
			var fwd := -vr.global_transform.basis.z
			var right := vr.global_transform.basis.x
			_cam.global_position = p + fwd * float(v[2]) + right * float(v[3]) + Vector3(0, 1.4, 0)
			_cam.look_at(p + Vector3(0, 1.15, 0), Vector3.UP); _cam.fov = 40; _cam.make_current()
			_pend[v[1]] = _t + 0.25
		if _pend.has(v[1]) and _t >= _pend[v[1]] and not _done.has(v[1] + "s"):
			_done.append(v[1] + "s")
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, v[1]])
			if v[1] == "front":
				var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
				var wc2: Node = _player.get_node("WeaponController")
				var tm: Node3D = wc2.get("_tp_model")
				var ci := sk.find_bone("Chest")
				var cg := sk.global_transform * sk.get_bone_global_pose(ci)
				var rel := cg.affine_inverse() * tm.global_transform
				print("W rel=", rel.origin, " fwd=", -rel.basis.z.normalized(), " lr=", wc2.get("_lr_w"))
				for bn in ["Shoulder.R","UpperArm.R","LowerArm.R","Hand.R","UpperArm.L","LowerArm.L","Hand.L"]:
					print("C ", bn, " ", snapped((sk.get_bone_global_pose(ci).affine_inverse() * sk.get_bone_global_pose(sk.find_bone(bn))).origin, Vector3(0.001,0.001,0.001)))
				var mis := tm.find_children("*", "MeshInstance3D", true, false)
				for mi: MeshInstance3D in mis:
					var bb := mi.get_aabb()
					var tf := tm.global_transform.affine_inverse() * mi.global_transform
					var tbb := tf * bb
					print("M ", mi.name, " min=", tbb.position, " max=", tbb.end)
	if _t > 4.5:
		quit()
	return false
