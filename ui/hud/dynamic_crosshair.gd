class_name DynamicCrosshair
extends Control
## Crosshair dinâmica desenhada via _draw() que reage à imprecisão de movimento/spray e hitmarker.

var current_spread_deg: float = 0.2
var is_accurate: bool = true
var is_scoped: bool = false

var _hitmarker_timer: float = 0.0
var _hitmarker_hs: bool = false
var _hitmarker_kill: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	EventBus.player_speed_updated.connect(_on_speed_updated)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.scope_changed.connect(_on_scope_changed)


func _process(delta: float) -> void:
	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	if is_scoped:
		_draw_scope_overlay(c)
		if _hitmarker_timer > 0.0:
			_draw_hitmarker(c)
		return

	var gap := clampf(4.0 + current_spread_deg * 4.5, 4.0, 42.0)
	var line_len := 8.0
	var thick := 2.0
	var col := Color(0.20, 1.0, 0.72, 0.96) if is_accurate else Color(1.0, 0.86, 0.28, 0.92)
	var outline := Color(0.05, 0.05, 0.08, 0.90)

	var dirs := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
	for d in dirs:
		var p1: Vector2 = c + d * gap
		var p2: Vector2 = c + d * (gap + line_len)
		draw_line(p1, p2, outline, thick + 2.0)
		draw_line(p1, p2, col, thick)

	# Ponto central sutil
	draw_circle(c, 2.2, outline)
	draw_circle(c, 1.2, col)

	if _hitmarker_timer > 0.0:
		_draw_hitmarker(c)


func _draw_hitmarker(c: Vector2) -> void:
	var alpha := clampf(_hitmarker_timer / 0.16, 0.0, 1.0)
	var col := Color(1.0, 0.84, 0.18, alpha) if _hitmarker_hs else (Color(1.0, 0.24, 0.34, alpha) if _hitmarker_kill else Color(1.0, 1.0, 1.0, alpha))
	var inner := 6.0
	var outer := 14.0 if _hitmarker_hs else 11.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var dir := Vector2(sx, sy).normalized()
			draw_line(c + dir * inner, c + dir * outer, Color(0.0, 0.0, 0.0, alpha * 0.75), 4.0)
			draw_line(c + dir * inner, c + dir * outer, col, 2.2)


func _draw_scope_overlay(c: Vector2) -> void:
	var r := minf(size.x, size.y) * 0.44
	# Máscara escura fora da lente (borda em 4 retângulos simples + anel)
	draw_rect(Rect2(0, 0, size.x, c.y - r), Color(0.02, 0.02, 0.04, 0.96))
	draw_rect(Rect2(0, c.y + r, size.x, size.y - (c.y + r)), Color(0.02, 0.02, 0.04, 0.96))
	draw_rect(Rect2(0, c.y - r, c.x - r, r * 2.0), Color(0.02, 0.02, 0.04, 0.96))
	draw_rect(Rect2(c.x + r, c.y - r, size.x - (c.x + r), r * 2.0), Color(0.02, 0.02, 0.04, 0.96))

	# Linhas da luneta
	draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), Color(0.05, 0.08, 0.12, 0.95), 2.0)
	draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), Color(0.05, 0.08, 0.12, 0.95), 2.0)
	draw_arc(c, r, 0.0, TAU, 72, Color(0.16, 0.88, 1.0, 0.85), 3.0)
	draw_circle(c, 2.5, Color(1.0, 0.25, 0.35, 0.95))


func _on_speed_updated(_h_spd: float, spread_deg: float, accurate: bool) -> void:
	current_spread_deg = spread_deg
	is_accurate = accurate


func _on_hit_confirmed(is_headshot: bool, is_kill: bool, _is_wallbang: bool, _damage: int) -> void:
	_hitmarker_hs = is_headshot
	_hitmarker_kill = is_kill
	_hitmarker_timer = 0.22 if is_kill else 0.15


func _on_scope_changed(scoped: bool) -> void:
	is_scoped = scoped
