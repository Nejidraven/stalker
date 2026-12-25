extends SceneTree
## Бег: насколько кисти ездят относительно оружия (размах, см). -- <оружие> <скорость>
var _t := 0.0
var _player: Node
var _wc: Node
var _sk: Skeleton3D
var _done := []
var _probe: SkeletonModifier3D
var _mn := {}
var _mx := {}
const BN := ["Hand.R", "Hand.L"]
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_player.call("_set_view", false, true)
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % a[0]) as Resource
		inv.call("dev_equip", &"primary", w)
		_wc.call("equip", w)
		_sk = _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		var scr := GDScript.new()
		scr.source_code = "extends SkeletonModifier3D\nvar rec := {}\nfunc _process_modification() -> void:\n\tvar sk := get_skeleton()\n\tvar ci := sk.get_bone_global_pose(sk.find_bone(\"Chest\")).affine_inverse()\n\tfor n in [\"Hand.R\", \"Hand.L\"]:\n\t\trec[n] = ci * sk.get_bone_global_pose(sk.find_bone(n)).origin\n"
		scr.reload()
		_probe = SkeletonModifier3D.new()
		_probe.set_script(scr)
		_sk.add_child(_probe)
	if _t >= 1.3 and not _done.has("frz"):
		_done.append("frz")
		_player.set_process(false); _player.set_physics_process(false)
	if _t >= 1.5:
		_player.velocity = Vector3(0, 0, -float(a[1]))
		_player.call("_update_animation")
	if _t >= 2.5:
		var tm: Node3D = _wc.get("_tp_model")
		var inv_w := tm.transform.affine_inverse()
		for bn in BN:
			var p: Vector3 = inv_w * ((_probe.get("rec") as Dictionary)[bn] as Vector3)
			_mn[bn] = (_mn.get(bn, p) as Vector3).min(p)
			_mx[bn] = (_mx.get(bn, p) as Vector3).max(p)
	if _t > 5.0:
		var an := _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
		for bn in BN:
			var r: Vector3 = (_mx[bn] - _mn[bn]) * 100.0
			var m: Vector3 = (_mx[bn] + _mn[bn]) * 0.5
			print("R ", an.current_animation, " ", bn, " range_cm=", snapped(r, Vector3(0.1,0.1,0.1)), " mean=", snapped(m, Vector3(0.001,0.001,0.001)))
		quit()
	return false
