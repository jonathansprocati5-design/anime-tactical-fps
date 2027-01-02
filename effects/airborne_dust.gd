class_name AirborneDust
extends Node3D
## Requisito 9 (Poeira em Suspensão / Airborne Dust): partículas 3D iluminadas pelo sol
## flutuando suavemente pelo volume da arena com textura radial gerada proceduralmente.

var particles: GPUParticles3D = null


func setup(volume_extents: Vector3 = Vector3(20.0, 3.8, 17.0)) -> void:
	name = "AirborneDust"
	particles = GPUParticles3D.new()
	particles.name = "DustParticles"
	particles.amount = 110 if OS.has_feature("mobile") else 260
	particles.lifetime = 8.0
	particles.preprocess = 4.0
	particles.visibility_aabb = AABB(-volume_extents, volume_extents * 2.0)

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = volume_extents
	proc.direction = Vector3(0.4, 0.25, -0.2)
	proc.spread = 180.0
	proc.gravity = Vector3(0.03, 0.02, -0.02)
	proc.initial_velocity_min = 0.08
	proc.initial_velocity_max = 0.28
	proc.scale_min = 0.035
	proc.scale_max = 0.095
	proc.color = Color(1.0, 0.96, 0.84, 0.48)

	var alpha_grad := Gradient.new()
	alpha_grad.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	alpha_grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.85, 0.0),
		Color(1.0, 0.96, 0.85, 0.52),
		Color(0.92, 0.96, 1.0, 0.45),
		Color(0.92, 0.96, 1.0, 0.0),
	])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = alpha_grad
	proc.color_ramp = grad_tex
	particles.process_material = proc

	var qm := QuadMesh.new()
	qm.size = Vector2(0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _make_soft_dot_texture()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.94, 0.78)
	mat.emission_energy_multiplier = 0.65
	qm.material = mat
	particles.draw_pass_1 = qm

	add_child(particles)


func _make_soft_dot_texture() -> ImageTexture:
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(float(sz) * 0.5, float(sz) * 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(c) / (float(sz) * 0.5)
			var a := clampf(1.0 - smoothstep(0.0, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	return ImageTexture.create_from_image(img)
