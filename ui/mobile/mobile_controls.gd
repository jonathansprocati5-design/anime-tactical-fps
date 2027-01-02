class_name MobileControls
extends CanvasLayer
## Controles multitouch para Android/Mobile (camada 12, acima do HUD e SubViewport).
## Rastreia cada dedo por touch_index para permitir andar + mirar + atirar (com arraste) + pular simultâneos.

const JOY_MAX_RADIUS := 72.0
const JOY_DEADZONE := 0.10

var _player: PlayerController = null
var _joy_touch_id: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_current: Vector2 = Vector2.ZERO
var _look_touch_id: int = -1
var _fire_touch_id: int = -1
var _button_touches: Dictionary = {}
var _active_slot: int = 1

@onready var root_control: Control = $Root
@onready var joy_visual: Control = $Root/JoystickVisual
@onready var fire_btn: Button = $Root/FireBtn
@onready var alt_btn: Button = $Root/AltBtn
@onready var jump_btn: Button = $Root/JumpBtn
@onready var crouch_btn: Button = $Root/CrouchBtn
@onready var reload_btn: Button = $Root/ReloadBtn
@onready var slot1_btn: Button = $Root/WeaponStrip/Slot1Btn
@onready var slot2_btn: Button = $Root/WeaponStrip/Slot2Btn
@onready var slot3_btn: Button = $Root/WeaponStrip/Slot3Btn
@onready var slot4_btn: Button = $Root/WeaponStrip/Slot4Btn
@onready var bots_btn: Button = $Root/TopUtils/BotsBtn
@onready var reset_btn: Button = $Root/TopUtils/ResetBtn


func _ready() -> void:
	layer = 12
	EventBus.mobile_controls_toggled.connect(_on_mobile_mode_toggled)
	EventBus.weapon_switched.connect(_on_weapon_switched)
	EventBus.bot_combat_toggled.connect(_on_bot_combat_toggled)
	EventBus.scope_changed.connect(_on_scope_changed)

	if joy_visual != null:
		joy_visual.draw.connect(_draw_joystick)

	_refresh_bots_button(EventBus.bots_combat_enabled)
	_refresh_slot_styles()
	visible = false


func bind_player(p: PlayerController) -> void:
	_player = p
	if _player != null:
		_on_mobile_mode_toggled(_player.is_mobile_mode)


func _on_mobile_mode_toggled(enabled: bool) -> void:
	visible = enabled
	if not enabled:
		_reset_all_touches()
	elif joy_visual != null:
		joy_visual.queue_redraw()


func _reset_all_touches() -> void:
	_joy_touch_id = -1
	_look_touch_id = -1
	_fire_touch_id = -1
	_button_touches.clear()
	if _player != null:
		_player.mobile_move_vec = Vector2.ZERO
		_player.mobile_fire_held = false
	if joy_visual != null:
		joy_visual.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or _player == null:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_touch_down(st.index, st.position)
		else:
			_handle_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_handle_touch_drag(sd.index, sd.position, sd.relative)


func _handle_touch_down(idx: int, pos: Vector2) -> void:
	var action_name := _hit_test_button(pos)
	if action_name != "":
		_button_touches[idx] = action_name
		_trigger_button(action_name)
		return

	if fire_btn != null and fire_btn.get_global_rect().has_point(pos) and _fire_touch_id == -1:
		_fire_touch_id = idx
		_player.mobile_fire_held = true
		_player.queue_fire()
		return

	var view_size := root_control.size
	if pos.x < view_size.x * 0.45 and pos.y > view_size.y * 0.25:
		if _joy_touch_id == -1:
			_joy_touch_id = idx
			_joy_origin = pos
			_joy_current = pos
			_update_joystick()
		return

	if _look_touch_id == -1:
		_look_touch_id = idx


func _handle_touch_up(idx: int) -> void:
	if idx == _joy_touch_id:
		_joy_touch_id = -1
		if _player != null:
			_player.mobile_move_vec = Vector2.ZERO
		if joy_visual != null:
			joy_visual.queue_redraw()
		return

	if idx == _fire_touch_id:
		_fire_touch_id = -1
		if _player != null:
			_player.mobile_fire_held = false
		return

	if idx == _look_touch_id:
		_look_touch_id = -1
		return

	if _button_touches.has(idx):
		_button_touches.erase(idx)


func _handle_touch_drag(idx: int, pos: Vector2, relative: Vector2) -> void:
	if idx == _joy_touch_id:
		_joy_current = pos
		_update_joystick()
		return

	if idx == _look_touch_id or idx == _fire_touch_id:
		_player.add_look_delta(relative)


