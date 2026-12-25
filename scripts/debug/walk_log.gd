extends SceneTree
## Реальная ходьба: пишет скорость/масштаб анимации/позы по кадрам. -- <оружие|none>
var _t := 0.0
var _player: Node
var _ap: AnimationPlayer
var _sk: Skeleton3D
var _log := []
var _eq := false
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")

func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _eq:
		_eq = true
		_player.call("_set_view", false, true)
		var wn := OS.get_cmdline_user_args()[0]
		if wn != "none":
			var wc: Node = _player.get_node("WeaponController")
			var inv: Object = wc.get("_inventory")
			var w := load("res://resources/items/%s.tres" % wn) as Resource
			inv.call("dev_equip", &"pistol" if wn == "pistol" else &"primary", w)
			wc.call("equip", w)
		_ap = _player.get_node("Mesh").find_child("AnimationPlayer", true, false) as AnimationPlayer
		_sk = _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	if _t >= 1.5:
		Input.action_press("move_forward")
		_player.set("walk_toggle", true)
	if _t >= 2.5 and _ap != null:
		var vis: Node3D = _player.get("visual")
		var hb: Vector3 = _sk.get_bone_global_pose(_sk.find_bone("Head")).origin
		var hl: Vector3 = _sk.get_bone_global_pose(_sk.find_bone("Hand.L")).origin
		var rel := Vector3.ZERO
		_log.append([_t, _player.call("get_move_speed"), _ap.speed_scale, _ap.current_animation, _ap.current_animation_position, hb - rel, vis.rotation.y, hl - rel, delta])
	if _t > 6.0:
		var f := FileAccess.open("C:/Users/User/Documents/_out/walklog.txt", FileAccess.WRITE)
		for r in _log:
			f.store_line("%.4f %.4f %.4f %s %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f" % [r[0], r[1], r[2], r[3], r[4], r[5].x, r[5].y, r[5].z, r[6], r[7].x, r[7].y, r[7].z, r[8]])
		f.close()
		print("LOGGED ", _log.size())
		quit()
	return false
