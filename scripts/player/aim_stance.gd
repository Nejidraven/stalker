extends SkeletonModifier3D
## Стойка прицеливания: корпус довёрнут к цели (deg), чтобы правая рука не уходила за спину.
## Голова смотрит туда же, куда и раньше. Руки и оружие заданы относительно груди и поворачиваются вместе с ней.

var deg: float = 0.0
var w: float = 0.0


func _process_modification() -> void:
	if w < 0.001 or absf(deg) < 0.01:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var ang := deg_to_rad(deg * w)
	for e: Array in [["Spine", 0.4], ["Chest", 0.6], ["Neck", -0.5], ["Head", -0.5]]:
		var bone := sk.find_bone(e[0])
		if bone < 0:
			continue
		var parent := sk.get_bone_parent(bone)
		var g := sk.get_bone_global_pose(bone)
		var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var local := pg.affine_inverse() * Transform3D(Basis(Vector3.UP, ang * float(e[1])) * g.basis, g.origin)
		sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
