extends SceneTree
func _init():
	for p in ["res://assets/enemy_egregor.glb","res://assets/enemy_medium.glb","res://assets/armor_egregor_arms.glb","res://assets/armor_medium_arms.glb","res://assets/stalker_arms.glb"]:
		var t0 := Time.get_ticks_msec()
		var sc := load(p) as PackedScene
		var t1 := Time.get_ticks_msec()
		var inst := sc.instantiate()
		var ms := inst.find_children("*","MeshInstance3D",true,false)
		var info := ""
		for m in ms:
			var mi := m as MeshInstance3D
			info += " [%s aabb=%s surf=%d skin=%s]" % [mi.name, mi.get_aabb(), mi.mesh.get_surface_count(), mi.skin != null]
		print(p, " load ms=", t1-t0, " inst ms=", Time.get_ticks_msec()-t1, info)
	quit()
