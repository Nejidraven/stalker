extends SceneTree
## Проверка сетки рюкзака: размеры, перенос, обмен, сортировка, артефакты, характеристики. -- <папка>
var _t := 0.0
var _player: Node
var _level: Node
var _done := []
var _dir := ""
var _fail := 0

func _initialize() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	_level = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(_level)
	current_scene = _level
	_player = _level.get_node("Player")

func _once(k: String, at: float) -> bool:
	if _t >= at and not _done.has(k):
		_done.append(k)
		return true
	return false

func _shot(n: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [_dir, n])

func _item(n: String) -> Item:
	return load("res://resources/items/%s.tres" % n)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fail += 1
	print("SCRIPT ", "PASS " if cond else "FAIL ", what)

func _find(inv: Inventory, id: String) -> int:
	for i in inv.slots.size():
		if not inv.slots[i].is_empty() and String((inv.slots[i]["item"] as Item).id) == id:
			return i
	return -1

func _no_overlap(inv: Inventory) -> bool:
	for i in inv.slots.size():
		if inv.slots[i].is_empty():
			continue
		var r := inv.stack_rect(i)
		if r.end.x > Inventory.GRID_W or r.end.y > inv.grid_h or r.position.x < 0 or r.position.y < 0:
			return false
		if not inv.items_in(r, i).is_empty():
			return false
	return true

func _total(inv: Inventory, id: String) -> int:
	return inv.get_count(StringName(id))

func _process(delta: float) -> bool:
	_t += delta
	var inv := _player.get_node("Inventory") as Inventory
	var ui := _level.get_node("InventoryUI")
	if _once("fill", 0.6):
		for n in ["medkit", "ammo_545", "vodka", "shotgun", "bandage", "armor_stalker_medium", "antirad", "knife", "pistol", "machine_gun", "canned_food", "ammo_9x18", "artifact_jellyfish", "ammo_12"]:
			_ok(inv.dev_give(_item(n), 2 if _item(n).max_stack > 1 else 1), "give " + n)
		inv.dev_equip(&"primary", _item("ak74"))
		inv.dev_equip(&"armor", _item("armor_egregor_light"))
		_ok(_no_overlap(inv), "no overlap after give")
	if _once("ui", 1.5):
		ui.call("_set_open", true)
		ui.set("_selected", _find(inv, "armor_stalker_medium"))
		ui.call("_refresh")
	if _once("s1", 2.0):
		_shot("inv_armor_selected")
		# перенос на свободное место, отказ за край, обмен, слияние
		var bandage := _find(inv, "bandage")
		var free := inv.find_place(_item("bandage"))
		_ok(inv.move_to(bandage, free) and inv.slots[bandage]["pos"] == free, "move to free cell")
		_ok(not inv.move_to(bandage, Vector2i(Inventory.GRID_W, 0)), "move outside rejected")
		var vodka := _find(inv, "vodka")
		var antirad := _find(inv, "antirad")
		var pv: Vector2i = inv.slots[vodka]["pos"]
		var pa: Vector2i = inv.slots[antirad]["pos"]
		_ok(inv.move_to(vodka, pa) and inv.slots[antirad]["pos"] == pv and inv.slots[vodka]["pos"] == pa, "swap same size")
		var ak := _find(inv, "shotgun")
		var before: Vector2i = inv.slots[_find(inv, "bandage")]["pos"]
		inv.move_to(_find(inv, "bandage"), inv.slots[ak]["pos"])
		_ok(_no_overlap(inv), "no overlap after moving onto big item")
		var a9 := _total(inv, "ammo_9x18")
		inv.dev_spawn_at(Vector2i(9, 13), _item("ammo_9x18"))
		var half := inv.find_place(_item("ammo_9x18"))
		_ok(half.x >= 0, "free place exists")
		inv.sort_items()
		_ok(_no_overlap(inv), "no overlap after sort")
		_ok(_total(inv, "ammo_9x18") == a9 + 50, "sort keeps ammo count")
		var stacks := 0
		for slot in inv.slots:
			if not slot.is_empty() and String((slot["item"] as Item).id) == "ammo_9x18":
				stacks += 1
		_ok(stacks == ceili((a9 + 50) / 50.0), "sort merges stacks")
	if _once("art", 2.4):
		var j := _find(inv, "artifact_jellyfish")
		_ok(inv.use_slot(j, _player), "use artifact equips it")
		_ok(inv.get_equipped(&"artifact1") is Artifact, "artifact in slot 1")
		_ok(is_equal_approx(float(inv.get_modifiers()["radiation_heal"]), 0.5), "artifact modifier")
		_ok(is_equal_approx(float(_player.get("_mods")["damage"]), 0.25), "armor modifier reaches player")
		_player.set("radiation", 20.0)
		_player.set("health", 40.0)
		ui.set("_selected", _find(inv, "medkit"))
		ui.call("_refresh")
	if _once("s2", 2.9):
		_shot("inv_medkit_selected")
		var hp: float = _player.get("health")
		_ok(inv.use_slot(_find(inv, "medkit"), _player) and float(_player.get("health")) > hp, "medkit heals")
		_ok(inv.equip_from_backpack(_find(inv, "armor_stalker_medium")), "swap armor")
		_ok(_find(inv, "armor_egregor_light") >= 0 and _no_overlap(inv), "old armor back in grid")
		_ok(is_equal_approx(float(_player.get("_mods")["damage"]), 0.4), "new armor modifier")
		_ok(inv.unequip_to_backpack(&"artifact1") and _find(inv, "artifact_jellyfish") >= 0, "unequip artifact")
		# перетаскивание через обработчики интерфейса
		var k := _find(inv, "knife_tactical")
		var target := inv.find_place(_item("knife"))
		var data := {"type": "inventory_slot", "from": "bag", "index": k, "grab": Vector2i.ZERO}
		var at := Vector2(target * 50) + Vector2(20, 20)
		_ok(ui.call("_grid_can_drop", at, data), "ui can drop knife")
		ui.call("_grid_drop", at, data)
		_ok(inv.slots[k]["pos"] == target, "ui drop moves knife")
		ui.call("_on_sort_pressed")
	if _once("s3", 3.4):
		_shot("inv_sorted")
		ui.call("_set_open", false)
		_player.set("radiation", 20.0)
	if _once("heal", 3.6):
		inv.equip_from_backpack(_find(inv, "artifact_jellyfish"))
		_player.set("radiation", 20.0)
	if _once("heal2", 5.6):
		var r: float = _player.get("radiation")
		_ok(r < 19.3 and r > 18.0, "jellyfish removes radiation, now %.2f" % r)
		print("SCRIPT failures: ", _fail)
		quit()
	return false
