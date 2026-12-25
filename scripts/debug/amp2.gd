extends SceneTree
func _init():
	var m := (load("res://assets/stalker_character.glb") as PackedScene).instantiate()
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for n in ["walk","run"]:
		var a := ap.get_animation(n)
		print(n, " len ", a.length, " loop ", a.loop_mode)
		for t in a.get_track_count():
			var path: String = String(a.track_get_path(t))
			var bone: String = path.get_slice(":", 1)
			if a.track_get_type(t) != Animation.TYPE_ROTATION_3D or not (bone in ["Hips","Spine","Chest"]): continue
			var out: String = bone + " keys=" + str(a.track_get_key_count(t)) + ": "
			var cnt: int = a.track_get_key_count(t)
			for i in range(0, cnt, maxi(cnt/8,1)):
				var q := a.track_get_key_value(t,i) as Quaternion
				var e := q.get_euler() * 57.2958
				out += "(%.0f,%.0f,%.0f) " % [e.x,e.y,e.z]
			print(out)
	quit()
