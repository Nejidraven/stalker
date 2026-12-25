extends SceneTree
func _init():
	var m := (load("res://assets/stalker_character.glb") as PackedScene).instantiate()
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var a := ap.get_animation("walk")
	var tr := -1
	for t in a.get_track_count():
		if String(a.track_get_path(t)).ends_with(":Chest") and a.track_get_type(t) == Animation.TYPE_ROTATION_3D: tr = t
	var mx := 0.0
	for i in a.track_get_key_count(tr): mx = maxf(mx, absf((a.track_get_key_value(tr, i) as Quaternion).y))
	print("path ", a.track_get_path(tr), " before max y=", mx)
	load("res://scripts/player/anim_tweak.gd").soften_walk(ap)
	mx = 0.0
	for i in a.track_get_key_count(tr): mx = maxf(mx, absf((a.track_get_key_value(tr, i) as Quaternion).y))
	print("after max y=", mx)
	quit()
