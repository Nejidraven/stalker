extends SkeletonModifier3D
## Левая рука от первого лица при хвате цевья: безымянный и мизинец загнуты под цевьё,
## чтобы палец не торчал справа от оружия. Кисть остаётся как в оригинальной анимации.

var w: float = 0.0   # 0..1

const CURL := [["Ring1.L", -95.0], ["Pinky1.L", -105.0], ["Ring2.L", -40.0], ["Pinky2.L", -40.0]]

var _ids: Dictionary = {}


func _bone(n: String) -> int:
	if not _ids.has(n):
		_ids[n] = get_skeleton().find_bone(n)
	return _ids[n]


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or w < 0.001:
		return
	for e: Array in CURL:
		var b := _bone(e[0])
		if b >= 0:
			var q := sk.get_bone_pose_rotation(b)
			sk.set_bone_pose_rotation(b, q * Quaternion(Vector3.RIGHT, deg_to_rad(float(e[1]) * w)))
