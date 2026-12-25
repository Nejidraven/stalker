extends SceneTree
## Отладка: перезарядка от третьего лица. -- <папка> <оружие>
var _t := 0.0
var _out := "."
var _weapon := "ak74"
var _player: Node
var _wc: Node
var _cam: Camera3D
var _done := []
var _sk: Skeleton3D
var _min := 9.0
var _min_t := 0.0
var _n := 0

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]; _weapon = a[1]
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
		_sk = _player.get_node("Mesh").find_child("Skeleton3D", true, false) as Skeleton3D
	if _t >= 1.6 and not _done.has("rl"):
		_done.append("rl")
		_wc.call("_start_reload")
		print("RELOAD ", _weapon, " reloading=", _wc.get("_reloading"))
	if _t >= 1.6 and _sk != null:
		var h := _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("Hand.L")).origin
		var c0 := _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("Spine")).origin
		var c1 := _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("Chest")).origin
		var c2 := _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("Neck")).origin
		var best := 9.0
		for seg in [[c0, c1], [c1, c2]]:
			var a: Vector3 = seg[0]; var b: Vector3 = seg[1]
			var ab := b - a
			var t := clampf((h - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			best = minf(best, h.distance_to(a + ab * t))
		_n += 1
		var hl := _sk.get_bone_global_pose(_sk.find_bone("Hand.L")).origin
		var el := _sk.get_bone_global_pose(_sk.find_bone("LowerArm.L")).origin
		if _n % 6 == 0:
			print("P t=%.2f hand=(%.2f,%.2f,%.2f) elbow=(%.2f,%.2f,%.2f)" % [_t - 1.6, hl.x, hl.y, hl.z, el.x, el.y, el.z])
		if best < _min:
			_min = best; _min_t = _t - 1.6
		# вид спереди-слева
		var p: Vector3 = _player.global_position
		var vr: Node3D = _player.get("visual")
		var fwd := -vr.global_transform.basis.z
		var right := vr.global_transform.basis.x
		_cam.global_position = p + fwd * 2.4 - right * 1.3 + Vector3(0, 1.5, 0)
		_cam.look_at(p + Vector3(0, 1.2, 0), Vector3.UP)
		_cam.fov = 40.0
		_cam.make_current()
		var k := int((_t - 1.6) / 0.25)
		if (_t - 1.6) >= 0.25 * k and not _done.has("s%d" % k) and k < 12:
			_done.append("s%d" % k)
			root.get_texture().get_image().save_png("%s/f%02d.png" % [_out, k])
			print("D t=%.2f handdist=%.3f" % [_t - 1.6, best])
	if _t > 7.0:
		print("MIN handdist=%.3f at %.2f" % [_min, _min_t])
		quit()
	return false
