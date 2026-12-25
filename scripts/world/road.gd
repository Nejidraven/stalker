extends Node3D
## Грунтовка с колеями поверх ландшафта и разбитые ангары возле неё.

const Layout := preload("res://scripts/world/zone_layout.gd")
const HANGAR := "res://assets/hangar_broken.glb"
const ACROSS: Array[float] = [-1.0, -0.72, -0.52, -0.32, 0.0, 0.32, 0.52, 0.72, 1.0]

@export var terrain_path: NodePath = ^"../Terrain"


func _ready() -> void:
	var terrain := get_node(terrain_path)
	_build_road(terrain)
	# аномалии у дороги садятся на землю
	for a: Node3D in get_node("../Anomalies").get_children():
		if a.name.begins_with("Road"):
			a.position.y = terrain.call("get_height", a.position.x, a.position.z)
	if ResourceLoader.exists(HANGAR):
		var scene := load(HANGAR) as PackedScene
		for h: Array in Layout.HANGARS:
			var hangar := scene.instantiate() as Node3D
			add_child(hangar)
			var c: Vector2 = h[0]
			hangar.position = Vector3(c.x, terrain.call("get_height", c.x, c.y), c.y)
			hangar.rotation.y = deg_to_rad(float(h[1]))
			for mesh: Node in hangar.find_children("*", "MeshInstance3D", true, false):
				(mesh as MeshInstance3D).create_trimesh_collision()


func _build_road(terrain: Node) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.35
	var points: Array[Vector2] = []
	for i in Layout.ROAD.size() - 1:
		var a := Layout.ROAD[i]
		var b := Layout.ROAD[i + 1]
		var n := int(a.distance_to(b))
		for k in n:
			points.append(a.lerp(b, float(k) / n))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for i in points.size():
		var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-dir.y, dir.x)
		var row: Array = []
		for u: float in ACROSS:
			var p := points[i] + side * u * (Layout.ROAD_HALF + noise.get_noise_2d(i * 1.7, u * 9.0) * 0.5)
			var rut := 1.0 if absf(absf(u) - 0.52) < 0.05 else 0.0
			var shade := 1.0 + noise.get_noise_2d(p.x * 3.0, p.y * 3.0) * 0.45 - rut * 0.3
			var color := Color(0.27, 0.22, 0.15) * shade
			if absf(u) > 0.9:
				color = color.lerp(Color(0.29, 0.31, 0.21), 0.75)
			color.a = 1.0
			var y: float = terrain.call("get_height", p.x, p.y)
			row.append([Vector3(p.x, y + 0.09 - rut * 0.02 - (0.05 if absf(u) > 0.9 else 0.0), p.y), color])
		rows.append(row)
	for i in rows.size() - 1:
		for k in ACROSS.size() - 1:
			for v: Array in [rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k], rows[i + 1][k + 1], rows[i][k + 1]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var road := MeshInstance3D.new()
	road.mesh = st.commit()
	road.material_override = mat
	add_child(road)
