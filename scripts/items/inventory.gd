class_name Inventory
extends Node
## Рюкзак игрока: сетка клеток и лимит по весу. Предмет занимает item.grid_size клеток.
## Стопка: {"item": Item, "count": int, "pos": Vector2i}, свободная запись: {}.
## Номер стопки в slots не меняется, пока она лежит в рюкзаке.
## Всё локально (одиночная игра), сервера нет.

signal changed
signal item_added(item: Item, amount: int)
signal rejected(item: Item, reason: String)
## Сигнал вызывается из inventory_ui.gd, поэтому анализатор считает его неиспользуемым
@warning_ignore("unused_signal")
signal item_dropped(item: Item, amount: int)

## Максимальный переносимый вес, кг
@export var max_weight: float = 50.0
@export var money: int = 1500
## Ширина и высота сетки рюкзака в клетках
const GRID_W := 10
@export var grid_h: int = 14

## Слоты снаряжения: слот -> Item (по одному предмету в слоте)
const SLOT_PRIMARY := &"primary"
const SLOT_PISTOL := &"pistol"
const SLOT_MELEE := &"melee"
const SLOT_ARMOR := &"armor"
const ARTIFACT_SLOTS: Array[StringName] = [&"artifact1", &"artifact2", &"artifact3"]
const NOWHERE := Vector2i(-1, -1)

## Экипировали или сняли предмет в слоте снаряжения
signal equipment_changed(slot_name: StringName)

var slots: Array[Dictionary] = []
var equipment: Dictionary = {}


func is_slot_empty(index: int) -> bool:
	return index < 0 or index >= slots.size() or slots[index].is_empty()


func get_total_weight() -> float:
	var total := 0.0
	for slot in slots:
		if slot.is_empty():
			continue
		var item: Item = slot["item"]
		total += item.weight * int(slot["count"])
	for equipped: Item in equipment.values():
		total += equipped.weight
	return total


# --- Сетка -----------------------------------------------------------------

## Индексы стопок, которые пересекают прямоугольник клеток.
func items_in(rect: Rect2i, ignore: int = -1) -> Array[int]:
	var out: Array[int] = []
	for i in range(slots.size()):
		if i == ignore or slots[i].is_empty():
			continue
		if rect.intersects(stack_rect(i)):
			out.append(i)
	return out


func stack_rect(index: int) -> Rect2i:
	return Rect2i(slots[index]["pos"], (slots[index]["item"] as Item).grid_size)


func _inside(rect: Rect2i) -> bool:
	return rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= GRID_W and rect.end.y <= grid_h


func fits(item: Item, pos: Vector2i, ignore: int = -1) -> bool:
	var rect := Rect2i(pos, item.grid_size)
	return _inside(rect) and items_in(rect, ignore).is_empty()


## Первое свободное место под предмет (по строкам) или NOWHERE.
func find_place(item: Item) -> Vector2i:
	for y in range(grid_h - item.grid_size.y + 1):
		for x in range(GRID_W - item.grid_size.x + 1):
			if fits(item, Vector2i(x, y)):
				return Vector2i(x, y)
	return NOWHERE


func _new_stack(item: Item, count: int, pos: Vector2i) -> int:
	var stack := {"item": item, "count": count, "pos": pos}
	for i in range(slots.size()):
		if slots[i].is_empty():
			slots[i] = stack
			return i
	slots.append(stack)
	return slots.size() - 1


func _snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in slots:
		out.append(slot.duplicate())
	return out


## Раскладывает amount штук: сначала в неполные стопки, потом в свободные места.
## Всё или ничего.
func _insert(item: Item, amount: int) -> bool:
	var backup := _snapshot()
	var remaining := amount
	for slot in slots:
		if remaining <= 0:
			break
		if slot.is_empty() or (slot["item"] as Item).id != item.id:
			continue
		var to_add := mini(item.max_stack - int(slot["count"]), remaining)
		if to_add > 0:
			slot["count"] = int(slot["count"]) + to_add
			remaining -= to_add
	while remaining > 0:
		var pos := find_place(item)
		if pos == NOWHERE:
			slots = backup
			return false
		var chunk := mini(maxi(item.max_stack, 1), remaining)
		_new_stack(item, chunk, pos)
		remaining -= chunk
	return true


