class_name SurfaceMaterialData
extends Resource
## Propriedades balísticas de superfície para cálculo de wallbang.

@export var surface_name: String = "Concrete"
@export var penetration_cost_per_meter: float = 3.5
@export var damage_retention: float = 0.35
@export var impact_color: Color = Color(0.85, 0.86, 0.90)


static func create_wood() -> SurfaceMaterialData:
	var s := SurfaceMaterialData.new()
	s.surface_name = "Wood"
	s.penetration_cost_per_meter = 0.6
	s.damage_retention = 0.78
	s.impact_color = Color(0.76, 0.53, 0.28)
	return s


static func create_concrete() -> SurfaceMaterialData:
	var s := SurfaceMaterialData.new()
	s.surface_name = "Concrete"
	s.penetration_cost_per_meter = 3.5
	s.damage_retention = 0.35
	s.impact_color = Color(0.70, 0.74, 0.82)
	return s


static func create_metal() -> SurfaceMaterialData:
	var s := SurfaceMaterialData.new()
	s.surface_name = "Metal"
	s.penetration_cost_per_meter = 2.8
	s.damage_retention = 0.45
	s.impact_color = Color(0.95, 0.85, 0.48)
	return s
