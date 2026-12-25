extends SceneTree
func _initialize():
	var sc:=(load("res://assets/stalker_character.glb") as PackedScene).instantiate()
	root.add_child(sc)
	var ap:=sc.find_child("AnimationPlayer",true,false) as AnimationPlayer
	var rng:=func(an:String)->float:
		var a:=ap.get_animation(an); var best:=0.0
		for t in a.get_track_count():
			if String(a.track_get_path(t)).ends_with(":Head") and a.track_get_type(t)==Animation.TYPE_ROTATION_3D:
				var q0:=a.track_get_key_value(t,0) as Quaternion
				for i in a.track_get_key_count(t):
					best=maxf(best,rad_to_deg(q0.angle_to(a.track_get_key_value(t,i) as Quaternion)))
		return best
	for n in ["walk","run","walk_rifle","run_rifle","aim_walk_rifle"]:
		var before:float=rng.call(n)
		load("res://scripts/player/anim_tweak.gd").soften_walk(ap)
		print("HEAD ",n," ",snappedf(before,0.1)," -> ",snappedf(rng.call(n),0.1))
	quit()