## Автосортировка: объединяет неполные стопки и укладывает крупные предметы первыми.
func sort_items() -> void:
	var totals: Dictionary = {}
	for slot in slots:
		if slot.is_empty():
			continue
		var item: Item = slot["item"]
		if not totals.has(item.id):
			totals[item.id] = {"item": item, "count": 0}
		totals[item.id]["count"] += int(slot["count"])
	var stacks: Array[Dictionary] = []
	for entry: Dictionary in totals.values():
		var left: int = entry["count"]
		var item: Item = entry["item"]
		while left > 0:
			var chunk := mini(maxi(item.max_stack, 1), left)
			stacks.append({"item": item, "count": chunk})
			left -= chunk
	stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x: Item = a["item"]
		var y: Item = b["item"]
		if x.grid_size.y != y.grid_size.y:
			return x.grid_size.y > y.grid_size.y
		if x.category != y.category:
			return x.category < y.category
		if x.grid_size.x != y.grid_size.x:
			return x.grid_size.x > y.grid_size.x
		if x.display_name != y.display_name:
			return x.display_name < y.display_name
		return int(a["count"]) > int(b["count"]))
	var backup := _snapshot()
	slots.clear()
	for stack in stacks:
		var pos := find_place(stack["item"])
		if pos == NOWHERE:
			slots = backup   # почти полный рюкзак: оставляем как было
			rejected.emit(stack["item"], "Не удалось разложить")
			return
		_new_stack(stack["item"], stack["count"], pos)
	changed.emit()


# --- Снаряжение ---------------------------------------------------------------

## В какой слот снаряжения подходит предмет (пустое имя, если ни в какой).
static func equipment_slot_for(item: Item) -> StringName:
	if item is Armor:
		return SLOT_ARMOR
	if item is Artifact:
		return ARTIFACT_SLOTS[0]
	if item is Weapon:
		var wslot := (item as Weapon).slot
		if wslot == 1:
			return SLOT_PISTOL
		return SLOT_MELEE if wslot == 3 else SLOT_PRIMARY
	return &""


static func slot_accepts(slot_name: StringName, item: Item) -> bool:
	if item is Artifact:
		return ARTIFACT_SLOTS.has(slot_name)
	return slot_name != &"" and slot_name == equipment_slot_for(item)


## Слот для быстрого надевания: у артефактов первый свободный.
func target_slot_for(item: Item) -> StringName:
	if item is Artifact:
		for slot_name in ARTIFACT_SLOTS:
			if not equipment.has(slot_name):
				return slot_name
	return equipment_slot_for(item)


## Суммарное действие брони и артефактов. override: что было бы с другими предметами в слотах.
func get_modifiers(override: Dictionary = {}) -> Dictionary:
	var worn := equipment.duplicate()
	worn.merge(override, true)
	var m := {"damage": 0.0, "radiation": 0.0, "health_regen": 0.0, "stamina_regen": 0.0, "radiation_heal": 0.0}
	for item: Item in worn.values():
		if item is Armor:
			m["damage"] += (item as Armor).damage_reduction
			m["radiation"] += (item as Armor).radiation_protection
		elif item is Artifact:
			var art := item as Artifact
			m["damage"] += art.damage_reduction
			m["radiation"] += art.radiation_protection
			m["health_regen"] += art.health_regen
			m["stamina_regen"] += art.stamina_regen
			m["radiation_heal"] += art.radiation_heal
	m["damage"] = clampf(m["damage"], 0.0, 0.9)
	m["radiation"] = clampf(m["radiation"], 0.0, 0.9)
	return m


func get_equipped(slot_name: StringName) -> Item:
	return equipment.get(slot_name) as Item


