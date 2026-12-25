extends SceneTree
## Подскок рук: положение кистей и оружия (система Chest) после перехода. -- <оружие> <сценарий pda|reload|run|aim>
var _t := 0.0
var _player: Node
var _wc: Node
var _sk: Skeleton3D
var _done := []
var _probe: SkeletonModifier3D
var _last := 0.0
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")
func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false
func _process(delta: float) -> bool:
	_t += delta
	var a := OS.get_cmdline_user_args()
	var sc: String = a[1]
	if _once("eq", 0.5):
		_player.call("_set_view", false, true)
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/%s.tres" % a[0]) as Resource
		inv.call("dev_equip", &"primary", w)
		_wc.call("equip", w)
		inv.call("dev_give", load("res://resources/items/%s.tres" % String(w.get("ammo_id"))), 60)
		_sk = _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		var scr := GDScript.new()
		scr.source_code = "extends SkeletonModifier3D\nvar rec := {}\nfunc _process_modification() -> void:\n\tvar sk := get_skeleton()\n\tvar ci := sk.get_bone_global_pose(sk.find_bone(\"Chest\")).affine_inverse()\n\tfor n in [\"Hand.R\", \"Hand.L\"]:\n\t\trec[n] = ci * sk.get_bone_global_pose(sk.find_bone(n)).origin\n\tfor n in [\"Shoulder.L\",\"UpperArm.L\",\"LowerArm.L\",\"Hand.L\"]:\n\t\tvar b := sk.find_bone(n)\n\t\trec[n + \"q\"] = sk.get_bone_pose_rotation(b)\n\t\trec[n + \"p\"] = sk.get_bone_pose_position(b)\n"
		scr.reload()
		_probe = SkeletonModifier3D.new()
		_probe.set_script(scr)
		_sk.add_child(_probe)
	if _t >= 1.3 and not _done.has("frz"):
		_done.append("frz")
		_player.set_process(false); _player.set_physics_process(false)
	var spd := 0.0
	var start := 3.0
	if sc == "pda":
		if _once("h", 2.0):
			_wc.call("holster")
		if _once("e", 3.0):
			_wc.call("equip", load("res://resources/items/%s.tres" % a[0]))
	elif sc == "reload":
		if _once("r", 2.0):
			_wc.call("_start_reload")
		start = 2.0 if OS.get_cmdline_user_args().has("all") else 2.0 + float(_wc.get("_reload_total")) - 0.3
	elif sc == "run":
		spd = 5.5 if (_t > 1.5 and _t < 3.0) else 0.0
	elif sc == "aim":
		if _t >= 1.5:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_wc.set("dbg_force_aim", _t > 1.8 and _t < 3.0)
	if _t >= 1.5:
		_player.velocity = Vector3(0, 0, -spd)
		_player.call("_update_animation")
	if _t >= start and _t < start + 1.3 and (_t - _last >= 0.045 or OS.get_cmdline_user_args().size() > 2 and _t - start > 0.34 and _t - start < 0.56) and _sk != null:
		_last = _t
		var rec: Dictionary = _probe.get("rec")
		var tm: Node3D = _wc.get("_tp_model")
		var lay := (_player.get("_arm_inertia") as Object).get("layer") as AnimationPlayer
		print("T %.2f draw=%.2f lr=%.2f R=%s L=%s W=%s lay=%s" % [_t - start, _wc.get("_draw_t"), _wc.get("_lr_w"), snapped(rec["Hand.R"], Vector3(0.01,0.01,0.01)), snapped(rec["Hand.L"], Vector3(0.01,0.01,0.01)), snapped(tm.transform.origin, Vector3(0.01,0.01,0.01)) if tm != null else "-", lay.current_animation], " an=", (_player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer).current_animation, " inT=", (_player.get("_arm_inertia") as Object).get("_t"))
		if _t - start > 0.38 and _t - start < 0.42:
			for n in ["Shoulder.L","UpperArm.L","LowerArm.L","Hand.L"]:
				print("T 0.4q ", n, " q=", snapped((rec[n + "q"] as Quaternion).get_euler() * 57.3, Vector3(1,1,1)), " p=", snapped(rec[n + "p"], Vector3(0.001,0.001,0.001)))
	if _t > start + 1.4:
		quit()
	return false
