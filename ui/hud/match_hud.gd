class_name MatchHUD
extends CanvasLayer
## HUD estilizado em estética anime (camada 10, acima do SubViewport da arma).

const MAX_KILLFEED_ITEMS := 5

var _killfeed_timers: Array[Dictionary] = []

@onready var radar: RadarControl = $Root/Radar
@onready var top_banner: PanelContainer = $Root/TopBanner
@onready var status_panel: PanelContainer = $Root/StatusPanel
@onready var weapon_panel: PanelContainer = $Root/WeaponPanel
@onready var hp_label: Label = $Root/StatusPanel/VBox/HPValue
@onready var armor_label: Label = $Root/StatusPanel/VBox/ArmorValue
@onready var speed_label: Label = $Root/StatusPanel/VBox/SpeedValue
@onready var accuracy_badge: Label = $Root/StatusPanel/VBox/AccuracyBadge
@onready var weapon_label: Label = $Root/WeaponPanel/VBox/WeaponName
@onready var ammo_label: Label = $Root/WeaponPanel/VBox/AmmoValue
@onready var slot_hint_label: Label = $Root/WeaponPanel/VBox/SlotsLabel
@onready var status_banner: Label = $Root/TopBanner/BannerLabel
@onready var killfeed_box: VBoxContainer = $Root/Killfeed

var is_mobile_layout: bool = false


func _ready() -> void:
	layer = 10
	EventBus.player_health_changed.connect(_on_health_changed)
	EventBus.player_speed_updated.connect(_on_speed_updated)
	EventBus.weapon_switched.connect(_on_weapon_switched)
	EventBus.ammo_changed.connect(_on_ammo_changed)
	EventBus.kill_feed_entry.connect(_on_kill_feed)
	EventBus.bot_combat_toggled.connect(_on_bot_combat_toggled)
	EventBus.mobile_controls_toggled.connect(_apply_mobile_layout)
	EventBus.cinematic_fx_toggled.connect(_on_cinematic_fx_toggled)
	_refresh_banner(EventBus.bots_combat_enabled)


func bind_arena(player: PlayerController, blocks: Array[Rect2]) -> void:
	if radar != null:
		radar.bind(player, blocks)
	if player != null:
		_apply_mobile_layout(player.is_mobile_mode)


func _apply_mobile_layout(mobile_enabled: bool) -> void:
	is_mobile_layout = mobile_enabled
	if top_banner != null:
		top_banner.visible = not mobile_enabled
	if status_panel == null or weapon_panel == null:
		return

	if mobile_enabled:
		status_panel.anchor_left = 0.5
		status_panel.anchor_right = 0.5
		status_panel.anchor_top = 0.0
		status_panel.anchor_bottom = 0.0
		status_panel.offset_left = -368.0
		status_panel.offset_right = -142.0
		status_panel.offset_top = 54.0
		status_panel.offset_bottom = 148.0

		weapon_panel.anchor_left = 0.5
		weapon_panel.anchor_right = 0.5
		weapon_panel.anchor_top = 0.0
		weapon_panel.anchor_bottom = 0.0
		weapon_panel.offset_left = 142.0
		weapon_panel.offset_right = 368.0
		weapon_panel.offset_top = 54.0
		weapon_panel.offset_bottom = 148.0
	else:
		status_panel.anchor_left = 0.0
		status_panel.anchor_right = 0.0
		status_panel.anchor_top = 1.0
		status_panel.anchor_bottom = 1.0
		status_panel.offset_left = 26.0
		status_panel.offset_right = 258.0
		status_panel.offset_top = -126.0
		status_panel.offset_bottom = -20.0

		weapon_panel.anchor_left = 1.0
		weapon_panel.anchor_right = 1.0
		weapon_panel.anchor_top = 1.0
		weapon_panel.anchor_bottom = 1.0
		weapon_panel.offset_left = -280.0
		weapon_panel.offset_right = -26.0
		weapon_panel.offset_top = -114.0
		weapon_panel.offset_bottom = -20.0


