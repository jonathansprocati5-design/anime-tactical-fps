class_name SurfaceMaterialData
extends Resource
## Propriedades balísticas de superfície para wallbang (penetração) e ricochete (Requisito 19).

@export var surface_name: String = "Concrete"
@export var penetration_cost_per_meter: float = 3.5
@export var damage_retention: float = 0.35
@export var impact_color: Color = Color(0.85, 0.86, 0.90)
@export var ricochet_max_angle_deg: float = 16.0
@export var ricochet_damage_retention: float = 0.62
@export var albedo_bounce_color: Color = Color(0.65, 0.70, 0.80)


static func create_wood() -> SurfaceMaterialData:
	var s := SurfaceMaterialData.new()
	s.surface_name = "Wood"
	s.penetration_cost_per_meter = 0.6
	s.damage_retention = 0.78
	s.impact_color = Color(0.76, 0.53, 0.28)
	s.ricochet_max_angle_deg = 0.0
	s.ricochet_damage_retention = 0.0
	s.albedo_bounce_color = Color(0.86, 0.62, 0.32)
	return s


static func create_concrete() -> SurfaceMaterialData:
	var s := SurfaceMaterialData.new()
	s.surface_name = "Concrete"
	s.penetration_cost_per_meter = 3.5
	s.damage_retention = 0.35
	s.impact_color = Color(0.70, 0.74, 0.82)
	s.ricochet_max_angle_deg = 16.0
	s.ricochet_damage_retention = 0.55
	s.albedo_bounce_color = Color(0.72, 0.76, 0.84)
	return s


static func create_metal() -> SurfaceMaterialData:
	var s := SurfaceMaterialData.new()
	s.surface_name = "Metal"
	s.penetration_cost_per_meter = 2.8
	s.damage_retention = 0.45
	s.impact_color = Color(0.98, 0.86, 0.42)
	s.ricochet_max_angle_deg = 42.0
	s.ricochet_damage_retention = 0.72
	s.albedo_bounce_color = Color(0.55, 0.64, 0.76)
	return s
