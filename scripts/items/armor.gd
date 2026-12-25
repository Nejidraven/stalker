class_name Armor
extends Item
## Броня (костюм). Надевается в слот «Броня»: меняет внешний вид игрока, режет входящий урон
## и часть радиации. Тело и руки берутся из glb с тем же ригом, что у игрока.

@export_group("Броня")
## Доля урона, которую костюм гасит (0.25 = на четверть меньше)
@export_range(0.0, 0.9, 0.01) var damage_reduction: float = 0.2
## Доля радиации, которую костюм не пропускает
@export_range(0.0, 0.9, 0.01) var radiation_protection: float = 0.1
## glb с телом костюма (меш на скелете игрока)
@export_file("*.glb") var suit_model: String = ""
## glb с руками костюма для вида от первого лица
@export_file("*.glb") var arms_model: String = ""


func is_usable() -> bool:
	return true   # «использовать» = надеть
