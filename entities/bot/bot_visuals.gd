class_name BotVisuals
extends Node3D
## Constrói o visual anime (Cel-Shading + Inverted Hull) e hitboxes anatômicas (Layer 5 = 16).

const CEL_SHADER: Shader = preload("res://shaders/cel_character.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/outline_inverted_hull.gdshader")
const BOT_HITBOX_LAYER := 16

var hitboxes: Array[HitboxZone] = []
var head_hitbox: HitboxZone = null
var _cel_materials: Array[ShaderMaterial] = []
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _body_pivot: Node3D
var _walk_phase: float = 0.0
var _hit_flash: float = 0.0


func build(owner_bot: Node, primary_color: Color, accent_color: Color, visor_color: Color) -> void:
	for c in get_children():
		c.queue_free()
	hitboxes.clear()
	_cel_materials.clear()

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	var body_mat := _make_cel_mat(primary_color, accent_color.lightened(0.35), 0.25)
	var vest_mat := _make_cel_mat(Color(0.14, 0.16, 0.22), accent_color, 0.35)
	var skin_mat := _make_cel_mat(Color(0.96, 0.85, 0.78), Color(1.0, 0.9, 0.85), 0.10)
	var hair_mat := _make_cel_mat(accent_color, Color(1.0, 1.0, 1.0), 0.45)
	var visor_mat := _make_cel_mat(visor_color, Color(1.0, 1.0, 1.0), 0.9, 2.2)
	var gun_mat := _make_cel_mat(Color(0.18, 0.20, 0.26), Color(0.85, 0.92, 1.0), 0.6)

	# Pernas articuladas
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.14, 0.68, 0.0)
	_body_pivot.add_child(_leg_l)
	_add_box(_leg_l, Vector3(0.20, 0.68, 0.22), Vector3(0.0, -0.34, 0.0), Vector3.ZERO, vest_mat)

	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.14, 0.68, 0.0)
	_body_pivot.add_child(_leg_r)
	_add_box(_leg_r, Vector3(0.20, 0.68, 0.22), Vector3(0.0, -0.34, 0.0), Vector3.ZERO, vest_mat)

	# Tronco + colete tático
	_add_box(_body_pivot, Vector3(0.50, 0.66, 0.30), Vector3(0.0, 1.02, 0.0), Vector3.ZERO, body_mat)
	_add_box(_body_pivot, Vector3(0.54, 0.42, 0.34), Vector3(0.0, 1.10, 0.0), Vector3.ZERO, vest_mat)
	# Faixa de ombro anime
	_add_box(_body_pivot, Vector3(0.60, 0.10, 0.32), Vector3(0.0, 1.32, 0.0), Vector3.ZERO, hair_mat)

	# Cabeça + cabelo estilizado + visor neon (voltado para -Z)
	_add_box(_body_pivot, Vector3(0.32, 0.32, 0.32), Vector3(0.0, 1.56, 0.0), Vector3.ZERO, skin_mat)
	_add_box(_body_pivot, Vector3(0.36, 0.14, 0.36), Vector3(0.0, 1.70, 0.01), Vector3.ZERO, hair_mat)
	_add_box(_body_pivot, Vector3(0.26, 0.08, 0.05), Vector3(0.0, 1.57, -0.16), Vector3.ZERO, visor_mat)

	# Braços + arma 3ª pessoa
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.34, 1.28, 0.0)
	_body_pivot.add_child(_arm_l)
	_add_box(_arm_l, Vector3(0.16, 0.50, 0.16), Vector3(0.0, -0.22, -0.06), Vector3(0.45, 0.0, 0.0), body_mat)

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.34, 1.28, 0.0)
	_body_pivot.add_child(_arm_r)
	_add_box(_arm_r, Vector3(0.16, 0.50, 0.16), Vector3(0.0, -0.20, -0.14), Vector3(1.1, 0.0, 0.0), body_mat)
	_add_box(_arm_r, Vector3(0.08, 0.10, 0.72), Vector3(-0.10, -0.18, -0.45), Vector3.ZERO, gun_mat)

	# Hitboxes anatômicas (Layer 5 = 16, sem monitoring contínuo)
	head_hitbox = _create_hitbox(
		owner_bot,
		"HeadHitbox",
		HitboxZone.BodyPart.HEAD,
		4.0,
		_make_sphere(0.20),
		Vector3(0.0, 1.56, 0.0)
	)
	_create_hitbox(
		owner_bot,
		"ChestHitbox",
		HitboxZone.BodyPart.CHEST,
		1.0,
		_make_box(Vector3(0.56, 0.42, 0.38)),
		Vector3(0.0, 1.15, 0.0)
	)
	_create_hitbox(
		owner_bot,
		"StomachHitbox",
		HitboxZone.BodyPart.STOMACH,
		1.25,
		_make_box(Vector3(0.50, 0.30, 0.34)),
		Vector3(0.0, 0.80, 0.0)
	)
	_create_hitbox(
		owner_bot,
		"LegsHitbox",
		HitboxZone.BodyPart.LIMB,
		0.75,
		_make_box(Vector3(0.50, 0.68, 0.30)),
		Vector3(0.0, 0.34, 0.0)
	)


func set_hitboxes_enabled(enabled: bool) -> void:
	for hb in hitboxes:
		hb.collision_layer = BOT_HITBOX_LAYER if enabled else 0
		hb.monitorable = enabled
		for c in hb.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = not enabled


func trigger_hit_flash() -> void:
	_hit_flash = 1.0


func update_animation(horizontal_speed: float, delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 6.5)
		for mat in _cel_materials:
			mat.set_shader_parameter("hit_flash", _hit_flash)

	if _leg_l == null or _leg_r == null:
		return

	if horizontal_speed > 0.4:
		_walk_phase += delta * clampf(horizontal_speed * 2.5, 4.0, 11.0)
		var swing := sin(_walk_phase) * 0.55
		_leg_l.rotation.x = swing
		_leg_r.rotation.x = -swing
	else:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, minf(delta * 10.0, 1.0))
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, minf(delta * 10.0, 1.0))


func _create_hitbox(
	owner_bot: Node,
	node_name: String,
	part: HitboxZone.BodyPart,
	mult: float,
	shape: Shape3D,
	local_pos: Vector3
) -> HitboxZone:
	var hb := HitboxZone.new()
	hb.name = node_name
	hb.body_part = part
	hb.damage_multiplier = mult
	hb.owner_entity = owner_bot
	hb.collision_layer = BOT_HITBOX_LAYER
	hb.collision_mask = 0
	hb.monitoring = false
	hb.monitorable = true
	hb.position = local_pos

	var cs := CollisionShape3D.new()
	cs.shape = shape
	hb.add_child(cs)
	add_child(hb)
	hitboxes.append(hb)
	return hb


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.layers = 1
	parent.add_child(mi)
	return mi


func _make_box(size: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = size
	return b


func _make_sphere(radius: float) -> SphereShape3D:
	var s := SphereShape3D.new()
	s.radius = radius
	return s


func _make_cel_mat(
	albedo: Color,
	rim: Color,
	spec: float,
	emission_strength: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_SHADER
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("spec_strength", spec)
	mat.set_shader_parameter("emission_color", albedo)
	mat.set_shader_parameter("emission_strength", emission_strength)
	mat.set_shader_parameter("hit_flash", 0.0)

	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_width_px", 1.9)
	outline.set_shader_parameter("use_vertex_color_normals", false)
	mat.next_pass = outline

	_cel_materials.append(mat)
	return mat
