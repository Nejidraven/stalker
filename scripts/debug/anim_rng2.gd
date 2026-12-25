extends SceneTree
func _initialize():
	var sc:=(load("res://assets/stalker_character.glb") as PackedScene).instantiate()
	root.add_child(sc)
	var ap:=sc.find_child("AnimationPlayer",true,false) as AnimationPlayer
	load("res://scripts/player/anim_tweak.gd").soften_walk(ap)
	var names:=["run","run_rifle","run_pistol","run_machine_gun","walk_rifle","jump","jump_rifle","idle_rifle","walk"]
	for n in names:
		var a:=ap.get_animation(n)
		if a==null:
			print("NOANIM ",n); continue
		var line:String="A "+n+" len="+str(snappedf(a.length,0.01))+" | "
		for t in a.get_track_count():
			var path:=String(a.track_get_path(t)); var bone:=path.get_slice(":",1)
			if not (bone in ["Hips","Spine","Chest","UpperArm.L","UpperArm.R","LowerArm.L","LowerArm.R","Hand.L","Hand.R","Neck","Head"]): continue
			if a.track_get_type(t)==Animation.TYPE_ROTATION_3D:
				var ref:=a.track_get_key_value(t,0) as Quaternion; var m:=0.0
				for i in a.track_get_key_count(t): m=maxf(m,rad_to_deg(ref.angle_to(a.track_get_key_value(t,i) as Quaternion)))
				line+=bone+"="+str(snappedf(m,0.1))+" "
			elif a.track_get_type(t)==Animation.TYPE_POSITION_3D:
				var v0:=a.track_get_key_value(t,0) as Vector3; var mm:=0.0
				for i in a.track_get_key_count(t): mm=maxf(mm,(a.track_get_key_value(t,i) as Vector3).distance_to(v0))
				line+=bone+"_pos="+str(snappedf(mm,0.001))+" "
		print(line)
	quit()
