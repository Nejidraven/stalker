extends SceneTree
func _initialize() -> void:
	var src: Node = (load("res://assets/anims_mixamo_walk.glb") as PackedScene).instantiate()
	var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var a := ap.get_animation("walk")
	for bn in ["Head", "UpperArm.L", "Chest", "UpperLeg.L", "LowerArm.L"]:
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(a.track_get_path(t)).get_slice(":", 1) == bn:
				var n := a.track_get_key_count(t)
				var s := ""
				for i in range(0, n - 1):
					var q0: Quaternion = a.track_get_key_value(t, i)
					var q1: Quaternion = a.track_get_key_value(t, i + 1)
					var ang: float = rad_to_deg(q0.angle_to(q1))
					if i < 4 or i > n - 6:
						s += " [%d:%.3f t=%.3f]" % [i, ang, a.track_get_key_time(t, i)]
				print("K ", bn, " n=", n, s)
	quit()
