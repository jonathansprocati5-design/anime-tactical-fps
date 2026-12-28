class_name WeaponData
extends Resource
## Definição modular de atributos de arma (fácil migração futura para .tres / C#).

@export var weapon_id: int = 0
@export var weapon_name: String = "AK-47"
@export var slot: int = 1
@export var is_melee: bool = false
@export var can_scope: bool = false
@export var scoped_fov: float = 22.0

@export var base_damage: float = 36.0
@export var alt_melee_damage: float = 90.0
@export var armor_penetration: float = 0.775
@export var wall_penetration_power: float = 1.5
@export var fire_rate_rpm: float = 600.0
@export var automatic: bool = true

@export var mag_size: int = 30
@export var reserve_ammo: int = 90
@export var reload_time: float = 2.2
@export var deploy_time: float = 0.55

@export var move_speed_mps: float = 5.46
@export var range_falloff_per_12m: float = 0.98
@export var headshot_multiplier: float = 4.0

@export var base_inaccuracy_deg: float = 0.22
@export var crouch_inaccuracy_deg: float = 0.14
@export var move_inaccuracy_deg: float = 4.2
@export var air_inaccuracy_deg: float = 7.5
@export var fire_inaccuracy_step: float = 0.35
@export var max_fire_inaccuracy_deg: float = 3.2
@export var recoil_recovery_rate: float = 6.5
@export var view_kick_ratio: float = 0.45

@export var spray_pattern: PackedVector2Array = PackedVector2Array()
@export var viewmodel_style: String = "ak47"
@export var primary_color: Color = Color(0.18, 0.20, 0.26)
@export var accent_color: Color = Color(0.86, 0.38, 0.22)
@export var sound_key: String = "ak47"
