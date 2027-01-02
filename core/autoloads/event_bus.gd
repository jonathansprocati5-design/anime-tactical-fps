extends Node
## EventBus global e registro seguro de InputMap em runtime.

signal weapon_switched(weapon_data: WeaponData, ammo_in_mag: int, reserve_ammo: int)
signal ammo_changed(ammo_in_mag: int, reserve_ammo: int, is_reloading: bool)
signal player_health_changed(hp: int, armor: int)
signal player_speed_updated(horizontal_speed: float, spread_deg: float, is_accurate: bool)
signal hit_confirmed(is_headshot: bool, is_kill: bool, is_wallbang: bool, damage: int)
signal kill_feed_entry(attacker_name: String, victim_name: String, weapon_name: String, is_headshot: bool, is_wallbang: bool)
signal bot_combat_toggled(combat_enabled: bool)
signal scope_changed(is_scoped: bool)
signal reset_bots_requested()
signal mobile_controls_toggled(enabled: bool)
signal cinematic_fx_toggled(enabled: bool)
signal dynamic_flash_requested(world_pos: Vector3, color: Color, energy: float, radius: float, duration: float)

var bots_combat_enabled: bool = false
var cinematic_fx_enabled: bool = true


func _ready() -> void:
	ensure_input_actions()


func ensure_input_actions() -> void:
	_register_key("move_forward", KEY_W)
	_register_key("move_back", KEY_S)
	_register_key("move_left", KEY_A)
	_register_key("move_right", KEY_D)
	_register_key("jump", KEY_SPACE)
	_register_key("crouch", KEY_CTRL)
	_register_key("walk", KEY_SHIFT)
	_register_key("reload", KEY_R)
	_register_key("slot_1", KEY_1)
	_register_key("slot_2", KEY_2)
	_register_key("slot_3", KEY_3)
	_register_key("slot_4", KEY_4)
	_register_key("toggle_bots_shoot", KEY_F1)
	_register_key("respawn_bots", KEY_F2)
	_register_key("toggle_mobile_controls", KEY_F3)
	_register_key("toggle_cinematic_fx", KEY_F4)
	_register_key("toggle_mouse", KEY_ESCAPE)

	_register_mouse_button("fire", MOUSE_BUTTON_LEFT)
	_register_mouse_button("alt_fire", MOUSE_BUTTON_RIGHT)


func set_bots_combat_enabled(enabled: bool) -> void:
	if bots_combat_enabled == enabled:
		return
	bots_combat_enabled = enabled
	bot_combat_toggled.emit(bots_combat_enabled)


func toggle_bots_combat() -> void:
	set_bots_combat_enabled(not bots_combat_enabled)


func toggle_cinematic_fx() -> void:
	cinematic_fx_enabled = not cinematic_fx_enabled
	cinematic_fx_toggled.emit(cinematic_fx_enabled)


func _register_key(action_name: String, keycode: Key) -> void:
	if InputMap.has_action(action_name):
		return
	InputMap.add_action(action_name)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action_name, ev)


func _register_mouse_button(action_name: String, button_index: MouseButton) -> void:
	if InputMap.has_action(action_name):
		return
	InputMap.add_action(action_name)
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	InputMap.action_add_event(action_name, ev)
