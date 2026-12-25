extends SceneTree
func _init():
	var p := "res://assets/armor_medium_arms.glb"
	var imp := ConfigFile.new(); imp.load(p+".import")
	var scn := String(imp.get_value("remap","path"))
	print(scn, " ", FileAccess.get_file_as_bytes(scn).size())
	for d in ResourceLoader.get_dependencies(scn):
		var t0 := Time.get_ticks_msec()
		var r := load(d.get_slice("::",2) if "::" in d else d)
		print(d.get_file(), " ", Time.get_ticks_msec()-t0, " ", r)
	var t1 := Time.get_ticks_msec()
	var sc := load(scn)
	print("scn ", Time.get_ticks_msec()-t1)
	quit()
