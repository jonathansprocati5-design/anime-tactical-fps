extends Node
## Teste headless completo da Fase 1 (cena, física CS, headshot, wallbang, bloqueio em concreto, armas e bots).
## Executar via: godot4 --headless --path . res://tests/smoke_test.tscn

var _failures: int = 0
var _killfeed_events: Array = []


func _ready() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== INICIANDO SMOKE TEST (ANIME TACTICAL FPS - GODOT 4.4) ===")

	var tree := get_tree()
	var arena_scene := load("res://maps/greybox_test/test_arena.tscn") as PackedScene
	_assert(arena_scene != null, "Carregar test_arena.tscn")
	if arena_scene == null:
		tree.quit(1)
		return

	var arena := arena_scene.instantiate() as TestArena
	tree.root.add_child(arena)
	tree.current_scene = arena

	# Aguarda estabilização inicial da física (chão + raycasts)
	for _i in range(6):
		await tree.physics_frame

	EventBus.kill_feed_entry.connect(_on_killfeed)

	# 1. Estrutura da cena
	var player := arena.get_node_or_null("Player") as PlayerController
	var hud := arena.get_node_or_null("MatchHUD") as MatchHUD
	var bots_node := arena.get_node_or_null("Bots")
	_assert(player != null, "Player instanciado")
	_assert(hud != null, "MatchHUD instanciado")
	_assert(player.viewmodel_camera != null and player.viewmodel_rig != null, "SubViewport e ViewmodelRig presentes")
	_assert(bots_node != null and bots_node.get_child_count() == 6, "Exatamente 6 bots presentes (atual: %d)" % (bots_node.get_child_count() if bots_node else -1))
	_assert(arena.get_node_or_null("Geometry/WallbangWoodPanel") != null, "Painel de madeira (wallbang) presente")
	_assert(arena.get_node_or_null("Geometry/WallbangConcreteBlock") != null, "Bloco de concreto grosso presente")
	_pass_msg("Estrutura da cena validada")

	# 2. Física CS: aceleração, counter-strafe, crouch e jump
	var dt := 1.0 / 64.0
	var mc := player.movement
	var ak_speed := player.weapon_manager.get_move_speed()
	player.global_position = Vector3(0.0, 0.05, 13.0)
	mc.reset_state()
	for _i in range(4):
		await tree.physics_frame

	# Acelera para a direita (D)
	for _i in range(28):
		mc.step(dt, Vector2(1.0, 0.0), 0.0, false, false, false, ak_speed)
	var peak_spd := mc.get_horizontal_speed()
	_assert(peak_spd > 4.0, "Aceleração lateral > 4.0 m/s (obtido: %.2f)" % peak_spd)

	# Counter-strafe oposto (A)
	for _i in range(10):
		mc.step(dt, Vector2(-1.0, 0.0), 0.0, false, false, false, ak_speed)
	var stopped_spd := mc.get_horizontal_speed()
	var accurate_after := player.weapon_manager.is_accurate()
	_assert(stopped_spd < 1.8, "Counter-strafe freia para < 1.8 m/s (obtido: %.2f)" % stopped_spd)
	_assert(accurate_after, "Tiro fica ACCURATE após counter-strafe (speed=%.2f)" % stopped_spd)

	# Crouch e Jump
	mc.force_crouch_state(true)
	_assert(is_equal_approx(mc.current_height, mc.params.crouch_height), "Crouch reduz altura para %.2f" % mc.params.crouch_height)
	mc.force_crouch_state(false)
	_assert(is_equal_approx(mc.current_height, mc.params.stand_height), "Stand restaura altura para %.2f" % mc.params.stand_height)

	for _i in range(4):
		await tree.physics_frame
	mc.step(dt, Vector2.ZERO, 0.0, true, false, false, ak_speed)
	_assert(player.velocity.y > 0.0, "Jump aplica velocidade vertical positiva (vy=%.2f)" % player.velocity.y)
	_pass_msg("Física CS validada (peak=%.2f m/s -> cs=%.2f m/s)" % [peak_spd, stopped_spd])

	# Reposiciona jogador estável
	player.global_position = Vector3(0.0, 0.05, 13.0)
	mc.reset_state()
	for _i in range(4):
		await tree.physics_frame

	# 3. Gunplay direto: headshot em BOT_Target
	var target_bot := arena.get_node_or_null("Bots/BOT_Target") as TacticalBot
	_assert(target_bot != null, "BOT_Target encontrado")
	var space := player.get_world_3d().direct_space_state
	var ak_data := WeaponRegistry.get_by_slot(1)
	var target_head := target_bot.global_position + Vector3(0.0, 1.56, 0.0)
	var direct_origin := target_head + Vector3(0.0, 0.0, 4.5)
	var direct_res := BallisticsSolver.resolve_hitscan(
		space,
		direct_origin,
		(target_head - direct_origin).normalized(),
		ak_data,
		[player.get_rid()],
		16,
		1
	)
	var direct_hits: Array = direct_res.get("bot_hits", [])
	_assert(direct_hits.size() >= 1, "Tiro direto acertou BOT_Target")
	var direct_dmg := 0
	if direct_hits.size() >= 1:
		var dh: Dictionary = direct_hits[0]
		direct_dmg = int(dh["damage"])
		_assert(bool(dh["is_headshot"]), "Acertou HeadHitbox (is_headshot=true)")
		_assert(direct_dmg >= 100, "Headshot de AK-47 causa >= 100 de dano (obtido: %d)" % direct_dmg)
		var killed := target_bot.receive_hit(dh["raw_damage"], ak_data.armor_penetration, dh["is_headshot"], dh["is_wallbang"], ak_data.weapon_name, "SmokeTest")
		_assert(killed and not target_bot.is_alive(), "BOT_Target morreu com o headshot")
		_assert(_killfeed_events.size() >= 1, "Killfeed emitiu evento de eliminação")
	_pass_msg("Gunplay direto / headshot / killfeed validados (dmg=%d)" % direct_dmg)

	# 4. Wallbang através da madeira em BOT_Wallbang
	var wb_bot := arena.get_node_or_null("Bots/BOT_Wallbang") as TacticalBot
	_assert(wb_bot != null, "BOT_Wallbang encontrado")
	var wb_head := wb_bot.global_position + Vector3(0.0, 1.56, 0.0)
	var wb_origin := Vector3(-5.5, 1.56, 8.0) # Painel de madeira está em z=2.0, bot em z=-1.2
	var wb_res := BallisticsSolver.resolve_hitscan(
		space,
		wb_origin,
		(wb_head - wb_origin).normalized(),
		ak_data,
		[player.get_rid()],
		16,
		1
	)
	var wb_hits: Array = wb_res.get("bot_hits", [])
	_assert(wb_hits.size() >= 1, "Tiro atravessou madeira e acertou BOT_Wallbang")
	var wb_dmg := 0
	if wb_hits.size() >= 1:
		var wh: Dictionary = wb_hits[0]
		wb_dmg = int(wh["damage"])
		_assert(bool(wh["is_wallbang"]), "Hit marcado como is_wallbang=true")
		_assert(wb_dmg > 0 and wb_dmg < direct_dmg, "Dano de wallbang reduzido e > 0 (wb=%d vs direto=%d)" % [wb_dmg, direct_dmg])
	_pass_msg("Wallbang em madeira validado (wb_dmg=%d)" % wb_dmg)

	# 5. Bloqueio total no concreto grosso (0.9m)
	var conc_origin := Vector3(-1.2, 1.56, 8.0)
	var conc_res := BallisticsSolver.resolve_hitscan(
		space,
		conc_origin,
		Vector3(0.0, 0.0, -1.0),
		ak_data,
		[player.get_rid()],
		16,
		1
	)
	var conc_end: Vector3 = conc_res.get("end_point", Vector3.ZERO)
	_assert(conc_end.z > 1.5, "Concreto grosso bloqueia projétil (end_z=%.2f)" % conc_end.z)
	_pass_msg("Bloqueio em concreto 0.9m validado (end_z=%.2f)" % conc_end.z)

	# 6. Troca de armas (1..4), scope da AWP, reload, F1/F2
	player.weapon_manager.equip_slot(2, true)
	_assert(player.weapon_manager.current_weapon.weapon_name == "AWP", "Slot 2 equipa AWP")
	player.weapon_manager.toggle_scope()
	_assert(player.weapon_manager.is_scoped, "Scope da AWP ativa")
	player.weapon_manager.toggle_scope()
	_assert(not player.weapon_manager.is_scoped, "Scope da AWP desativa")

	player.weapon_manager.equip_slot(3, true)
	_assert(player.weapon_manager.current_weapon.weapon_name == "Desert Eagle", "Slot 3 equipa Desert Eagle")
	player.weapon_manager.equip_slot(4, true)
	_assert(player.weapon_manager.current_weapon.weapon_name == "Katana", "Slot 4 equipa Katana")

	player.weapon_manager.equip_slot(1, true)
	player.weapon_manager.try_fire(false, true)
	_assert(player.weapon_manager.get_ammo_in_mag() == 29, "Disparo consome 1 bala (restante: %d)" % player.weapon_manager.get_ammo_in_mag())
	player.weapon_manager.start_reload()
	_assert(player.weapon_manager.state == WeaponManager.WeaponState.RELOADING, "Reload inicia corretamente")

	EventBus.toggle_bots_combat()
	_assert(EventBus.bots_combat_enabled, "Toggle F1 ativa combate dos bots")
	EventBus.toggle_bots_combat()
	_assert(not EventBus.bots_combat_enabled, "Toggle F1 desativa combate dos bots")

	EventBus.reset_bots_requested.emit()
	await tree.physics_frame
	_assert(target_bot.is_alive(), "Reset F2 revive BOT_Target imediatamente")
	_pass_msg("Armas, scope, reload e controles F1/F2 validados")

	# 7. Controles mobile multitouch e layout adaptativo do HUD
	var mobile_ui := arena.get_node_or_null("MobileControls") as MobileControls
	_assert(mobile_ui != null, "MobileControls presente na arena")
	player.set_mobile_mode(true)
	_assert(mobile_ui.visible, "MobileControls visível em modo mobile")
	_assert(hud.is_mobile_layout, "MatchHUD muda para layout mobile")

	player.global_position = Vector3(0.0, 0.05, 13.0)
	player.movement.reset_state()
	player.mobile_move_vec = Vector2(1.0, 0.0)
	for _i in range(15):
		await tree.physics_frame
	var touch_spd := player.movement.get_horizontal_speed()
	_assert(touch_spd > 2.5, "Joystick virtual move jogador > 2.5 m/s (obtido: %.2f)" % touch_spd)
	player.mobile_move_vec = Vector2.ZERO

	var yaw_before := player.yaw_rad
	var pitch_before := player.pitch_rad
	player.add_look_delta(Vector2(40.0, -10.0))
	_assert(not is_equal_approx(player.yaw_rad, yaw_before) and not is_equal_approx(player.pitch_rad, pitch_before), "Arraste touch rotaciona câmera (yaw e pitch)")

	player.toggle_mobile_crouch()
	_assert(player.mobile_crouch_toggled, "Botão CROUCH ativa toggle mobile")
	await tree.physics_frame
	_assert(player.movement.is_crouching, "Jogador agacha via toggle mobile")

	player.set_mobile_mode(false)
	_assert(not mobile_ui.visible and not hud.is_mobile_layout, "Desativar modo mobile restaura layout desktop")
	_pass_msg("Controles mobile multitouch e layout HUD validados (touch_spd=%.2f m/s)" % touch_spd)

	if _failures > 0:
		printerr("=== SMOKE TEST FALHOU COM %d ERRO(S) ===" % _failures)
		tree.quit(1)
	else:
		print("=== TODOS OS TESTES PASSARAM (0 FALHAS) ===")
		tree.quit(0)


func _on_killfeed(attacker: String, victim: String, w_name: String, is_hs: bool, is_wb: bool) -> void:
	_killfeed_events.append({
		"attacker": attacker,
		"victim": victim,
		"weapon": w_name,
		"hs": is_hs,
		"wb": is_wb,
	})


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _pass_msg(msg: String) -> void:
	print("[PASS] %s" % msg)
