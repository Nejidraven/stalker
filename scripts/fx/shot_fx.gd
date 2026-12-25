extends RefCounted
## Эффекты выстрела: вспышка-звезда с языками пламени, дым, искры, гильзы, летящая трассирующая полоса
## и попадания в твёрдые поверхности (искры, пыль, осколки). Всё процедурное, без внешних файлов.

const MAX_CASINGS := 30

static var _cache: Dictionary = {}
static var _casings: Array = []

# размеры вспышки по типу оружия: [звезда, длина пламени, ширина пламени, сила света]
const FLASH := {
	"pistol": [0.36, 0.30, 0.14, 2.8],
	"rifle": [0.52, 0.46, 0.20, 3.8],
	"machine_gun": [0.58, 0.52, 0.22, 4.2],
	"shotgun": [0.78, 0.80, 0.34, 5.5],
}


# --- Текстуры и материалы --------------------------------------------------

static func _gradient(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(cols)
	g.offsets = PackedFloat32Array(offs)
	return g


static func _curve(pts: Array) -> Curve:
	var c := Curve.new()
	for p in pts:
		c.add_point(p)
	return c


## Звезда вспышки: яркое ядро и несколько лучей разной длины.
static func _star_tex(seed_value: int) -> Texture2D:
	var key := "star%d" % seed_value
	if _cache.has(key):
		return _cache[key]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var spikes := []
	for i in 9:
		spikes.append([rng.randf() * TAU, rng.randf_range(0.5, 1.0), rng.randf_range(0.05, 0.13)])
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var dx := (x - c) / c
			var dy := (y - c) / c
			var r := sqrt(dx * dx + dy * dy)
			var a := atan2(dy, dx)
			var core := exp(-r * r * 16.0)
			var halo := 0.35 * exp(-r * r * 3.5)
			var v := core + halo
			for sp in spikes:
				var da := absf(wrapf(a - float(sp[0]), -PI, PI))
				var w: float = sp[2]
				v += exp(-(da * da) / (w * w)) * clampf(1.0 - r / float(sp[1]), 0.0, 1.0) * 0.9
			v *= clampf((1.0 - r) * 3.0, 0.0, 1.0)
			v = clampf(v, 0.0, 1.0)
			var hot := clampf(core * 1.4, 0.0, 1.0)
			var col := Color(1.0, 0.55, 0.15).lerp(Color(1.0, 0.97, 0.78), hot)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, v))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## Язык пламени вдоль ствола: ярко у дула, сужается и гаснет к концу (v: 0 у дула, 1 на конце).
