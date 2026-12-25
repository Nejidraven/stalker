extends SceneTree
## Отладка: прерывание перезарядки дробовика ПКМ. Печатает положение левой кисти FP по кадрам.
var _t := 0.0
var _player: Node
var _wc: Node
var _done := []
var _fa: Node
var _sk: Skeleton3D
var _t_int := -1.0

func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_player = level.get_node("Player")

func _process(delta: float) -> bool:
	_t += delta
	if _t >= 0.5 and not _done.has("eq"):
		_done.append("eq")
		_wc = _player.get_node("WeaponController")
		var inv: Object = _wc.get("_inventory")
		var w := load("res://resources/items/shotgun.tres") as Resource
		inv.call("dev_equip", &"primary", w)
		_wc.call("equip", w)
		print("ADD ", inv.call("dev_give", load("res://resources/items/ammo_12.tres"), 30))
		_fa = _player.get("_fp_arms")
		_sk = _fa.get("_skeleton")
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _t >= 1.5 and not _done.has("rl"):
		_done.append("rl")
		_wc.call("_start_reload")
		print("RELOAD started sg_active=", _wc.get("_sg_active"))
	if _t >= 2.6 and not _done.has("aim"):
		_done.append("aim")
		_t_int = _t
		Input.action_press("aim")
		print("AIM pressed sg_u=", _wc.call("sg_anim_u"))
	if _t >= 2.4 and _t < 3.6 and _sk != null:
		var hp := _sk.get_bone_global_pose(_sk.find_bone("Hand.L")).origin
		var an: AnimationPlayer = _fa.get("_anim")
		print("T %.2f sg=%s aim=%s anim=%s hand=(%.3f,%.3f,%.3f)" % [_t, str(_wc.get("_sg_active")), str(_wc.get("_aiming")), an.current_animation, hp.x, hp.y, hp.z])
	if _t > 3.7:
		quit()
	return false
