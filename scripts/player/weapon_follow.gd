extends SkeletonModifier3D
## Оружие от третьего лица держится за правую кисть: берётся итоговая поза руки после всех модификаторов,
## поэтому в ожидании, осмотре и на переходах оружие не «плавает» отдельно от рук.

var model: Node3D                      # модель в руках, дочерняя к кости Chest
var grip := Transform3D.IDENTITY       # кисть относительно оружия
var grip_l := Transform3D.IDENTITY     # левая кисть относительно оружия (цевьё)
var base := Transform3D.IDENTITY       # положение, которое задал weapon_controller
var kick := 0.0                        # отдача: назад, м
var kick_rot := 0.0                    # отдача: подброс, рад
var w := 0.0


func _process_modification() -> void:
	if model == null or not is_instance_valid(model):
		return
	if w < 0.001:
		return
	var sk := get_skeleton()
	var ch := sk.get_bone_global_pose(sk.find_bone("Chest"))
	var hand := sk.get_bone_global_pose(sk.find_bone("Hand.R"))
	var t: Transform3D = ch.affine_inverse() * hand * grip.affine_inverse()
	t.origin.z -= kick
	t.basis = Basis(Vector3.RIGHT, -kick_rot) * t.basis
	model.transform = base.interpolate_with(t, w)
	# левая кисть остаётся на цевье и на переходах между позами
	var ua := sk.find_bone("UpperArm.L")
	var la := sk.find_bone("LowerArm.L")
	var cur := sk.get_bone_global_pose(sk.find_bone("Hand.L"))
	var goal: Transform3D = ch * model.transform * grip_l
	var pole := sk.get_bone_global_pose(la).origin - sk.get_bone_global_pose(ua).origin
	var wp: GDScript = load("res://scripts/player/weapon_pose.gd")
	wp._arm(sk, "L", cur.interpolate_with(goal, w), pole.normalized())
