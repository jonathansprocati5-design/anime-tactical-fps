class_name HealthComponent
extends Node
## Componente reutilizável de HP, Kevlar e Capacete com cálculo estilo Counter-Strike.

signal damaged(amount: int, hp_remaining: int, armor_remaining: int)
signal died()
signal reset_completed(hp: int, armor: int)

@export var max_hp: int = 100
@export var max_armor: int = 100
@export var has_helmet: bool = true

var hp: int = 100
var armor: int = 100
var is_dead: bool = false


func _ready() -> void:
	hp = max_hp
	armor = max_armor
	is_dead = false


func preview_damage(raw_damage: float, armor_penetration: float, is_headshot: bool) -> int:
	if raw_damage <= 0.0:
		return 0
	var protected := armor > 0 and (not is_headshot or has_helmet)
	var final_dmg := raw_damage * clampf(armor_penetration, 0.1, 1.0) if protected else raw_damage
	return maxi(1, int(round(final_dmg)))


func apply_damage(raw_damage: float, armor_penetration: float, is_headshot: bool) -> int:
	if is_dead:
		return 0
	var final_dmg := preview_damage(raw_damage, armor_penetration, is_headshot)
	var protected := armor > 0 and (not is_headshot or has_helmet)
	if protected:
		var absorbed := int(round((raw_damage - float(final_dmg)) * 0.5))
		armor = maxi(0, armor - maxi(1, absorbed))
	hp = maxi(0, hp - final_dmg)
	damaged.emit(final_dmg, hp, armor)
	if hp <= 0 and not is_dead:
		is_dead = true
		died.emit()
	return final_dmg


func reset_health() -> void:
	hp = max_hp
	armor = max_armor
	is_dead = false
	reset_completed.emit(hp, armor)