static func _flame_tex() -> Texture2D:
	if _cache.has("flame"):
		return _cache["flame"]
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var vv := float(y) / (h - 1)
		var half := lerpf(0.7, 0.1, pow(vv, 0.7))
		for x in w:
			var uu := (float(x) / (w - 1)) * 2.0 - 1.0
			var across := exp(-pow(uu / half, 2.0) * 2.0)
			var v := across * pow(1.0 - vv, 1.3)
			var col := Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.95, 0.7), clampf(v * 1.6 - 0.3, 0.0, 1.0))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf(v, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_cache["flame"] = tex
	return tex


## Полоса трассера: яркая «голова» (v=1) и затухающий хвост (v=0).
static func _streak_tex() -> Texture2D:
	if _cache.has("streak"):
		return _cache["streak"]
	var w := 16
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var vv := float(y) / (h - 1)
		var along := pow(vv, 2.2)
		for x in w:
			var uu := (float(x) / (w - 1)) * 2.0 - 1.0
			var across := exp(-pow(uu / 0.5, 2.0) * 2.5)
			var v := across * along
			var col := Color(1.0, 0.7, 0.3).lerp(Color(1.0, 0.97, 0.8), clampf(v * 1.5, 0.0, 1.0))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf(v, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_cache["streak"] = tex
	return tex


static func _glow_material(tex: Texture2D, billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.disable_receive_shadows = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	return m


## Прямоугольник вдоль -Z: ширина width, длина length. UV: u поперёк, v вдоль (0 в начале, 1 на конце).
static func _plane_mesh(width: float, length: float, vertical: bool) -> ArrayMesh:
	var hw := width * 0.5
	var verts := PackedVector3Array()
	if vertical:
		verts = PackedVector3Array([Vector3(0, -hw, 0), Vector3(0, hw, 0), Vector3(0, hw, -length), Vector3(0, -hw, -length)])
	else:
		verts = PackedVector3Array([Vector3(-hw, 0, 0), Vector3(hw, 0, 0), Vector3(hw, 0, -length), Vector3(-hw, 0, -length)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


# --- Вспышка у дула --------------------------------------------------------

## Звезда-вспышка (всегда лицом к камере). Возвращает узел, который включается на долю секунды.
static func make_star(muzzle: Node3D) -> MeshInstance3D:
	var star := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	star.mesh = quad
	star.material_override = _glow_material(_star_tex(11), true)
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star.visible = false
	muzzle.add_child(star)
	return star


## Два перекрещённых языка пламени вдоль ствола (горизонтальный и вертикальный).
static func make_flames(muzzle: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.visible = false
	muzzle.add_child(holder)
	var mat := _glow_material(_flame_tex(), false)
	for vertical in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = _plane_mesh(1.0, 1.0, vertical)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
	return holder


## Включает вспышку: случайный вариант звезды, размер, поворот и сила света.
static func flash(star: MeshInstance3D, flames: Node3D, light: OmniLight3D, kind: String) -> void:
	var p: Array = FLASH.get(kind, FLASH["rifle"])
	var s: float = float(p[0]) * randf_range(0.8, 1.2)
	star.visible = true
	star.scale = Vector3(s, s, s)
	(star.material_override as StandardMaterial3D).albedo_texture = _star_tex(11 + randi() % 3 * 17)
	star.rotation.z = randf() * TAU
	flames.visible = true
	flames.rotation.z = randf() * PI
	var len: float = float(p[1]) * randf_range(0.75, 1.25)
	flames.scale = Vector3(float(p[2]) * randf_range(0.85, 1.15), float(p[2]) * randf_range(0.85, 1.15), len)
	light.visible = true
	light.light_color = Color(1.0, 0.72, 0.4)
	light.light_energy = float(p[3]) * randf_range(0.75, 1.15)
	light.omni_range = 7.0


# --- Дым, искры, гильзы ----------------------------------------------------

static func _timed_free(world: Node, node: Node, seconds: float) -> void:
	world.get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())


static func _soft_mat(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Fx.soft_dot()
	m.disable_receive_shadows = true
	return m


static func _particles(world: Node, pos: Vector3, amount: int, life: float, additive: bool, quad_size: float = 0.05) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.local_coords = false
	var quad := QuadMesh.new()
	quad.size = Vector2(quad_size, quad_size)
	quad.material = _soft_mat(additive)
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(p)
	p.global_position = pos
	return p


## Всё, что остаётся в воздухе после выстрела: дым, искры у дула, вылет гильзы.
static func muzzle_burst(world: Node, muzzle: Node3D, kind: String, player: Node) -> void:
	var pos := muzzle.global_position
	var dir := -muzzle.global_transform.basis.z.normalized()
	var big := kind == "shotgun"
	# дымок
	var smoke := _particles(world, pos + dir * 0.05, 3 if big else 2, 0.8, false, 0.3)
	smoke.direction = dir
	smoke.spread = 14.0
	smoke.initial_velocity_min = 0.5
	smoke.initial_velocity_max = 2.0 if big else 1.4
	smoke.gravity = Vector3(0.0, 0.5, 0.0)
	smoke.damping_min = 1.2
	smoke.damping_max = 2.0
	smoke.scale_amount_min = 0.4
	smoke.scale_amount_max = 0.7
	smoke.scale_amount_curve = _curve([Vector2(0, 0.3), Vector2(1, 1.0)])
	smoke.color_ramp = _gradient([Color(0.8, 0.78, 0.74, 0.0), Color(0.78, 0.76, 0.72, 0.12), Color(0.6, 0.6, 0.6, 0.0)], [0.0, 0.18, 1.0])
	smoke.emitting = true
	_timed_free(world, smoke, 1.2)
	# искры и раскалённые частицы из дула
	var sparks := _particles(world, pos, 10 if big else 6, 0.4, true)
	sparks.direction = dir
	sparks.spread = 22.0
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 9.0
	sparks.gravity = Vector3(0.0, -7.0, 0.0)
	sparks.damping_min = 1.0
	sparks.damping_max = 3.0
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.2
	sparks.color_ramp = _gradient([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.55, 0.15, 0.9), Color(0.6, 0.15, 0.0, 0.0)], [0.0, 0.4, 1.0])
	sparks.emitting = true
	_timed_free(world, sparks, 0.8)
	# гильза: у дробовика вылетает позже (передёргивание затвора)
	if kind != "knife":
		var delay := 0.45 if big else 0.0
		var basis := muzzle.global_transform.basis
		var origin := pos - dir * (0.30 if kind != "pistol" else 0.12)
		if delay > 0.0:
			world.get_tree().create_timer(delay).timeout.connect(func() -> void:
				if is_instance_valid(world):
					_eject_casing(world, origin, basis, kind, player))
		else:
			_eject_casing(world, origin, basis, kind, player)


static func _eject_casing(world: Node, origin: Vector3, basis: Basis, kind: String, player: Node) -> void:
	var body := RigidBody3D.new()
	var shotgun := kind == "shotgun"
	var radius := 0.010 if shotgun else (0.0065 if kind == "pistol" else 0.0055)
	var height := 0.06 if shotgun else (0.028 if kind == "pistol" else 0.042)
	body.mass = 0.02
	body.collision_layer = 0
	body.collision_mask = 1
	body.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.7
	body.physics_material_override = pm
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	var mat := StandardMaterial3D.new()
	if shotgun:
		mat.albedo_color = Color(0.72, 0.1, 0.07)
		mat.roughness = 0.55
	else:
		mat.albedo_color = Color(0.88, 0.66, 0.26)
		mat.metallic = 0.9
		mat.roughness = 0.32
	cm.material = mat
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	world.add_child(body)
	if player is PhysicsBody3D:
		body.add_collision_exception_with(player as PhysicsBody3D)
	body.global_position = origin + basis.y * 0.03 + basis.x * 0.03
	body.global_basis = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
	var vel := basis.x * randf_range(1.6, 2.6) + basis.y * randf_range(1.2, 2.0) - basis.z * randf_range(-0.4, 0.6)
	body.linear_velocity = vel
	body.angular_velocity = Vector3(randf_range(-25, 25), randf_range(-25, 25), randf_range(-25, 25))
	_casings.append(body)
	if _casings.size() > MAX_CASINGS:
		var old = _casings.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	_timed_free(world, body, 6.0)


# --- Трассер ---------------------------------------------------------------

## Светящаяся полоса, которая летит от дула к цели (не статичная линия).
static func tracer(world: Node, from: Vector3, to: Vector3) -> void:
	var total := from.distance_to(to)
	if total < 1.5:
		return
	var dir := (to - from) / total
	var start := from + dir * minf(0.6, total * 0.3)
	var dist := start.distance_to(to)
	var seg := minf(3.2, dist)
	var speed := 260.0
	var root := Node3D.new()
	world.add_child(root)
	var mat := _glow_material(_streak_tex(), false)
	for vertical in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = _plane_mesh(0.05, 1.0, vertical)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	root.global_position = start
	root.look_at(to, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	root.scale = Vector3(1, 1, 0.01)
	var duration := (dist + seg) / speed
	var tween := root.create_tween()
	tween.tween_method(func(t: float) -> void:
		var head := minf(speed * t, dist)
		var tail := maxf(speed * t - seg, 0.0)
		root.global_position = start + dir * tail
		root.scale = Vector3(1, 1, maxf(head - tail, 0.01)), 0.0, duration, duration)
	tween.tween_callback(root.queue_free)


# --- Попадание в твёрдую поверхность ---------------------------------------

static func impact(world: Node, point: Vector3, normal: Vector3, tint: Color = Color(0.55, 0.5, 0.42)) -> void:
	var pos := point + normal * 0.03
	# вспышка-искра в момент попадания
	var flash_mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	flash_mi.mesh = q
	flash_mi.material_override = _glow_material(_star_tex(11), true)
	flash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(flash_mi)
	flash_mi.global_position = pos
	flash_mi.rotation.z = randf() * TAU
	_timed_free(world, flash_mi, 0.05)
	# искры
	var sparks := _particles(world, pos, 12, 0.5, true)
	sparks.direction = normal
	sparks.spread = 50.0
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 6.5
	sparks.gravity = Vector3(0.0, -9.8, 0.0)
	sparks.damping_min = 0.5
	sparks.damping_max = 1.5
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.2
	sparks.color_ramp = _gradient([Color(1.0, 0.97, 0.75, 1.0), Color(1.0, 0.6, 0.2, 0.9), Color(0.5, 0.1, 0.0, 0.0)], [0.0, 0.35, 1.0])
	sparks.emitting = true
	_timed_free(world, sparks, 0.9)
	# облачко пыли
	var dust := _particles(world, pos, 8, 0.9, false, 0.35)
	dust.direction = normal
	dust.spread = 45.0
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.6
	dust.gravity = Vector3(0.0, 0.25, 0.0)
	dust.damping_min = 1.5
	dust.damping_max = 2.5
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.0
	dust.scale_amount_curve = _curve([Vector2(0, 0.3), Vector2(1, 1.0)])
	var dust_c := tint.lightened(0.15)
	dust.color_ramp = _gradient([Color(dust_c.r, dust_c.g, dust_c.b, 0.0), Color(dust_c.r, dust_c.g, dust_c.b, 0.45), Color(dust_c.r, dust_c.g, dust_c.b, 0.0)], [0.0, 0.12, 1.0])
	dust.emitting = true
	_timed_free(world, dust, 1.4)
	# осколки
	var chips := CPUParticles3D.new()
	chips.one_shot = true
	chips.emitting = false
	chips.amount = 6
	chips.lifetime = 0.9
	chips.explosiveness = 1.0
	chips.local_coords = false
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, 0.025)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = tint.darkened(0.25)
	cmat.roughness = 0.9
	box.material = cmat
	chips.mesh = box
	chips.direction = normal
	chips.spread = 60.0
	chips.initial_velocity_min = 2.0
	chips.initial_velocity_max = 5.0
	chips.gravity = Vector3(0.0, -12.0, 0.0)
	chips.angular_velocity_min = -540.0
	chips.angular_velocity_max = 540.0
	chips.scale_amount_min = 0.5
	chips.scale_amount_max = 1.4
	world.add_child(chips)
	chips.global_position = pos
	chips.emitting = true
	_timed_free(world, chips, 1.3)
