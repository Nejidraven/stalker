extends SceneTree
func _initialize() -> void:
	for pn in ["res://assets/anims_mixamo_walk.glb:walk", "res://assets/anims_mixamo.glb:run_rifle", "res://assets/anims_mixamo.glb:aim_walk_rifle", "res://assets/anims_mixamo.glb:aim_idle_rifle"]:
		var parts: PackedStringArray = pn.rsplit(":", true, 1)
		var path: String = parts[0]
		var an: String = parts[1]
		var src: Node = (load(path) as PackedScene).instantiate()
		var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var a := ap.get_animation(an)
		print("ANIM ", an, " loop=", a.loop_mode, " len=", a.length)
		var rows := []
		for t in a.get_track_count():
			var n := a.track_get_key_count(t)
			if n < 2: continue
			var bone := String(a.track_get_path(t)).get_slice(":", 1)
			var tt0 := a.track_get_key_time(t, 0)
			var tt1 := a.track_get_key_time(t, n - 1)
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				var q0: Quaternion = a.track_get_key_value(t, 0)
				var q1: Quaternion = a.track_get_key_value(t, n - 1)
				var ang: float = rad_to_deg(q0.angle_to(q1))
				if ang > 180.0: ang = 360.0 - ang
				rows.append([ang, "R %s ang=%.2f t0=%.3f t1=%.3f" % [bone, ang, tt0, tt1]])
			elif a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				var v0: Vector3 = a.track_get_key_value(t, 0)
				var v1: Vector3 = a.track_get_key_value(t, n - 1)
				rows.append([v0.distance_to(v1) * 100.0, "P %s d=%.2fcm v0=%s v1=%s" % [bone, v0.distance_to(v1) * 100.0, v0, v1]])
		rows.sort_custom(func(x, y): return x[0] > y[0])
		for i in mini(8, rows.size()):
			print("  ", rows[i][1])
	quit()
