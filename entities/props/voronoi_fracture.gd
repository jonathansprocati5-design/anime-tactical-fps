class_name VoronoiFracture
extends RefCounted
## Requisito 20 (Fratura de Voronoi 3D real por recorte de semi-espaços convexos).
## Particiona uma caixa 3D em N células de Voronoi convexas estanques (ArrayMesh + ConvexPolygonShape3D),
## concentrando sementes perto do ponto de impacto para destruição procedural realista.

const CLIP_EPS := 0.0005


static func fracture_box(
	size: Vector3,
	impact_local_pos: Vector3,
	cell_count: int = 9,
	seed_val: int = 1337
) -> Array[Dictionary]:
	var hx := maxf(size.x * 0.5, 0.05)
	var hy := maxf(size.y * 0.5, 0.05)
	var hz := maxf(size.z * 0.5, 0.05)
	var clamped_impact := Vector3(
		clampf(impact_local_pos.x, -hx * 0.85, hx * 0.85),
		clampf(impact_local_pos.y, -hy * 0.85, hy * 0.85),
		clampf(impact_local_pos.z, -hz * 0.85, hz * 0.85)
	)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var sites: Array[Vector3] = []
	var count := clampi(cell_count, 4, 16)
	var near_count := maxi(3, int(count * 0.45))
	for i in range(count):
		var p: Vector3
		if i < near_count:
			# Sementes concentradas ao redor do ponto exato do impacto do projétil
			p = clamped_impact + Vector3(
				rng.randf_range(-hx * 0.42, hx * 0.42),
				rng.randf_range(-hy * 0.42, hy * 0.42),
				rng.randf_range(-hz * 0.65, hz * 0.65)
			)
		else:
			# Sementes distribuídas pelo restante do volume
			p = Vector3(
				rng.randf_range(-hx * 0.90, hx * 0.90),
				rng.randf_range(-hy * 0.90, hy * 0.90),
				rng.randf_range(-hz * 0.80, hz * 0.80)
			)
		p.x = clampf(p.x, -hx * 0.92, hx * 0.92)
		p.y = clampf(p.y, -hy * 0.92, hy * 0.92)
		p.z = clampf(p.z, -hz * 0.85, hz * 0.85)
		sites.append(p)

	var shards: Array[Dictionary] = []
	for i in range(sites.size()):
		var faces := _make_initial_box_faces(hx, hy, hz)
		var site_a := sites[i]
		for j in range(sites.size()):
			if i == j:
				continue
			var site_b := sites[j]
			var diff := site_b - site_a
			if diff.length_squared() < 0.00001:
				continue
			var plane_n := diff.normalized()
			var plane_pt := (site_a + site_b) * 0.5
			faces = _clip_polyhedron_by_plane(faces, plane_pt, plane_n)
			if faces.size() < 4:
				break

		if faces.size() < 4:
			continue
		var shard := _build_shard_from_faces(faces)
		if not shard.is_empty():
			shards.append(shard)

	return shards


static func _make_initial_box_faces(hx: float, hy: float, hz: float) -> Array[Dictionary]:
	return [
		{"normal": Vector3.RIGHT, "is_cut": false, "verts": [Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz)]},
		{"normal": Vector3.LEFT, "is_cut": false, "verts": [Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz)]},
		{"normal": Vector3.UP, "is_cut": false, "verts": [Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)]},
		{"normal": Vector3.DOWN, "is_cut": false, "verts": [Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz)]},
		{"normal": Vector3.BACK, "is_cut": false, "verts": [Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz)]},
		{"normal": Vector3.FORWARD, "is_cut": false, "verts": [Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz)]},
	]


static func _clip_polyhedron_by_plane(
	faces: Array[Dictionary],
	plane_pt: Vector3,
	plane_n: Vector3
) -> Array[Dictionary]:
	var out_faces: Array[Dictionary] = []
	var cap_points: Array[Vector3] = []

	for f in faces:
		var verts: Array = f["verts"]
		var clipped := _clip_polygon(verts, plane_pt, plane_n, cap_points)
		if clipped.size() >= 3:
			out_faces.append({
				"normal": f["normal"],
				"is_cut": f["is_cut"],
				"verts": clipped,
			})

	var unique_cap := _dedupe_points(cap_points, 0.002)
	if unique_cap.size() >= 3:
		var ordered_cap := _sort_coplanar_polygon(unique_cap, plane_n)
		out_faces.append({
			"normal": plane_n,
			"is_cut": true,
			"verts": ordered_cap,
		})

	return out_faces


