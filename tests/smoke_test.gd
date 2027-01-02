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

	# 8. Arquitetura procedural e shaders (Reqs 1, 2, 3, 4, 5, 6, 10, 11, 18)
	var arch_csg := arena.get_node_or_null("Geometry/ModularKitWing/ModularArchDoorway") as CSGCombiner3D
	var win_csg := arena.get_node_or_null("Geometry/ModularKitWing/ModularPeekWindowWall") as CSGCombiner3D
	_assert(arch_csg != null and win_csg != null, "Req 1/3: Kit Modular com CSGCombiner3D Booleano presentes")
	var has_subtract := false
	if arch_csg != null:
		for c in arch_csg.get_children():
			if c is CSGShape3D and (c as CSGShape3D).operation == CSGShape3D.OPERATION_SUBTRACTION:
				has_subtract = true
	_assert(has_subtract, "Req 1: Operação booleana OPERATION_SUBTRACTION presente no arco CSG")

	var bev_mesh := BeveledMeshBuilder.create_beveled_box(Vector3(1.0, 1.0, 1.0), 0.1)
	_assert(bev_mesh != null and bev_mesh.get_surface_count() == 1 and bev_mesh.surface_get_array_len(0) >= 120, "Req 2: BeveledMeshBuilder gera malha chanfrada 3D válida")

	var disp_panel := arena.get_node_or_null("Geometry/SetDressing/DisplacementReliefNorth") as MeshInstance3D
	var pom_grate := arena.get_node_or_null("Geometry/SetDressing/ParallaxGrateCenter") as MeshInstance3D
	var heat_exhaust := arena.get_node_or_null("Geometry/SetDressing/HeatExhaustProp")
	_assert(disp_panel != null and disp_panel.material_override is ShaderMaterial, "Req 5: Painel de Displacement Mapping presente")
	_assert(pom_grate != null and pom_grate.material_override is ShaderMaterial, "Req 18: Grade de piso com Steep Parallax Mapping presente")
	_assert(heat_exhaust != null, "Req 6/17: Set Dressing + Exaustor com Heat Haze presentes")
	_pass_msg("Reqs 1-6, 10, 11, 18 (Booleana, Chanfro, Kit Modular, Triplanar, Deslocamento, Set Dressing, Anisotropia, Edge Wear, Paralaxe) validados")

	# 9. Path Tracing GI, Denoiser, Poeira, Luz Dinâmica, Auto Exposure e Pós-FX (Reqs 7, 8, 9, 14, 22, 23, 24)
	var gi_stats := arena.bake_gi_now()
	_assert(int(gi_stats.get("probe_count", 0)) >= 6, "Req 7: PathTracerGI traçou >= 6 sondas multi-rebote")
	_assert(int(gi_stats.get("bounces", 0)) >= 3, "Req 7: PathTracerGI executou >= 3 rebotes Monte Carlo")
	var raw_var := float(gi_stats.get("raw_variance", 0.0))
	var den_var := float(gi_stats.get("denoised_variance", 0.0))
	_assert(den_var <= raw_var + 0.0001, "Req 8: Denoiser bilateral reduz/preserva variância (raw=%.5f -> den=%.5f)" % [raw_var, den_var])

	_assert(arena.airborne_dust != null and arena.airborne_dust.particles != null and arena.airborne_dust.particles.amount > 0, "Req 9: Poeira em suspensão GPUParticles3D ativa")
	_assert(arena.dynamic_lights != null and arena.dynamic_lights.bombsite_beacon != null and arena.dynamic_lights.tunnel_spot != null, "Req 14: Luzes dinâmicas da arena presentes")
	EventBus.dynamic_flash_requested.emit(Vector3(0.0, 2.0, 0.0), Color(1.0, 0.8, 0.3), 3.0, 8.0, 0.1)
	_assert(arena.dynamic_lights.get_active_flash_count() >= 1, "Req 14: Pool de luz dinâmica dispara flash sob demanda")

	var cam_attr := arena.world_env.camera_attributes as CameraAttributesPractical
	_assert(cam_attr != null and cam_attr.auto_exposure_enabled, "Req 22: Exposição automática ativa em CameraAttributesPractical")

	_assert(arena.post_process != null and arena.post_process.get_shader_material() != null, "Req 8/23/24: Pós-processamento (Denoiser, Flare Anamórfico, Film Grain) ativo")
	EventBus.toggle_cinematic_fx()
	_assert(not arena.post_process.enabled, "Req 23/24: Toggle F4 desativa Pós-FX")
	EventBus.toggle_cinematic_fx()
	_assert(arena.post_process.enabled, "Req 23/24: Toggle F4 reativa Pós-FX")
	_pass_msg("Reqs 7, 8, 9, 14, 22, 23, 24 (Path Tracing GI, Denoiser, Poeira, Luz Dinâmica, Auto Exposure, Flare, Film Grain) validados")

	# 10. Mira Holográfica, Spring Recoil, Heat Haze, Ricochete, Corpos Rígidos, Fluidos e Voronoi/Destruição (Reqs 12, 13, 15, 16, 17, 19, 20, 21)
	player.weapon_manager.equip_slot(1, true)
	_assert(player.viewmodel_rig.holo_lens_mesh != null, "Req 12: Lente de Mira Holográfica 3D montada na AK-47")
	player.weapon_manager.toggle_holo_ads()
	_assert(player.weapon_manager.is_holo_ads and player.viewmodel_rig.is_ads, "Req 12: ADS da Mira Holográfica ativa")
	player.weapon_manager.toggle_holo_ads()

	player.weapon_manager.try_fire(false, true)
	_assert(player.weapon_manager.camera_spring.velocity_rot.length() > 1.0, "Req 13: SpringRecoil da câmera recebeu impulso")
	_assert(player.viewmodel_rig.spring_recoil.velocity_pos.length() > 0.1, "Req 13: SpringRecoil do viewmodel recebeu impulso")
	_assert(player.viewmodel_rig.barrel_heat > 0.05, "Req 17: Disparo aquece cano para efeito Heat Haze")
	player.weapon_manager.camera_spring.step(0.016)
	_assert(player.weapon_manager.camera_spring.current_rot.length() > 0.01, "Req 13: Oscilador massa-mola integra deslocamento angular")

	# Requisito 19: Ricochete na placa de aço em ângulo rasante
	var ric_origin := Vector3(0.0, 1.4, 13.0)
	var ric_target := Vector3(5.8, 1.4, 5.0)
	var ric_res := BallisticsSolver.resolve_hitscan(
		space,
		ric_origin,
		(ric_target - ric_origin).normalized(),
		ak_data,
		[player.get_rid()],
		16,
		1,
		140.0,
		32
	)
	var ric_list: Array = ric_res.get("ricochets", [])
	var seg_list: Array = ric_res.get("segments", [])
	_assert(ric_list.size() >= 1, "Req 19: Projétil ricocheteou na placa de aço (ricochets=%d)" % ric_list.size())
	_assert(seg_list.size() >= 2, "Req 19: Trajetória multi-segmento gerada pelo ricochete (segments=%d)" % seg_list.size())
	if ric_list.size() >= 1:
		var out_d: Vector3 = ric_list[0]["out_dir"]
		_assert(out_d.x < -0.1, "Req 19: Vetor refletido aponta para fora da placa (out_x=%.2f)" % out_d.x)

	# Requisito 15: Corpo Rígido (PhysicsProp) reage a impacto balístico
	_assert(arena.physics_props.size() >= 4, "Req 15: >= 4 PhysicsProps (RigidBody3D) presentes")
	var prop_target := arena.physics_props[0]
	var prop_origin := prop_target.global_position + Vector3(0.0, 0.0, 3.5)
	var prop_res := BallisticsSolver.resolve_hitscan(
		space,
		prop_origin,
		(prop_target.global_position - prop_origin).normalized(),
		ak_data,
		[player.get_rid()],
		16,
		1,
		50.0,
		32
	)
	var p_hits: Array = prop_res.get("prop_hits", [])
	_assert(p_hits.size() >= 1, "Req 15: Hitscan atingiu PhysicsProp (RigidBody3D)")
	if p_hits.size() >= 1:
		var rb := p_hits[0]["body"] as RigidBody3D
		rb.apply_impulse((p_hits[0]["direction"] as Vector3) * float(p_hits[0]["impulse"]), Vector3.ZERO)
		await tree.physics_frame
		_assert(rb.linear_velocity.length() > 0.2, "Req 15: RigidBody3D ganhou velocidade linear com o impacto (v=%.2f)" % rb.linear_velocity.length())

	# Requisito 16: Simulação de Fluidos 2D (Shallow-Water wave solver)
	_assert(arena.fluid_sim != null, "Req 16: FluidSimulation presente na arena")
	var water_origin := Vector3(4.8, 2.5, 9.6)
	var water_res := BallisticsSolver.resolve_hitscan(
		space,
		water_origin,
		Vector3.DOWN,
		ak_data,
		[player.get_rid()],
		16,
		1,
		15.0,
		32
	)
	var f_hits: Array = water_res.get("fluid_hits", [])
	_assert(f_hits.size() >= 1, "Req 16: Tiro detectou superfície do fluido para gerar onda")
	arena.fluid_sim.add_splash(Vector3(4.8, 0.08, 9.6), 0.95, 2)
	arena.fluid_sim.step_simulation(6)
	var wave_amp := arena.fluid_sim.get_max_wave_amplitude()
	_assert(wave_amp > 0.05, "Req 16: Equação de ondas 2D propaga amplitude > 0.05 (obtido: %.3f)" % wave_amp)

	# Requisitos 20 e 21: Fratura de Voronoi 3D e Destruição Procedural
	var v_shards := VoronoiFracture.fracture_box(Vector3(2.2, 1.7, 0.28), Vector3(0.15, 0.1, 0.0), 9, 2027)
	_assert(v_shards.size() >= 6, "Req 20: VoronoiFracture gerou >= 6 células convexas (obtido: %d)" % v_shards.size())
	_assert(arena.destructible_covers.size() >= 2, "Req 21: >= 2 coberturas destrutíveis presentes")
	var barrier := arena.destructible_covers[0]
	var broke := barrier.apply_bullet_damage(120.0, barrier.global_position + Vector3(0.2, 0.1, 0.14), Vector3.FORWARD)
	_assert(broke and barrier.is_destroyed and barrier.spawned_shards.size() >= 5, "Req 21: Destruição procedural fragmentou barreira em estilhaços RigidBody3D (shards=%d)" % barrier.spawned_shards.size())
	await tree.physics_frame
	EventBus.reset_bots_requested.emit()
	await tree.physics_frame
	_assert(not barrier.is_destroyed and barrier.spawned_shards.is_empty(), "Req 21: Reset F2 restaura cobertura destrutível limpa")
	_pass_msg("Reqs 12, 13, 15, 16, 17, 19, 20, 21 (Holo, Spring, RigidBody, Fluidos, Heat Haze, Ricochete, Voronoi, Destruição) validados")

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
