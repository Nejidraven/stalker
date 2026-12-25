extends SkeletonModifier3D
var txt := ""

func _process_modification() -> void:
	var sk := get_skeleton()
	var h: Vector3 = sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	var hd: Vector3 = sk.get_bone_global_pose(sk.find_bone("Head")).origin
	var fl: Vector3 = sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin
	var fr: Vector3 = sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin
	var u := hd - h
	txt = "hips=%s head=%s tilt_side=%.1f tilt_fwd=%.1f footL=%s footR=%s" % [str(h.snappedf(0.01)), str(hd.snappedf(0.01)), rad_to_deg(atan2(-u.x, u.y)), rad_to_deg(atan2(u.z, u.y)), str(fl.snappedf(0.01)), str(fr.snappedf(0.01))]
