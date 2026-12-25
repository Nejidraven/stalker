extends Area3D
## Торговец на первой локации: прилавок под навесом и персонаж на общем скелете. F — разговор.

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const UI := preload("res://scripts/ui/trader_ui.gd")
const Anim := preload("res://scripts/world/trader_anim.gd")
const BODY := "res://assets/stalker_character.glb"
const SUIT := "res://assets/npc_trader.glb"
const ITEM := "res://resources/items/%s.tres"
const STOCK := {
	"bandage": 10, "medkit": 5, "antirad": 5, "canned_food": 10, "vodka": 6,
	"ammo_9x18": 200, "ammo_545": 300, "ammo_12": 60,
	"knife": 1, "pistol": 1, "ak74": 1, "shotgun": 1, "machine_gun": 1,
	"armor_egregor_light": 1, "armor_stalker_medium": 1,
}

@export var terrain_path: NodePath
@export var trader_name := "Сыч"

var stock: Dictionary = {}
var met := false
var anim: Anim
var _ui: CanvasLayer
var _away := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	collision_layer = 2
	collision_mask = 0
	monitoring = false
	add_to_group("interactable")
	add_to_group("npc")
	var terrain := get_node_or_null(terrain_path)
	if terrain != null:
		position.y = terrain.call("get_height", position.x, position.z)
	stock = STOCK.duplicate()
	var zone := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.3
	zone.shape = sphere
	zone.position = Vector3(0, 1.0, 1.2)
	add_child(zone)
	_build_camp()
	_build_body()


func get_prompt() -> String:
	return "Поговорить: " + trader_name


func interact(player: Node) -> void:
	if _ui == null:
		_ui = UI.new()
		add_child(_ui)
	_ui.call("open", self, player)


func _process(_delta: float) -> void:
	if get_tree().paused:
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or anim == null:
		return
	var dist := global_position.distance_to(p.global_position)
	anim.look_target = p.global_position + Vector3(0, 1.65, 0) if dist < 8.0 else null
	if dist < 4.0 and _away:
		_away = false
		anim.greet()
	elif dist > 9.0:
		_away = true


func _build_body() -> void:
	var body := (load(BODY) as PackedScene).instantiate() as Node3D
	add_child(body)
	var sk := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	SuitSkin.apply(sk, SUIT, {})
	var ap := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation("idle_loop"):
		ap.get_animation("idle_loop").loop_mode = Animation.LOOP_LINEAR
		ap.play("idle_loop")
	anim = Anim.new()
	sk.add_child(anim)


func _mat(color: Color, rough := 0.9, grain := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if grain:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.04
		var tex := NoiseTexture2D.new()
		tex.noise = noise
		tex.seamless = true
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.62, 0.6, 0.58))
		ramp.set_color(1, Color(1.15, 1.12, 1.08))
		tex.color_ramp = ramp
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.35, 2.2, 1.6)
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, solid := false, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		sb.position = pos
		add_child(sb)


func _build_camp() -> void:
	var wood := _mat(Color(0.33, 0.25, 0.16))
	var dark := _mat(Color(0.2, 0.16, 0.11))
	var tarp := _mat(Color(0.2, 0.25, 0.16), 1.0)
	var metal := _mat(Color(0.19, 0.2, 0.18), 0.6)
	for i in 3:   # столешница из досок
		_box(Vector3(1.7, 0.06, 0.17), Vector3(0, 1.035, 0.33 + i * 0.19), wood)
	for i in 6:   # передняя стенка
		_box(Vector3(0.26, 0.98 - 0.03 * (i % 2), 0.05), Vector3(-0.68 + i * 0.272, 0.49, 0.76), wood if i % 2 else dark)
	for x in [-0.82, 0.82]:
		_box(Vector3(0.07, 1.0, 0.55), Vector3(x, 0.5, 0.52), dark)
		for z in [-0.75, 0.95]:
			_box(Vector3(0.09, 2.45, 0.09), Vector3(x * 1.45, 1.22, z), dark, true)
	_box(Vector3(2.75, 0.035, 2.1), Vector3(0, 2.46, 0.1), tarp, false, Vector3(-5, 0, 0))
	_box(Vector3(0.75, 0.55, 0.5), Vector3(-1.25, 0.275, -0.25), metal, true, Vector3(0, 12, 0))
	_box(Vector3(0.6, 0.4, 0.4), Vector3(-1.22, 0.75, -0.25), dark, false, Vector3(0, -8, 0))
	_box(Vector3(0.7, 0.7, 0.6), Vector3(1.2, 0.35, -0.45), wood, true, Vector3(0, -15, 0))
	var solid := StaticBody3D.new()
	for spec: Array in [[Vector3(1.75, 1.06, 0.6), Vector3(0, 0.53, 0.52)], [Vector3(0.5, 1.8, 0.3), Vector3(0, 0.9, 0.0)]]:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = spec[0]
		cs.shape = shape
		cs.position = spec[1]
		solid.add_child(cs)
	add_child(solid)
	for g: Array in [["medkit", -0.62], ["canned_food", 0.55], ["vodka", 0.72]]:
		var item := load(ITEM % g[0]) as Item
		if item != null and item.world_model != "":
			var m := (load(item.world_model) as PackedScene).instantiate() as Node3D
			m.position = Vector3(g[1], 1.07, 0.55)
			m.rotation_degrees.y = 25.0 * g[1]
			add_child(m)
	var glow := _mat(Color(1.0, 0.72, 0.35), 0.5, false)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.66, 0.3)
	_box(Vector3(0.1, 0.15, 0.1), Vector3(0.75, 2.18, 0.8), glow)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.6, 2.05, 0.75)
	lamp.light_color = Color(1.0, 0.74, 0.45)
	lamp.light_energy = 0.9
	lamp.omni_range = 4.5
	add_child(lamp)
	var sign_label := Label3D.new()
	sign_label.text = trader_name.to_upper()
	sign_label.position = Vector3(0, 2.7, 1.1)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	UiStyle.style_label3d(sign_label, 56, UiStyle.AMBER)
	add_child(sign_label)
