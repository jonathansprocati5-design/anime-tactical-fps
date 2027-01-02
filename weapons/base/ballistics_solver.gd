class_name BallisticsSolver
extends RefCounted
## Resolvedor hitscan com penetração de parede (wallbang), ricochete em ângulos rasantes (Req 19),
## impacto em RigidBody3D (Req 15), superfícies de fluido (Req 16), cobertura destrutível Voronoi (Reqs 20/21) e melee.

const MAX_WALL_PENETRATIONS := 4
const MAX_RICOCHETS := 2
const MAX_PROBE_DEPTH := 2.0
const MELEE_RANGE := 2.4


static func resolve_hitscan(
	space_state: PhysicsDirectSpaceState3D,
	origin: Vector3,
	direction: Vector3,
	weapon: WeaponData,
	exclude_rids: Array[RID],
	hitbox_mask: int,
	world_mask: int,
	max_range: float = 140.0,
	prop_mask: int = 0
) -> Dictionary:
	var dir := direction.normalized()
	var current_origin := origin
	var seg_start := origin
	var remaining_range := max_range
	var pen_power := weapon.wall_penetration_power
	var damage_scale := 1.0
	var wall_count := 0
	var ricochet_count := 0
	var end_point := origin + dir * max_range

	var excludes: Array[RID] = exclude_rids.duplicate()
	var bot_hits: Array = []
	var wall_impacts: Array = []
	var ricochets: Array = []
	var segments: Array = []
	var prop_hits: Array = []
	var destructible_hits: Array = []
	var fluid_hits: Array = []
	var hit_mask := hitbox_mask | world_mask | prop_mask

	for _step in range(MAX_WALL_PENETRATIONS + MAX_RICOCHETS + 10):
		if remaining_range <= 0.05 or damage_scale <= 0.12:
			break

		var ray_end := current_origin + dir * remaining_range
		var query := PhysicsRayQueryParameters3D.create(current_origin, ray_end, hit_mask, excludes)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.hit_from_inside = false

		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			end_point = ray_end
			segments.append({"from": seg_start, "to": ray_end, "is_ricochet": ricochet_count > 0})
			break

		var hit_pos: Vector3 = hit.position
		var hit_normal: Vector3 = hit.normal
		var collider: Object = hit.collider
		var dist_step := current_origin.distance_to(hit_pos)
		remaining_range -= dist_step
		end_point = hit_pos

		# Superfície interativa de fluido (Req 16): gera onda e deixa o projétil atravessar a água
		if collider != null and collider.has_meta("fluid_surface"):
			var fluid_node: Object = collider.get_meta("fluid_surface")
			fluid_hits.append({"fluid": fluid_node, "position": hit_pos, "normal": hit_normal})
			if collider is CollisionObject3D:
				excludes.append((collider as CollisionObject3D).get_rid())
			current_origin = hit_pos + dir * 0.03
			continue

		if collider is HitboxZone:
			var hb := collider as HitboxZone
			var target: Node = hb.owner_entity
			var total_dist := origin.distance_to(hit_pos)
			var falloff := pow(weapon.range_falloff_per_12m, total_dist / 12.7)
			var is_hs := hb.body_part == HitboxZone.BodyPart.HEAD
			var raw_dmg := weapon.base_damage * hb.damage_multiplier * falloff * damage_scale
			var final_dmg := _compute_armored_damage(target, raw_dmg, weapon.armor_penetration, is_hs)

			bot_hits.append({
				"hitbox": hb,
				"target": target,
				"damage": final_dmg,
				"raw_damage": raw_dmg,
				"is_headshot": is_hs,
				"is_wallbang": wall_count > 0,
				"is_ricochet": ricochet_count > 0,
				"position": hit_pos,
				"normal": hit_normal,
			})

			if target != null and target.has_method("get_hitbox_rids"):
				var target_rids: Array = target.get_hitbox_rids()
				for r in target_rids:
					if r is RID and not excludes.has(r):
						excludes.append(r)
			else:
				excludes.append(hb.get_rid())

			if pen_power >= 1.0:
				pen_power -= 0.75
				damage_scale *= 0.85
				current_origin = hit_pos + dir * 0.04
				continue
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			break

		# Corpo rígido dinâmico (Req 15): aplica impulso físico e registra impacto
		if collider is RigidBody3D:
			var impulse_strength := weapon.base_damage * 0.42 * damage_scale
			prop_hits.append({
				"body": collider,
				"position": hit_pos,
				"normal": hit_normal,
				"direction": dir,
				"impulse": impulse_strength,
			})
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			break

		# Cobertura destrutível procedural Voronoi (Reqs 20/21)
		if collider != null and collider.has_method("apply_bullet_damage"):
			destructible_hits.append({
				"target": collider,
				"position": hit_pos,
				"normal": hit_normal,
				"direction": dir,
				"damage": weapon.base_damage * damage_scale,
			})

		# Colisão com geometria do mundo (StaticBody3D / CSG)
		var surface := _get_surface_data(collider)
		wall_impacts.append({
			"entry": hit_pos,
			"exit": hit_pos,
			"is_exit": false,
			"normal": hit_normal,
			"surface_color": surface.impact_color,
			"is_ricochet": false,
		})

		# Requisito 19 (Ricochete em ângulos rasantes em metal/concreto)
		var n_norm := hit_normal.normalized()
		var incidence_sin := clampf(absf(dir.dot(n_norm)), 0.0, 1.0)
		var grazing_angle_deg := rad_to_deg(asin(incidence_sin))
		if (
			surface.ricochet_max_angle_deg > 0.0
			and grazing_angle_deg <= surface.ricochet_max_angle_deg
			and ricochet_count < MAX_RICOCHETS
			and not (collider != null and collider.has_method("apply_bullet_damage"))
		):
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			var bounced_dir := dir.bounce(n_norm).normalized()
			wall_impacts[wall_impacts.size() - 1]["is_ricochet"] = true
			ricochets.append({
				"position": hit_pos,
				"normal": n_norm,
				"in_dir": dir,
				"out_dir": bounced_dir,
				"grazing_deg": grazing_angle_deg,
				"surface_name": surface.surface_name,
			})
			ricochet_count += 1
			dir = bounced_dir
			damage_scale *= surface.ricochet_damage_retention
			current_origin = hit_pos + n_norm * 0.03
			seg_start = current_origin
			continue

		if wall_count >= MAX_WALL_PENETRATIONS or pen_power <= 0.0:
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			break

		# Raio reverso para medir espessura exata do bloco (Wallbang)
		var probe_start := hit_pos + dir * MAX_PROBE_DEPTH
		var rev_query := PhysicsRayQueryParameters3D.create(probe_start, hit_pos, world_mask, exclude_rids)
		rev_query.collide_with_bodies = true
		rev_query.collide_with_areas = false
		rev_query.hit_from_inside = true
		var rev_hit := space_state.intersect_ray(rev_query)

		if rev_hit.is_empty():
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			break

		var exit_pos: Vector3 = rev_hit.position
		if exit_pos.distance_to(probe_start) < 0.01:
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			break

		if rev_hit.collider != collider:
			var first_dist := hit_pos.distance_to(exit_pos)
			if first_dist > 1.2:
				segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
				break

		var thickness := maxf(hit_pos.distance_to(exit_pos), 0.08)
		var cost := surface.penetration_cost_per_meter * thickness
		pen_power -= cost
		damage_scale *= surface.damage_retention

		if pen_power <= 0.0 or damage_scale <= 0.15:
			segments.append({"from": seg_start, "to": hit_pos, "is_ricochet": ricochet_count > 0})
			break

		wall_count += 1
		wall_impacts.append({
			"entry": hit_pos,
			"exit": exit_pos,
			"is_exit": true,
			"normal": rev_hit.normal,
			"surface_color": surface.impact_color,
			"is_ricochet": false,
		})
		remaining_range -= thickness
		current_origin = exit_pos + dir * 0.02

	if segments.is_empty():
		segments.append({"from": origin, "to": end_point, "is_ricochet": false})

	return {
		"end_point": end_point,
		"segments": segments,
		"bot_hits": bot_hits,
		"wall_impacts": wall_impacts,
		"ricochets": ricochets,
		"prop_hits": prop_hits,
		"destructible_hits": destructible_hits,
		"fluid_hits": fluid_hits,
	}


