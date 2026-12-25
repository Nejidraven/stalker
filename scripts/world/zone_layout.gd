extends RefCounted
## Где проходит грунтовка и стоят ангары: этим пользуются ландшафт, расстановка деревьев, дорога и мутанты.

const ROAD: Array[Vector2] = [Vector2(-70, 41), Vector2(-48, 39), Vector2(-30, 35), Vector2(-12, 32.5),
	Vector2(4, 31), Vector2(22, 33), Vector2(40, 37), Vector2(70, 40)]
const ROAD_HALF := 2.4
## центр и поворот (градусы): проём ангара смотрит на дорогу
const HANGARS := [[Vector2(-20, 44), 180.0], [Vector2(23, 22), 0.0]]
const PAD_RADIUS := 8.0
const PAD_FALL := 6.0


static func road_nearest(p: Vector2) -> Vector2:
	var best := ROAD[0]
	for i in ROAD.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, ROAD[i], ROAD[i + 1])
		if p.distance_squared_to(q) < p.distance_squared_to(best):
			best = q
	return best


static func occupied(p: Vector2) -> bool:
	if p.distance_to(road_nearest(p)) < ROAD_HALF + 1.8:
		return true
	for h: Array in HANGARS:
		if p.distance_to(h[0]) < PAD_RADIUS + 1.0:
			return true
	return false
