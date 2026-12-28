class_name HitboxZone
extends Area3D
## Area3D dedicada por região anatômica (sem custo de monitoring contínuo).

enum BodyPart { HEAD, CHEST, STOMACH, LIMB }

@export var body_part: BodyPart = BodyPart.CHEST
@export var damage_multiplier: float = 1.0

var owner_entity: Node = null


func _ready() -> void:
	monitoring = false
	monitorable = true
