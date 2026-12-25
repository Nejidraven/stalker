extends SceneTree
## Рывки рук: максимальное угловое изменение за кадр у костей рук вокруг перезарядки. -- <оружие> <скорость> <inertia 0|1>
var _t := 0.0
var _player: Node
var _wc: Node
var _sk: Skeleton3D
var _done := []
var _prev := {}
var _log := []
var _probe: SkeletonModifier3D
const BN := ["UpperArm.L", "LowerArm.L", "Hand.L", "UpperArm.R", "LowerArm.R", "Hand.R", "Shoulder.L", "Shoulder.R"]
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
		inv.call("dev_equip", &"pistol" if a[0] == "pistol" else &"primary", w)
		_wc.call("equip", w)
		inv.call("dev_give", load("res://resources/items/%s.tres" % String(w.get("ammo_id"))), 60)
		_sk = _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
		if a.size() > 3:
			for c in _sk.get_children():
				if c is SkeletonModifier3D and c != _player.get("_arm_inertia"):
					c.set("active", false)
		var scr := GDScript.new()
		scr.source_code = "extends SkeletonModifier3D\nvar rec := {}\nfunc _process_modification() -> void:\n\tvar sk := get_skeleton()\n\tfor n in %s:\n\t\trec[n] = sk.get_bone_global_pose(sk.find_bone(n)).basis.get_rotation_quaternion()\n" % str(BN)
		scr.reload()
		_probe = SkeletonModifier3D.new()
		_probe.set_script(scr)
		_sk.add_child(_probe)
		if a[2] == "0":
			(_player.get("_arm_inertia") as Object).set("duration", 0.0)
	if _t >= 1.3 and not _done.has("frz"):
		_done.append("frz")
		_player.set_process(false); _player.set_physics_process(false)
	if _t >= 1.5:
		_player.velocity = Vector3(0, 0, -float(a[1]))
		_player.call("_update_animation")
	if _t >= 2.4 and not _done.has("rl"):
		_done.append("rl")
		_wc.call("_start_reload")
	if _t >= 2.0 and _sk != null:
		var mx := 0.0
		var who := ""
		for bn in BN:
			if _probe == null or not (_probe.get("rec") as Dictionary).has(bn):
				continue
			var q: Quaternion = (_probe.get("rec") as Dictionary)[bn]
			if _prev.has(bn):
				var ang := rad_to_deg((_prev[bn] as Quaternion).angle_to(q))
				if ang > mx:
					mx = ang; who = bn
			_prev[bn] = q
		var lay := (_player.get("_arm_inertia") as Object).get("layer") as AnimationPlayer
		if _t > 4.1 and _t < 4.3:
			print("LAY t=%.3f pos=%.3f len=%.3f playing=%s cur=%s mx=%.1f" % [_t, lay.current_animation_position, lay.current_animation_length, lay.is_playing(), lay.current_animation, mx])
		_log.append([_t, mx, who, bool(_wc.get("_reloading"))])
		if mx > 20.0:
			var ai: Object = _player.get("_arm_inertia")
			print("DBG t=%.3f mx=%.1f %s inertia_t=%s state=%s layer_playing=%s" % [_t, mx, who, ai.get("_t"), ai.get("_state"), (ai.get("layer") as AnimationPlayer).is_playing()])
	if _t > 6.0:
		var worst := []
		for e in _log:
			worst.append(e)
		worst.sort_custom(func(x, y): return x[1] > y[1])
		for i in 5:
			print("W t=%.2f ang=%.2f %s reloading=%s" % [worst[i][0], worst[i][1], worst[i][2], worst[i][3]])
		quit()
	return false
