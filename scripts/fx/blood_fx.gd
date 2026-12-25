extends RefCounted
## Эффекты попаданий по живым целям: брызги, кровавый туман, пятна на земле и стенах, лужа при смерти.
## Вызывается из цели (см. enemy_dummy.gd): BloodFx.hit(...), BloodFx.death(...), BloodFx.wound(...)

const MAX_SPLATS := 70
const BLOOD := Color(0.40, 0.012, 0.012)

static var _tex: ImageTexture
static var _soft: GradientTexture2D
static var _splats: Array = []


static func _splat_tex() -> ImageTexture:
	if _tex != null:
		return _tex
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.09
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.0
			var a := clampf((0.85 - d + n.get_noise_2d(x, y) * 0.4) * 4.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_tex = ImageTexture.create_from_image(img)
	return _tex


static func _soft_tex() -> GradientTexture2D:
	if _soft != null:
		return _soft
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_soft = GradientTexture2D.new()
	_soft.gradient = g
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	_soft.width = 64
	_soft.height = 64
	return _soft


static func _scene(source: Node) -> Node:
	var cs := source.get_tree().current_scene
	return cs if cs != null else source.get_tree().root


## Пятно крови на поверхности. grow_time > 0 — пятно растёт (лужа).
static func _splat(parent: Node, pos: Vector3, normal: Vector3, size: float, life: float = 25.0, grow_time: float = 0.12, track: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = _splat_tex()
	var shade := randf_range(0.7, 1.15)
	m.albedo_color = Color(BLOOD.r * shade, BLOOD.g * shade, BLOOD.b * shade, 0.92)
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var up := normal.normalized()
	var ref := Vector3.UP if absf(up.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var y := up.cross(x)
	var b := Basis(x, y, up) * Basis(Vector3.BACK, randf() * TAU)
	mi.global_transform = Transform3D(b, pos + up * randf_range(0.008, 0.016))
	var full := mi.scale
	mi.scale = full * 0.25
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", full, grow_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(life)
	tw.tween_property(m, "albedo_color:a", 0.0, 3.0)
	tw.tween_callback(mi.queue_free)
	if track:
		_splats.append(mi)
		while _splats.size() > MAX_SPLATS:
			var old: Variant = _splats.pop_front()
			if is_instance_valid(old):
				(old as Node).queue_free()
	return mi


static func _ray(source: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	if source is CollisionObject3D:
		query.exclude = [(source as CollisionObject3D).get_rid()]
	return source.get_world_3d().direct_space_state.intersect_ray(query)


static func _droplets(root: Node, pos: Vector3, dir: Vector3, amount: int, spread: float, v_min: float, v_max: float, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = maxi(amount, 4)
	p.lifetime = 0.75
	p.explosiveness = 0.97
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.7
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 5
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = BLOOD
	mesh.material = mat
	p.mesh = mesh
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.3).timeout.connect(p.queue_free)


static func _mist(root: Node, pos: Vector3, dir: Vector3, k: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = int(5.0 + 4.0 * k)
	p.lifetime = 0.42
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 50.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.0, -1.5, 0.0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.75))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_tex()
	mat.albedo_color = Color(0.55, 0.02, 0.02)
	q.material = mat
	p.mesh = q
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.0).timeout.connect(p.queue_free)


## Попадание: pos — точка, normal — наружу от цели, dir — направление пули, damage — нанесённый урон.
static func hit(source: Node3D, pos: Vector3, normal: Vector3, dir: Vector3, damage: float, head: bool) -> void:
	var root := _scene(source)
	if root == null:
		return
	var k := clampf(damage / 25.0, 0.6, 2.2) * (1.4 if head else 1.0)
	var back := (normal + Vector3.UP * 0.25).normalized()
	_droplets(root, pos + normal * 0.03, back, int(14.0 * k), 38.0, 1.5, 3.8 + k, 0.011)
	_mist(root, pos + normal * 0.03, back, k)
	# выходное отверстие: фонтанчик по ходу пули
	if k > 0.9:
		_droplets(root, pos + dir * 0.3, dir, int(7.0 * k), 22.0, 3.0, 6.0, 0.014)
	# пятно на поверхности за целью
	var wall := _ray(source, pos + dir * 0.2, pos + dir * 3.5)
	if not wall.is_empty():
		var d := (wall["position"] as Vector3).distance_to(pos)
		var wpos: Vector3 = wall["position"]
		var wn: Vector3 = wall["normal"]
		source.get_tree().create_timer(d / 18.0).timeout.connect(func() -> void: _splat(root, wpos, wn, randf_range(0.22, 0.4) * sqrt(k)))
	# капли на землю рядом
	for i in (3 if head else 2):
		var off := Vector3(randf_range(-0.45, 0.45), 0.0, randf_range(-0.45, 0.45))
		var g := _ray(source, pos + off + Vector3.UP * 0.2, pos + off + Vector3.DOWN * 3.0)
		if not g.is_empty():
			var gp: Vector3 = g["position"]
			var gn: Vector3 = g["normal"]
			source.get_tree().create_timer(randf_range(0.18, 0.4)).timeout.connect(func() -> void: _splat(root, gp, gn, randf_range(0.1, 0.3)))


## Смерть: мощный всплеск (без лужи).
static func death(source: Node3D, pos: Vector3) -> void:
	var root := _scene(source)
	if root == null:
		return
	_droplets(root, pos, Vector3.UP, 36, 70.0, 2.0, 5.5, 0.014)
	_mist(root, pos, Vector3.UP, 2.2)
