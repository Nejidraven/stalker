extends SceneTree
var _t := 0.0
var _player: Node
var _wc: Node
var _w := "ak74"
var _done := false
func _initialize() -> void:
	_w = OS.get_cmdline_user_args()[0]
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and _wc == null:
		_wc = _player.get_node("WeaponController")
		_player.call("_set_view", false, true)
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % _w) as Resource
		inv.call("dev_equip", &"primary", w)
		_wc.call("equip", w)
	if _t > 2.5 and not _done:
		_done = true
		var sk := _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		var m: Node3D = _wc.get("_tp_model")
		var inv_sk := sk.global_transform.affine_inverse()
		for pz in [[0.0,-0.045,-0.22],[0.0,0.0,0.0],[0.0,0.0,-0.4],[0.0,0.0,0.3]]:
			var gp: Vector3 = inv_sk * (m.global_transform * Vector3(pz[0], pz[1], pz[2]))
			print("PT ", pz, " -> skel ", gp)
		for b in ["Chest", "Hand.L", "Hand.R", "UpperArm.L"]:
			print("BONE ", b, " ", sk.get_bone_global_pose(sk.find_bone(b)).origin)
		print("SKTF ", sk.global_transform, " PLAYER ", _player.global_transform)
		quit()
	return false
