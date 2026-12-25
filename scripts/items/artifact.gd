class_name Artifact
extends Item
## Артефакт. Надевается в один из трёх слотов и меняет характеристики, пока надет.

@export_group("Артефакт")
## Доля урона, которую гасит (складывается с бронёй)
@export_range(-0.9, 0.9, 0.01) var damage_reduction: float = 0.0
## Доля радиации, которую не пропускает (складывается с бронёй)
@export_range(-0.9, 0.9, 0.01) var radiation_protection: float = 0.0
## Восстановление здоровья, ед/с
@export var health_regen: float = 0.0
## Прибавка к восстановлению выносливости, ед/с
@export var stamina_regen: float = 0.0
## Вывод накопленной радиации, ед/с
@export var radiation_heal: float = 0.0


func is_usable() -> bool:
	return true   # «использовать» = положить в слот артефакта
