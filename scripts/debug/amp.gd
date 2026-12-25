extends SceneTree
func _init():
	var m := (load("res://assets/stalker_character.glb") as PackedScene).instantiate()
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var names: Array = []
	for n in ap.get_animation_list():
		var s: String = String(n)
		if (s.contains("walk") or s.contains("run")) and not s.begins_with("fp_"): names.append(s)
	print(names)
	for n in ["walk","run","walk_rifle","run_rifle","walk_pistol","run_pistol"]:
		if not ap.has_animation(n): continue
		var a := ap.get_animation(n)
		var line: String = n + ": "
		for t in a.get_track_count():
			var path := String(a.track_get_path(t))
			var bone := path.get_slice(":", 1)
			if not (bone in ["Hips","Spine","Chest","Neck","Head"]): continue
			var ty := a.track_get_type(t)
			if ty == Animation.TYPE_ROTATION_3D:
				var mx := 0.0
				var q0 := a.track_get_key_value(t,0) as Quaternion
				for i in a.track_get_key_count(t):
					var q := a.track_get_key_value(t,i) as Quaternion
					mx = maxf(mx, rad_to_deg(q0.angle_to(q)))
				line += "%s rot±%.1f° " % [bone, mx]
			elif ty == Animation.TYPE_POSITION_3D:
				var lo := Vector3(1e9,1e9,1e9)
				var hi := Vector3(-1e9,-1e9,-1e9)
				for i in a.track_get_key_count(t):
					var v := a.track_get_key_value(t,i) as Vector3
					lo = lo.min(v); hi = hi.max(v)
				line += "%s pos range %s " % [bone, hi-lo]
		print(line)
	quit()
