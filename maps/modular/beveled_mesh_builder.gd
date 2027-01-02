class_name BeveledMeshBuilder
extends RefCounted
## Requisito 2 (Chanfro / Bevel): gera malhas ArrayMesh 3D chanfradas reais (26 faces:
## 6 faces principais, 12 tiras de chanfro a 45° e 8 cantos triangulares) com máscara de borda em COLOR.r.


static func create_beveled_box(size: Vector3, bevel: float = 0.08) -> ArrayMesh:
	var hx := maxf(size.x * 0.5, 0.05)
	var hy := maxf(size.y * 0.5, 0.05)
	var hz := maxf(size.z * 0.5, 0.05)
	var b := clampf(bevel, 0.005, minf(hx, minf(hy, hz)) * 0.42)

	var ix := hx - b
	var iy := hy - b
	var iz := hz - b

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 6 faces planas principais (bevel_mask = 0.0)
	_add_quad(st, Vector3(hx, -iy, -iz), Vector3(hx, iy, -iz), Vector3(hx, iy, iz), Vector3(hx, -iy, iz), Vector3.RIGHT, 0.0)
	_add_quad(st, Vector3(-hx, -iy, iz), Vector3(-hx, iy, iz), Vector3(-hx, iy, -iz), Vector3(-hx, -iy, -iz), Vector3.LEFT, 0.0)
	_add_quad(st, Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz), Vector3.UP, 0.0)
	_add_quad(st, Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz), Vector3.DOWN, 0.0)
	_add_quad(st, Vector3(-ix, -iy, hz), Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3(ix, -iy, hz), Vector3.BACK, 0.0)
	_add_quad(st, Vector3(ix, -iy, -hz), Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3(-ix, -iy, -hz), Vector3.FORWARD, 0.0)

	# 12 tiras de chanfro a 45° (bevel_mask = 1.0)
	# 4 arestas ao longo de Z (ligando ±X e ±Y)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var n := Vector3(sx, sy, 0.0).normalized()
			_add_quad(
				st,
				Vector3(sx * hx, sy * iy, -iz),
				Vector3(sx * hx, sy * iy, iz),
				Vector3(sx * ix, sy * hy, iz),
				Vector3(sx * ix, sy * hy, -iz),
				n,
				1.0
			)

	# 4 arestas ao longo de X (ligando ±Y e ±Z)
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := Vector3(0.0, sy, sz).normalized()
			_add_quad(
				st,
				Vector3(-ix, sy * hy, sz * iz),
				Vector3(ix, sy * hy, sz * iz),
				Vector3(ix, sy * iy, sz * hz),
				Vector3(-ix, sy * iy, sz * hz),
				n,
				1.0
			)

	# 4 arestas ao longo de Y (ligando ±X e ±Z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := Vector3(sx, 0.0, sz).normalized()
			_add_quad(
				st,
				Vector3(sx * hx, -iy, sz * iz),
				Vector3(sx * hx, iy, sz * iz),
				Vector3(sx * ix, iy, sz * hz),
				Vector3(sx * ix, -iy, sz * hz),
				n,
				1.0
			)

	# 8 cantos chanfrados triangulares (bevel_mask = 1.0)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var px := Vector3(sx * hx, sy * iy, sz * iz)
				var py := Vector3(sx * ix, sy * hy, sz * iz)
				var pz := Vector3(sx * ix, sy * iy, sz * hz)
				var n := Vector3(sx, sy, sz).normalized()
				_add_tri(st, px, py, pz, n, 1.0)

	st.generate_tangents()
	return st.commit()


static func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	outward_n: Vector3,
	bevel_mask: float
) -> void:
	_add_tri(st, p0, p1, p2, outward_n, bevel_mask)
	_add_tri(st, p0, p2, p3, outward_n, bevel_mask)


static func _add_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward_n: Vector3,
	bevel_mask: float
) -> void:
	var n := outward_n.normalized()
	# Godot 4 usa enrolamento CW (horário visto de fora): (c - a).cross(b - a) aponta para fora
	var tri_n := (c - a).cross(b - a)
	var v0 := a
	var v1 := b
	var v2 := c
	if tri_n.dot(n) < 0.0:
		v1 = c
		v2 = b

	var col := Color(bevel_mask, 0.0, 0.0, 1.0)
	for v in [v0, v1, v2]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(_project_uv(v, n))
		st.add_vertex(v)


static func _project_uv(pos: Vector3, n: Vector3) -> Vector2:
	var an := n.abs()
	if an.y >= an.x and an.y >= an.z:
		return Vector2(pos.x, pos.z) * 0.5
	if an.x >= an.z:
		return Vector2(pos.z, pos.y) * 0.5
	return Vector2(pos.x, pos.y) * 0.5