func is_equipped(item: Item) -> bool:
	for equipped: Item in equipment.values():
		if equipped.id == item.id:
			return true
	return false


## Надевает предмет из стопки рюкзака. Если слот занят, прежний предмет
## возвращается в рюкзак (на то же место, если помещается). slot_name можно не указывать.
func equip_from_backpack(index: int, slot_name: StringName = &"") -> bool:
	if is_slot_empty(index):
		return false
	var item: Item = slots[index]["item"]
	var target := slot_name if slot_name != &"" else target_slot_for(item)
	if not slot_accepts(target, item):
		return false
	var old := get_equipped(target)
	var pos: Vector2i = slots[index]["pos"]
	var backup := _snapshot()

	slots[index]["count"] = int(slots[index]["count"]) - 1
	if int(slots[index]["count"]) <= 0:
		slots[index] = {}
	if old != null:
		var back := pos if fits(old, pos) else find_place(old)
		if back == NOWHERE:
			slots = backup
			rejected.emit(item, "Нет места")
			return false
		_new_stack(old, 1, back)
	equipment[target] = item
	equipment_changed.emit(target)
	changed.emit()
	return true


## Снимает предмет из слота в рюкзак: в клетку to (там должно быть свободно)
## или в первое свободное место.
func unequip_to_backpack(slot_name: StringName, to: Vector2i = NOWHERE) -> bool:
	var item := get_equipped(slot_name)
	if item == null:
		return false
	var pos := to
	if pos != NOWHERE:
		if not fits(item, pos):
			return false
	else:
		pos = find_place(item)
		if pos == NOWHERE:
			rejected.emit(item, "Нет места")
			return false
	_new_stack(item, 1, pos)
	equipment.erase(slot_name)
	equipment_changed.emit(slot_name)
	changed.emit()
	return true


## Забирает предмет из слота снаряжения совсем (для выбрасывания на землю).
func take_equipped(slot_name: StringName) -> Item:
	var item := get_equipped(slot_name)
	if item == null:
		return null
	equipment.erase(slot_name)
	equipment_changed.emit(slot_name)
	changed.emit()
	return item


func get_count(item_id: StringName) -> int:
	var total := 0
	for slot in slots:
		if slot.is_empty():
			continue
		var item: Item = slot["item"]
		if item.id == item_id:
			total += int(slot["count"])
	return total


## Убирает из рюкзака до amount штук предмета с таким id (из любых ячеек).
## Возвращает, сколько реально убрано.
func remove_item(item_id: StringName, amount: int) -> int:
	var left := amount
	for i in range(slots.size() - 1, -1, -1):   # с конца: сначала неполные стопки
		if left <= 0:
			break
		if slots[i].is_empty():
			continue
		var slot_item: Item = slots[i]["item"]
		if slot_item.id != item_id:
			continue
		var take := mini(left, int(slots[i]["count"]))
		slots[i]["count"] = int(slots[i]["count"]) - take
		if int(slots[i]["count"]) <= 0:
			slots[i] = {}
		left -= take
	if left < amount:
		changed.emit()
	return amount - left


## Кладёт предмет в рюкзак. Всё или ничего: если не влезает по весу или по месту, ничего не добавляется.
func add_item(item: Item, amount: int = 1) -> bool:
	if item == null or amount <= 0:
		return false
	if get_total_weight() + item.weight * amount > max_weight:
		rejected.emit(item, "Слишком тяжело")
		return false
	if not _insert(item, amount):
		rejected.emit(item, "Нет места")
		return false
	item_added.emit(item, amount)
	changed.emit()
	return true


## Убирает из ячейки до amount штук. Возвращает, сколько реально убрано.
func remove_from_slot(index: int, amount: int = 1) -> int:
	if is_slot_empty(index) or amount <= 0:
		return 0
	var slot := slots[index]
	var removed := mini(amount, int(slot["count"]))
	slot["count"] = int(slot["count"]) - removed
	if int(slot["count"]) <= 0:
		slots[index] = {}
	changed.emit()
	return removed