func _process(delta: float) -> void:
	for i in range(_killfeed_timers.size() - 1, -1, -1):
		var item: Dictionary = _killfeed_timers[i]
		item["ttl"] = float(item["ttl"]) - delta
		var lbl := item["node"] as Label
		if not is_instance_valid(lbl):
			_killfeed_timers.remove_at(i)
			continue
		if float(item["ttl"]) < 1.0:
			lbl.modulate.a = maxf(0.0, float(item["ttl"]))
		if float(item["ttl"]) <= 0.0:
			lbl.queue_free()
			_killfeed_timers.remove_at(i)


func _on_health_changed(hp: int, armor: int) -> void:
	hp_label.text = "HP %d" % hp
	armor_label.text = "COLETE %d" % armor
	hp_label.modulate = Color(1.0, 0.30, 0.38) if hp <= 30 else Color(0.95, 0.98, 1.0)


func _on_speed_updated(h_spd: float, _spread_deg: float, is_accurate: bool) -> void:
	var hu_speed := int(round(h_spd * 39.37))
	speed_label.text = "%d u/s (%.1f m/s)" % [hu_speed, h_spd]
	if is_accurate:
		accuracy_badge.text = "ACCURATE"
		accuracy_badge.modulate = Color(0.22, 1.0, 0.72)
	else:
		accuracy_badge.text = "MOVING"
		accuracy_badge.modulate = Color(1.0, 0.78, 0.24)


func _on_weapon_switched(weapon_data: WeaponData, ammo_in_mag: int, reserve_ammo: int) -> void:
	weapon_label.text = weapon_data.weapon_name.to_upper()
	_update_ammo_text(weapon_data.is_melee, ammo_in_mag, reserve_ammo, false)
	var parts: Array[String] = []
	var names := {1: "AK", 2: "AWP", 3: "DEAG", 4: "KAT"}
	for s in [1, 2, 3, 4]:
		if s == weapon_data.slot:
			parts.append("[%d:%s]" % [s, names[s]])
		else:
			parts.append("%d:%s" % [s, names[s]])
	slot_hint_label.text = "  ".join(parts)


func _on_ammo_changed(ammo_in_mag: int, reserve_ammo: int, is_reloading: bool) -> void:
	var is_melee := ammo_in_mag == 0 and reserve_ammo == 0 and weapon_label.text == "KATANA"
	_update_ammo_text(is_melee, ammo_in_mag, reserve_ammo, is_reloading)


func _update_ammo_text(is_melee: bool, in_mag: int, reserve: int, is_reloading: bool) -> void:
	if is_melee:
		ammo_label.text = "MELEE  ∞"
	elif is_reloading:
		ammo_label.text = "RELOAD..."
	else:
		ammo_label.text = "%d / %d" % [in_mag, reserve]


func _on_kill_feed(attacker: String, victim: String, w_name: String, is_hs: bool, is_wb: bool) -> void:
	var badges := ""
	if is_hs:
		badges += " [HS]"
	if is_wb:
		badges += " [WALLBANG]"

	var lbl := Label.new()
	lbl.text = "%s  [%s]%s  ▸  %s" % [attacker, w_name, badges, victim]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.modulate = Color(1.0, 0.88, 0.34) if is_hs else Color(0.95, 0.97, 1.0)
	killfeed_box.add_child(lbl)
	_killfeed_timers.append({"node": lbl, "ttl": 5.0})

	while _killfeed_timers.size() > MAX_KILLFEED_ITEMS:
		var old: Dictionary = _killfeed_timers.pop_front()
		var old_node := old["node"] as Label
		if is_instance_valid(old_node):
			old_node.queue_free()


func _on_bot_combat_toggled(enabled: bool) -> void:
	_refresh_banner(enabled)


func _on_cinematic_fx_toggled(_enabled: bool) -> void:
	_refresh_banner(EventBus.bots_combat_enabled)


func _refresh_banner(combat_enabled: bool) -> void:
	var mode_str := "ON" if combat_enabled else "OFF"
	var fx_str := "ON" if EventBus.cinematic_fx_enabled else "OFF"
	status_banner.text = "WASD Mover | RMB Holo/Scope | F1 Bots:[%s] | F2 Reset | F3 Mobile | F4 Pós-FX:[%s] | ESC Mouse" % [mode_str, fx_str]
	status_banner.modulate = Color(1.0, 0.38, 0.44) if combat_enabled else Color(0.86, 0.94, 1.0)