func _update_joystick() -> void:
	var delta := _joy_current - _joy_origin
	var dist := delta.length()
	var clamped_dist := minf(dist, JOY_MAX_RADIUS)
	var dir := delta.normalized() if dist > 0.001 else Vector2.ZERO
	_joy_current = _joy_origin + dir * clamped_dist

	var norm_mag := clamped_dist / JOY_MAX_RADIUS
	if norm_mag < JOY_DEADZONE:
		_player.mobile_move_vec = Vector2.ZERO
	else:
		_player.mobile_move_vec = dir * norm_mag

	if joy_visual != null:
		joy_visual.queue_redraw()


func _hit_test_button(pos: Vector2) -> String:
	var map: Array[Array] = [
		[alt_btn, "alt"],
		[jump_btn, "jump"],
		[crouch_btn, "crouch"],
		[reload_btn, "reload"],
		[slot1_btn, "slot_1"],
		[slot2_btn, "slot_2"],
		[slot3_btn, "slot_3"],
		[slot4_btn, "slot_4"],
		[bots_btn, "bots"],
		[reset_btn, "reset"],
	]
	for entry in map:
		var btn: Button = entry[0] as Button
		var key: String = str(entry[1])
		if btn != null and btn.is_visible_in_tree() and btn.get_global_rect().has_point(pos):
			return key
	return ""


func _trigger_button(action_name: String) -> void:
	if _player == null:
		return
	match action_name:
		"alt":
			_player.queue_alt_fire()
		"jump":
			_player.queue_jump()
		"crouch":
			_player.toggle_mobile_crouch()
			_refresh_crouch_style()
		"reload":
			_player.weapon_manager.start_reload()
		"slot_1":
			_player.weapon_manager.equip_slot(1)
		"slot_2":
			_player.weapon_manager.equip_slot(2)
		"slot_3":
			_player.weapon_manager.equip_slot(3)
		"slot_4":
			_player.weapon_manager.equip_slot(4)
		"bots":
			EventBus.toggle_bots_combat()
		"reset":
			EventBus.reset_bots_requested.emit()


func _draw_joystick() -> void:
	if joy_visual == null:
		return
	if _joy_touch_id != -1:
		joy_visual.draw_circle(_joy_origin, JOY_MAX_RADIUS, Color(0.06, 0.10, 0.18, 0.42))
		joy_visual.draw_arc(_joy_origin, JOY_MAX_RADIUS, 0.0, TAU, 36, Color(0.20, 0.88, 1.0, 0.80), 3.0)
		joy_visual.draw_circle(_joy_current, 28.0, Color(0.20, 0.88, 1.0, 0.72))
		joy_visual.draw_arc(_joy_current, 28.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.88), 2.5)
	else:
		var ghost_center := Vector2(150.0, joy_visual.size.y - 150.0)
		joy_visual.draw_circle(ghost_center, JOY_MAX_RADIUS * 0.88, Color(0.06, 0.10, 0.18, 0.22))
		joy_visual.draw_arc(ghost_center, JOY_MAX_RADIUS * 0.88, 0.0, TAU, 32, Color(0.20, 0.88, 1.0, 0.35), 2.0)
		joy_visual.draw_circle(ghost_center, 22.0, Color(0.20, 0.88, 1.0, 0.25))


func _on_weapon_switched(weapon_data: WeaponData, _in_mag: int, _reserve: int) -> void:
	if weapon_data != null:
		_active_slot = weapon_data.slot
	_refresh_slot_styles()
	if alt_btn != null and weapon_data != null:
		if weapon_data.can_scope:
			alt_btn.text = "SCOPE"
		elif weapon_data.is_melee:
			alt_btn.text = "HEAVY"
		elif weapon_data.viewmodel_style == "ak47":
			alt_btn.text = "HOLO"
		else:
			alt_btn.text = "ALT"


func _on_scope_changed(is_scoped: bool) -> void:
	if alt_btn != null:
		alt_btn.modulate = Color(0.28, 1.0, 0.82) if is_scoped else Color(1.0, 1.0, 1.0)


func _on_bot_combat_toggled(enabled: bool) -> void:
	_refresh_bots_button(enabled)


func _refresh_bots_button(enabled: bool) -> void:
	if bots_btn == null:
		return
	bots_btn.text = "BOTS: ON" if enabled else "BOTS: OFF"
	bots_btn.modulate = Color(1.0, 0.42, 0.48) if enabled else Color(0.92, 0.96, 1.0)


func _refresh_crouch_style() -> void:
	if crouch_btn != null and _player != null:
		crouch_btn.modulate = Color(0.26, 1.0, 0.78) if _player.mobile_crouch_toggled else Color(1.0, 1.0, 1.0)


func _refresh_slot_styles() -> void:
	var btns: Array[Button] = [slot1_btn, slot2_btn, slot3_btn, slot4_btn]
	for i in range(btns.size()):
		var b := btns[i]
		if b != null:
			b.modulate = Color(0.24, 0.96, 1.0) if (i + 1) == _active_slot else Color(0.86, 0.90, 0.96, 0.78)
