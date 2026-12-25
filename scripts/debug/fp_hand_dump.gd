extends SceneTree
var _t := 0.0
var _player: Node
var _done := []
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _fmt(t: Transform3D) -> String:
	var b := t.basis
	return "Transform3D(Basis(Vector3(%.5f, %.5f, %.5f), Vector3(%.5f, %.5f, %.5f), Vector3(%.5f, %.5f, %.5f)), Vector3(%.5f, %.5f, %.5f))" % [b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z,t.origin.x,t.origin.y,t.origin.z]
func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", true, true)
		var wc: Node = _player.get_node("WeaponController")
		var inv: Object = wc.get("_inventory")
		var w: Resource = load("res://resources/items/%s.tres" % OS.get_cmdline_user_args()[0]) as Resource
		inv.call("dev_equip", &"primary", w)
		wc.call("equip", w)
	if _t >= 2.5 and not _done.has("p"):
		_done.append("p")
		var wc: Node = _player.get_node("WeaponController")
		var arms: Node = _player.get_node("FpArms")
		var sk := arms.get("_skeleton") as Skeleton3D
		var an := arms.get("_anim") as AnimationPlayer
		var fm := wc.get("_fp_model") as Node3D
		print("ANIM ", an.current_animation, " pos=", an.current_animation_position)
		var K := fm.global_transform.affine_inverse() * sk.global_transform
		print("K ", _fmt(K))
		for hn in ["Hand.R", "Hand.L"]:
			var bi := sk.find_bone(hn)
			print("SKP ", hn, " ", _fmt(sk.get_bone_global_pose(bi)))
			print("MESH ", hn, " ", _fmt(K * sk.get_bone_global_pose(bi)))
		quit()
	return false
