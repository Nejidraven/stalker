extends SceneTree
func _initialize() -> void:
	for p in ["res://assets/anims_mixamo_walk.glb","res://assets/anims_mixamo.glb"]:
		var src: Node = (load(p) as PackedScene).instantiate()
		var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for n in ap.get_animation_list():
			var a := ap.get_animation(n)
			print("L ", p.get_file(), " ", n, " len=%.2f tracks=%d keys0=%d" % [a.length, a.get_track_count(), a.track_get_key_count(0) if a.get_track_count()>0 else 0])
	quit()
