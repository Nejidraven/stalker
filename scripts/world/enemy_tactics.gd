extends RefCounted
## Проходимость уровня (сетка для поиска пути) и подбор укрытий для врагов.

const HALF := 70                 # сетка от -HALF до HALF метров
const STEP := 1.0

static var _grid: AStarGrid2D
static var _level_id := 0


## Сетка строится один раз на уровень: клетка занята, если в ней стоит что-то неподвижное.
static func build(who: Node3D) -> void:
	var level := who.get_tree().current_scene
	var id := level.get_instance_id() if level != null else 1
	if _grid != null and _level_id == id:
		return
	_level_id = id
	var terrain: Node = level.get_node_or_null("Terrain") if level != null else null
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(-HALF, -HALF, HALF * 2, HALF * 2)
	_grid.cell_size = Vector2(STEP, STEP)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var space := who.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.1, 0.8)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	for x in range(-HALF, HALF):
		for z in range(-HALF, HALF):
			var y: float = terrain.call("get_height", float(x), float(z)) if terrain != null else 0.0
			q.transform = Transform3D(Basis.IDENTITY, Vector3(x, y + 1.05, z))
			for hit: Dictionary in space.intersect_shape(q, 4):
				if not (hit["collider"] is CharacterBody3D):
					_grid.set_point_solid(Vector2i(x, z), true)
					break


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi(p.x), -HALF, HALF - 1), clampi(roundi(p.z), -HALF, HALF - 1))


static func walkable(p: Vector3) -> bool:
	return _grid != null and not _grid.is_point_solid(_cell(p))


static func _free_cell(c: Vector2i) -> Vector2i:
	if not _grid.is_point_solid(c):
		return c
	for r in [1, 2, 3]:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var n := c + Vector2i(dx, dz)
				if _grid.region.has_point(n) and not _grid.is_point_solid(n):
					return n
	return c


static func segment_clear(a: Vector3, b: Vector3) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var n := int(d.length() / 0.35) + 1
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		if not walkable(a.lerp(b, t)):
			return false
	return true


## Путь в обход построек: список точек, лишние промежуточные убраны.
static func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _grid == null:
		out.append(to)
		return out
	var ids := _grid.get_id_path(_free_cell(_cell(from)), _free_cell(_cell(to)), true)
	if ids.is_empty():
		out.append(to)
		return out
	var pts: Array[Vector3] = []
	for c: Vector2i in ids:
		pts.append(Vector3(c.x, from.y, c.y))
	if walkable(to) and Vector2(pts[-1].x - to.x, pts[-1].z - to.z).length() < 1.5:
		pts[-1] = Vector3(to.x, from.y, to.z)
	var at := from
	var i := 0
	while i < pts.size():
		var j := mini(pts.size() - 1, i + 14)
		while j > i and not segment_clear(at, pts[j]):
			j -= 1
		out.append(pts[j])
		at = pts[j]
		i = j + 1
	return out


static func _blocked(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, skip: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = skip
	return not space.intersect_ray(q).is_empty()


## Укрытие рядом: hide — где пуля не достанет, peek — куда высунуться, side — в какую сторону
## наклон (+1 вправо, -1 влево, 0 — встать из-за низкого укрытия), low — можно только сидя.
static func find_cover(who: Node3D, threat: Vector3, taken: Array[Vector3], avoid: Vector3, skip: Array[RID]) -> Dictionary:
	if _grid == null:
		return {}
	var space := who.get_world_3d().direct_space_state
	var terrain: Node = who.get_tree().current_scene.get_node_or_null("Terrain")
	var me := who.global_position
	var eye := threat + Vector3.UP * 1.6
	var best := {}
	var best_score := INF
	for r: float in [1.5, 3.0, 4.5, 6.0, 8.0, 10.0, 13.0]:
		var count := int(r * 3.0) + 8
		for k in count:
			var a := TAU * float(k) / float(count) + r
			var h := me + Vector3(sin(a) * r, 0.0, cos(a) * r)
			if not walkable(h):
				continue
			if terrain != null:
				h.y = terrain.call("get_height", h.x, h.z)
			var to_threat := Vector3(threat.x - h.x, 0.0, threat.z - h.z)
			var dist := to_threat.length()
			if dist < 7.0 or dist > 30.0 or h.distance_to(avoid) < 3.5:
				continue
			var score := r + absf(dist - 15.0) * 0.45 + randf() * 2.5
			for t: Vector3 in taken:
				if h.distance_to(t) < 5.0:
					score += 12.0
			if score >= best_score:
				continue
			if not _blocked(space, eye, h + Vector3.UP * 0.65, skip) or not _blocked(space, eye, h + Vector3.UP * 1.05, skip):
				continue
			var low := not _blocked(space, eye, h + Vector3.UP * 1.62, skip)
			if low:
				best = {"hide": h, "peek": h, "side": 0.0, "low": true}
				best_score = score
				continue
			var fwd := to_threat / dist
			var right := fwd.cross(Vector3.UP)
			var found := false
			var sides := [1.0, -1.0] if randf() < 0.5 else [-1.0, 1.0]
			for d: float in [0.3, 0.55, 0.8, 1.1]:
				for s: float in sides:
					var p := h + right * s * d
					var head := p + right * s * 0.38 + Vector3.UP * 1.5
					if walkable(p) and segment_clear(h, p) and not _blocked(space, head, eye, skip):
						best = {"hide": h, "peek": p, "side": s, "low": false}
						best_score = score
						found = true
						break
				if found:
					break
	return best