static func _clip_polygon(
	verts: Array,
	plane_pt: Vector3,
	plane_n: Vector3,
	cap_points: Array[Vector3]
) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var count := verts.size()
	if count < 3:
		return result

	for i in range(count):
		var curr: Vector3 = verts[i]
		var prev: Vector3 = verts[(i - 1 + count) % count]
		var d_curr := (curr - plane_pt).dot(plane_n)
		var d_prev := (prev - plane_pt).dot(plane_n)
		var curr_in := d_curr <= CLIP_EPS
		var prev_in := d_prev <= CLIP_EPS

		if curr_in and prev_in:
			result.append(curr)
			if absf(d_curr) <= CLIP_EPS * 2.0:
				cap_points.append(curr)
		elif prev_in and not curr_in:
			var t := clampf(d_prev / (d_prev - d_curr), 0.0, 1.0)
			var inter := prev.lerp(curr, t)
			result.append(inter)
			cap_points.append(inter)
		elif not prev_in and curr_in:
			var t := clampf(d_prev / (d_prev - d_curr), 0.0, 1.0)
			var inter := prev.lerp(curr, t)
			result.append(inter)
			cap_points.append(inter)
			result.append(curr)
			if absf(d_curr) <= CLIP_EPS * 2.0:
				cap_points.append(curr)

	return _dedupe_consecutive(result, 0.001)


static func _sort_coplanar_polygon(points: Array[Vector3], normal: Vector3) -> Array[Vector3]:
	var center := Vector3.ZERO
	for p in points:
		center += p
	center /= float(points.size())

	var ref := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	var u := ref.cross(normal).normalized()
	var v := normal.cross(u).normalized()

	var keyed: Array[Dictionary] = []
	for p in points:
		var rel := p - center
		var ang := atan2(rel.dot(v), rel.dot(u))
		keyed.append({"p": p, "a": ang})
	keyed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["a"]) < float(b["a"]))

	var ordered: Array[Vector3] = []
	for k in keyed:
		ordered.append(k["p"] as Vector3)
	return ordered


static func _build_shard_from_faces(faces: Array[Dictionary]) -> Dictionary:
	var all_pts: Array[Vector3] = []
	for f in faces:
		for p in f["verts"]:
			all_pts.append(p as Vector3)
	var unique_pts := _dedupe_points(all_pts, 0.003)
	if unique_pts.size() < 4:
		return {}

	var center := Vector3.ZERO
	for p in unique_pts:
		center += p
	center /= float(unique_pts.size())

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri_count := 0

	for f in faces:
		var verts: Array = f["verts"]
		if verts.size() < 3:
			continue
		var n: Vector3 = (f["normal"] as Vector3).normalized()
		var cut_mask := 1.0 if bool(f["is_cut"]) else 0.0
		var col := Color(cut_mask, 0.0, 0.0, 1.0)
		var v0: Vector3 = (verts[0] as Vector3) - center
		for k in range(1, verts.size() - 1):
			var v1: Vector3 = (verts[k] as Vector3) - center
			var v2: Vector3 = (verts[k + 1] as Vector3) - center
			if (v1 - v0).cross(v2 - v0).length_squared() < 0.0000001:
				continue
			var a := v0
			var b := v1
			var c := v2
			# Garante enrolamento CW (front-face na Godot 4)
			if (c - a).cross(b - a).dot(n) < 0.0:
				b = v2
				c = v1
			for vert in [a, b, c]:
				st.set_normal(n)
				st.set_color(col)
				st.set_uv(_project_uv(vert, n))
				st.add_vertex(vert)
			tri_count += 1

	if tri_count < 4:
		return {}

	st.generate_tangents()
	var mesh := st.commit()

	var hull_pts := PackedVector3Array()
	for p in unique_pts:
		hull_pts.append(p - center)
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull_pts

	return {
		"mesh": mesh,
		"shape": shape,
		"center": center,
		"vertex_count": unique_pts.size(),
		"face_count": faces.size(),
	}


static func _dedupe_points(pts: Array[Vector3], tol: float) -> Array[Vector3]:
	var tol_sq := tol * tol
	var out: Array[Vector3] = []
	for p in pts:
		var exists := false
		for q in out:
			if p.distance_squared_to(q) <= tol_sq:
				exists = true
				break
		if not exists:
			out.append(p)
	return out


static func _dedupe_consecutive(pts: Array[Vector3], tol: float) -> Array[Vector3]:
	var tol_sq := tol * tol
	var out: Array[Vector3] = []
	for p in pts:
		if out.is_empty() or p.distance_squared_to(out[out.size() - 1]) > tol_sq:
			out.append(p)
	if out.size() >= 2 and out[0].distance_squared_to(out[out.size() - 1]) <= tol_sq:
		out.pop_back()
	return out


static func _project_uv(pos: Vector3, n: Vector3) -> Vector2:
	var an := n.abs()
	if an.y >= an.x and an.y >= an.z:
		return Vector2(pos.x, pos.z) * 0.6
	if an.x >= an.z:
		return Vector2(pos.z, pos.y) * 0.6
	return Vector2(pos.x, pos.y) * 0.6