## Переносит стопку в клетку pos: на свободное место, слиянием с такой же стопкой
## или обменом с единственным предметом, который мешает. apply = false только проверяет.
func move_to(from: int, pos: Vector2i, apply: bool = true) -> bool:
	if is_slot_empty(from):
		return false
	var moving := slots[from]
	var item: Item = moving["item"]
	var rect := Rect2i(pos, item.grid_size)
	if not _inside(rect):
		return false
	var hits := items_in(rect, from)
	if hits.is_empty():
		if apply:
			moving["pos"] = pos
			changed.emit()
		return true
	if hits.size() != 1:
		return false
	var other := slots[hits[0]]
	var other_item: Item = other["item"]
	if other_item.id == item.id and int(other["count"]) < other_item.max_stack:
		if apply:
			var moved := mini(other_item.max_stack - int(other["count"]), int(moving["count"]))
			other["count"] = int(other["count"]) + moved
			moving["count"] = int(moving["count"]) - moved
			if int(moving["count"]) <= 0:
				slots[from] = {}
			changed.emit()
		return true
	# обмен местами: второй предмет должен поместиться там, откуда забрали первый
	var old: Vector2i = moving["pos"]
	var other_old: Vector2i = other["pos"]
	moving["pos"] = pos
	other["pos"] = old
	var back := Rect2i(old, other_item.grid_size)
	var ok := _inside(back) and items_in(back, hits[0]).is_empty()
	if not ok or not apply:
		moving["pos"] = old
		other["pos"] = other_old
		return ok
	changed.emit()
	return true


# --- Консоль разработчика (клавиша «ё») -----------------------------------------
# Выдают предметы из воздуха, лимит по весу не проверяют. Нужно только свободное место.

## Кладёт предмет в рюкзак, не глядя на вес. Сначала докладывает в неполные стопки.
func dev_give(item: Item, amount: int) -> bool:
	if item == null or amount <= 0:
		return false
	if not _insert(item, amount):
		rejected.emit(item, "Нет места")
		return false
	item_added.emit(item, amount)
	changed.emit()
	return true


## Кладёт полную стопку предмета в конкретную клетку. Если там занято,
## предмет уходит в первое свободное место.
func dev_spawn_at(pos: Vector2i, item: Item) -> bool:
	if item == null:
		return false
	if fits(item, pos):
		_new_stack(item, item.max_stack, pos)
		item_added.emit(item, item.max_stack)
		changed.emit()
		return true
	return dev_give(item, item.max_stack)


## Ставит предмет прямо в слот снаряжения. Прежний предмет возвращается в рюкзак
## (если места нет, он просто исчезает: это отладочная функция).
func dev_equip(slot_name: StringName, item: Item) -> bool:
	if item == null or not slot_accepts(slot_name, item):
		return false
	var old := get_equipped(slot_name)
	equipment[slot_name] = item
	if old != null and old.id != item.id:
		dev_give(old, 1)
	equipment_changed.emit(slot_name)
	changed.emit()
	return true


## Использует одну штуку из ячейки на пользователе (сейчас: лечение).
func use_slot(index: int, user: Node) -> bool:
	if is_slot_empty(index):
		return false
	var item: Item = slots[index]["item"]
	if not item.is_usable():
		return false
	if item is Weapon or item is Armor or item is Artifact:
		# Оружие, броня и артефакты не расходуются: «использовать» = надеть в слот снаряжения
		return equip_from_backpack(index)
	if item.heal_amount > 0.0:
		var health: float = user.get("health")
		var max_health: float = user.get("max_health")
		if health >= max_health:
			rejected.emit(item, "Здоровье полное")
			return false
		user.call("heal", item.heal_amount)
	if item.radiation_reduce > 0.0:
		var radiation: float = user.get("radiation")
		if radiation <= 0.0 and item.heal_amount <= 0.0:
			rejected.emit(item, "Радиации нет")
			return false
		user.call("reduce_radiation", item.radiation_reduce)
	remove_from_slot(index, 1)
	return true