static func resolve_melee(
	space_state: PhysicsDirectSpaceState3D,
	origin: Vector3,
	direction: Vector3,
	is_heavy: bool,
	weapon: WeaponData,
	exclude_rids: Array[RID],
	hitbox_mask: int,
	world_mask: int,
	prop_mask: int = 0
) -> Dictionary:
	var dir := direction.normalized()
	var end_point := origin + dir * MELEE_RANGE
	var query := PhysicsRayQueryParameters3D.create(origin, end_point, hitbox_mask | world_mask | prop_mask, exclude_rids)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hit := space_state.intersect_ray(query)

	var bot_hits: Array = []
	var wall_impacts: Array = []
	var prop_hits: Array = []
	var destructible_hits: Array = []
	if not hit.is_empty():
		end_point = hit.position
		var collider: Object = hit.collider
		if collider is HitboxZone:
			var hb := collider as HitboxZone
			var target: Node = hb.owner_entity
			var dmg := weapon.alt_melee_damage if is_heavy else weapon.base_damage
			if target is Node3D:
				var target_fwd := -(target as Node3D).global_transform.basis.z.normalized()
				if target_fwd.dot(dir) > 0.45:
					dmg *= 2.0
			var final_dmg := _compute_armored_damage(target, dmg, weapon.armor_penetration, false)
			bot_hits.append({
				"hitbox": hb,
				"target": target,
				"damage": final_dmg,
				"raw_damage": dmg,
				"is_headshot": false,
				"is_wallbang": false,
				"is_ricochet": false,
				"position": hit.position,
				"normal": hit.normal,
			})
		elif collider is RigidBody3D:
			prop_hits.append({
				"body": collider,
				"position": hit.position,
				"normal": hit.normal,
				"direction": dir,
				"impulse": 9.0 if is_heavy else 4.5,
			})
		else:
			if collider != null and collider.has_method("apply_bullet_damage"):
				destructible_hits.append({
					"target": collider,
					"position": hit.position,
					"normal": hit.normal,
					"direction": dir,
					"damage": weapon.alt_melee_damage if is_heavy else weapon.base_damage,
				})
			var surface := _get_surface_data(collider)
			wall_impacts.append({
				"entry": hit.position,
				"exit": hit.position,
				"is_exit": false,
				"normal": hit.normal,
				"surface_color": surface.impact_color,
				"is_ricochet": false,
			})

	return {
		"end_point": end_point,
		"segments": [{"from": origin, "to": end_point, "is_ricochet": false}],
		"bot_hits": bot_hits,
		"wall_impacts": wall_impacts,
		"ricochets": [],
		"prop_hits": prop_hits,
		"destructible_hits": destructible_hits,
		"fluid_hits": [],
	}


static func _compute_armored_damage(target: Node, raw_damage: float, armor_pen: float, is_headshot: bool) -> int:
	if target != null:
		var hc := target.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			return hc.preview_damage(raw_damage, armor_pen, is_headshot)
	return maxi(1, int(round(raw_damage)))


static func _get_surface_data(collider: Object) -> SurfaceMaterialData:
	if collider != null and collider.has_meta("surface_data"):
		var meta = collider.get_meta("surface_data")
		if meta is SurfaceMaterialData:
			return meta as SurfaceMaterialData
	return SurfaceMaterialData.create_concrete()
