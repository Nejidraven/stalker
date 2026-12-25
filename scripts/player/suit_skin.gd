class_name SuitSkin
extends RefCounted
## Подмена внешнего вида на готовом скелете: меш костюма из glb ставится на тот же скелет,
## а прежние меши прячутся. Пустой путь возвращает всё как было.


static func apply(sk: Skeleton3D, path: String, state: Dictionary, cast_shadow: bool = true) -> void:
	if sk == null:
		return
	var old := state.get("mesh") as MeshInstance3D
	if old != null and is_instance_valid(old):
		old.queue_free()
	state.erase("mesh")
	var hidden: Array = state.get("hidden", [])
	for h: Variant in hidden:
		if is_instance_valid(h):
			(h as MeshInstance3D).visible = true
	hidden.clear()
	state["hidden"] = hidden
	if path == "" or not ResourceLoader.exists(path):
		return
	var scene := _get_scene(path)
	if scene == null:
		return
	var inst := scene.instantiate()
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		inst.free()
		return
	var suit := found[0] as MeshInstance3D
	for child in sk.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			(child as MeshInstance3D).visible = false
			hidden.append(child)
	suit.get_parent().remove_child(suit)
	inst.free()
	# Кисти и лицо в glb брони — заглушка без текстур: ставим материал самой модели игрока (уже загружен)
	var base_mat: Material = state.get("base_mat") as Material
	if base_mat == null:
		for h2: Variant in hidden:
			var bm := h2 as MeshInstance3D
			if bm != null and bm.mesh != null:
				for i in bm.mesh.get_surface_count():
					var m2 := bm.get_active_material(i)
					if m2 != null and String(m2.resource_name).contains("f685e55a"):
						base_mat = m2
						break
			if base_mat != null:
				break
	if base_mat != null:
		state["base_mat"] = base_mat
		for i in suit.mesh.get_surface_count():
			var sm := suit.mesh.surface_get_material(i)
			if sm != null and String(sm.resource_name).contains("f685e55a"):
				suit.set_surface_override_material(i, base_mat)
	suit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sk.add_child(suit)
	suit.transform = Transform3D.IDENTITY
	suit.skeleton = suit.get_path_to(sk)
	state["mesh"] = suit


## Фоновая подгрузка glb брони (чтобы надевание не вешало игру на загрузке текстур)
static func prefetch(path: String) -> void:
	if path != "" and ResourceLoader.exists(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(path)


static func _get_scene(path: String) -> PackedScene:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as PackedScene
	return load(path) as PackedScene
