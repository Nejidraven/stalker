extends SceneTree
func _initialize() -> void:
	var sk := (load("res://assets/stalker_character.glb") as PackedScene).instantiate().find_child("Skeleton3D", true, false) as Skeleton3D
	for n in ["Hips","Spine","Chest","UpperLeg.L","LowerLeg.L","Foot.L","UpperLeg.R"]:
		var i := sk.find_bone(n)
		if i < 0:
			print("B MISSING ", n)
			continue
		print("B ", n, " parent=", sk.get_bone_name(sk.get_bone_parent(i)) if sk.get_bone_parent(i) >= 0 else "-", " g=", sk.get_bone_global_rest(i).origin)
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if nm.contains("Leg") or nm.contains("Foot") or nm.contains("Toe") or nm.contains("IK"):
			print("B all ", nm)
	quit()
