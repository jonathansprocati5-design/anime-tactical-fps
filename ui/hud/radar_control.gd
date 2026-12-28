class_name RadarControl
extends Control
## Minimapa top-down rotacionado pelo yaw do jogador exibindo paredes e bots vivos.

var _player: PlayerController = null
var _blocks: Array[Rect2] = []
var _scale_px_per_meter: float = 3.2


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(156, 156)


func bind(player: PlayerController, blocks: Array[Rect2]) -> void:
	_player = player
	_blocks = blocks


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var radius := minf(size.x, size.y) * 0.48

	draw_circle(c, radius + 2.0, Color(0.14, 0.86, 1.0, 0.85))
	draw_circle(c, radius, Color(0.08, 0.10, 0.16, 0.86))

	if _player == null:
		return

	var p_pos := _player.global_position
	var yaw := _player.yaw_rad

	var clip_circle := PackedVector2Array()
	var segs := 24
	var clip_r := radius - 3.0
	for i in range(segs):
		var a := (TAU * float(i)) / float(segs)
		clip_circle.append(c + Vector2(cos(a), sin(a)) * clip_r)

	# Paredes principais rotacionadas pelo yaw do jogador e recortadas no círculo do radar
	for r in _blocks:
		var corners := [
			Vector2(r.position.x, r.position.y),
			Vector2(r.end.x, r.position.y),
			Vector2(r.end.x, r.end.y),
			Vector2(r.position.x, r.end.y),
		]
		var poly := PackedVector2Array()
		for corner in corners:
			poly.append(_world_to_radar(corner, p_pos, yaw, c))
		var clipped_polys := Geometry2D.intersect_polygons(poly, clip_circle)
		for cp in clipped_polys:
			if cp.size() >= 3 and not Geometry2D.is_polygon_clockwise(cp):
				draw_colored_polygon(cp, Color(0.32, 0.40, 0.56, 0.65))
			elif cp.size() >= 3:
				cp.reverse()
				draw_colored_polygon(cp, Color(0.32, 0.40, 0.56, 0.65))

	# Cone de visão
	var cone := PackedVector2Array([c, c + Vector2(-24, -44), c + Vector2(24, -44)])
	draw_colored_polygon(cone, Color(0.22, 0.90, 1.0, 0.14))

	# Bots vivos
	for node in get_tree().get_nodes_in_group("bots"):
		if node is TacticalBot:
			var bot := node as TacticalBot
			if not bot.is_alive():
				continue
			var bp := _world_to_radar(Vector2(bot.global_position.x, bot.global_position.z), p_pos, yaw, c)
			if bp.distance_to(c) > radius - 6.0:
				bp = c + (bp - c).normalized() * (radius - 6.0)
			var col := Color(1.0, 0.25, 0.35) if bot.behavior == TacticalBot.BotBehavior.TACTICAL_COMBAT else Color(1.0, 0.72, 0.24)
			draw_circle(bp, 4.0, Color(0.05, 0.05, 0.08))
			draw_circle(bp, 2.8, col)

	# Jogador no centro
	var tri := PackedVector2Array([c + Vector2(0, -6), c + Vector2(-4.5, 4.5), c + Vector2(4.5, 4.5)])
	draw_colored_polygon(tri, Color(0.24, 1.0, 0.76))


func _world_to_radar(world_xz: Vector2, p_pos: Vector3, yaw: float, center: Vector2) -> Vector2:
	var rel := Vector2(world_xz.x - p_pos.x, world_xz.y - p_pos.z)
	var rot := rel.rotated(yaw)
	return center + rot * _scale_px_per_meter
