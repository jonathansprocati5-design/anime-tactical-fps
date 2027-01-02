# Anime Tactical FPS — Protótipo Jogável (Godot 4.4)

Protótipo inicial (Fase 1) implementando uma arena greybox estilizada em **Anime (Cel-Shading + Outlines Inverted Hull)** com física inspirada em Counter-Strike, balística hitscan/wallbang, viewmodel em `SubViewport` separado (sem *clipping* nas paredes), HUD estilizado e **6 bots de teste**.

## Como Abrir e Rodar

1. Abra a **Godot 4.4+** (Standard ou .NET).
2. Importe o arquivo `project.godot` desta pasta.
3. Pressione **F5** para iniciar diretamente na arena `res://maps/greybox_test/test_arena.tscn`.

## Controles

| Tecla | Ação |
| :--- | :--- |
| `W` `A` `S` `D` | Mover (com *counter-strafe* e *air-strafe* reais) |
| `SHIFT` | Andar silencioso (`52%` da velocidade) |
| `CTRL` | Agachar (com checagem de teto `CeilingCheck`) |
| `SPACE` | Pular (com *jump buffer* de 2 ticks) |
| `Mouse Esq.` | Atirar / Corte rápido (Katana) |
| `Mouse Dir.` | Mira Holográfica ADS (AK-47) / Scope (AWP) / Corte pesado (Katana — 2x pelas costas) |
| `R` | Recarregar |
| `1` `2` `3` `4` | AK-47 / AWP / Desert Eagle / Katana |
| `F1` | Ligar/desligar combate ativo dos bots (`BOT_Ren` e `BOT_Sora`) |
| `F2` | Resetar bots, props físicos e coberturas destrutíveis Voronoi |
| `F3` | Alternar pré-visualização dos controles mobile (touch) no PC |
| `F4` | Ligar/desligar pós-processamento cinematográfico (Denoiser, Flare Anamórfico e Film Grain) |
| `ESC` | Liberar / capturar o cursor do mouse |

## Os 24 Requisitos Técnicos Implementados

| # | Requisito | Implementação no Projeto |
| :-: | :--- | :--- |
| 1 | **Operação booleana** | `CSGCombiner3D` (`OPERATION_SUBTRACTION` / `OPERATION_UNION`) no portal em arco e janela tática ([`maps/modular/modular_kit.gd`](maps/modular/modular_kit.gd)) |
| 2 | **Chanfro (Bevel)** | Gerador procedural 3D de 26 faces com máscara de borda em `COLOR.r` ([`maps/modular/beveled_mesh_builder.gd`](maps/modular/beveled_mesh_builder.gd)) |
| 3 | **Kit modular** | Peças encaixáveis em grade de `2.0m` (arcos, janelas, pilares chanfrados e vigas) ([`maps/modular/modular_kit.gd`](maps/modular/modular_kit.gd)) |
| 4 | **Projeção triplanar** | Blending por potência nos eixos X/Y/Z com ruído procedural sem emendas UV ([`shaders/cel_world.gdshader`](shaders/cel_world.gdshader)) |
| 5 | **Deslocamento (Displacement)** | Vertex displacement real com recálculo analítico de normais em painéis subdivididos ([`shaders/cel_displacement.gdshader`](shaders/cel_displacement.gdshader)) |
| 6 | **Ambientação (Set Dressing)** | Dutos, AC, neon anime, balizadores, caixas e exaustor térmico ([`maps/modular/set_dressing_builder.gd`](maps/modular/set_dressing_builder.gd)) |
| 7 | **Traçado de caminhos (Path Tracing)** | Path Tracer Monte Carlo multi-rebote (hemisfério por cosseno + color bleeding GI) ([`core/rendering/path_tracer_gi.gd`](core/rendering/path_tracer_gi.gd)) |
| 8 | **Redução de ruído (Denoiser)** | Denoiser bilateral espacial nas sondas GI + filtro bilateral edge-preserving no pós-FX ([`core/rendering/path_tracer_gi.gd`](core/rendering/path_tracer_gi.gd), [`shaders/post_process_cinematic.gdshader`](shaders/post_process_cinematic.gdshader)) |
| 9 | **Poeira em suspensão** | `GPUParticles3D` com textura radial suave flutuando pelo volume da arena ([`effects/airborne_dust.gd`](effects/airborne_dust.gd)) |
| 10 | **Anisotropia** | Especular anisotrópico Kajiya-Kay ao longo da tangente para metal escovado e lâmina da Katana ([`shaders/cel_character.gdshader`](shaders/cel_character.gdshader)) |
| 11 | **Desgaste de borda (Edge Wear)** | Curvatura `fwidth(normal)` + máscara de chanfro `COLOR.r` + riscos metálicos ([`shaders/cel_world.gdshader`](shaders/cel_world.gdshader), [`shaders/cel_character.gdshader`](shaders/cel_character.gdshader)) |
| 12 | **Mira holográfica** | Óptica 3D na AK-47 com projeção colimada por paralaxe + ADS suave via botão direito ([`shaders/holographic_sight.gdshader`](shaders/holographic_sight.gdshader), [`weapons/viewmodel/viewmodel_rig.gd`](weapons/viewmodel/viewmodel_rig.gd)) |
| 13 | **Recuo por mola (Spring Recoil)** | Oscilador massa-mola-amortecedor de 2ª ordem na câmera e no viewmodel ([`weapons/base/spring_recoil.gd`](weapons/base/spring_recoil.gd)) |
| 14 | **Luz dinâmica** | Pool de flashes `OmniLight3D` (muzzle/ricochete/estilhaço) + farol pulsante Bombsite A + Spot do túnel ([`effects/dynamic_light_manager.gd`](effects/dynamic_light_manager.gd)) |
| 15 | **Corpo rígido (Rigid Body)** | Barris/caixas interativos que voam com tiros + estojos de latão ejetados ([`entities/props/physics_prop.gd`](entities/props/physics_prop.gd), [`entities/player/weapon_manager.gd`](entities/player/weapon_manager.gd)) |
| 16 | **Simulação de fluidos** | Solver 2D de equação de ondas Shallow-Water em `ImageTexture` reagindo a tiros e passos ([`effects/fluid_simulation.gd`](effects/fluid_simulation.gd), [`shaders/fluid_water.gdshader`](shaders/fluid_water.gdshader)) |
| 17 | **Distorção de calor (Heat Haze)** | Refração animada de tela sobre canos aquecidos e exaustor da arena ([`shaders/heat_haze.gdshader`](shaders/heat_haze.gdshader)) |
| 18 | **Paralaxe (Parallax Mapping)** | Steep Parallax Occlusion Mapping (POM) multicamada nas grades táticas de piso ([`shaders/cel_parallax_surface.gdshader`](shaders/cel_parallax_surface.gdshader)) |
| 19 | **Ricochete** | Reflexão balística em ângulos rasantes em metal/concreto + tracers multi-segmento, faíscas e áudio metálico ([`weapons/base/ballistics_solver.gd`](weapons/base/ballistics_solver.gd)) |
| 20 | **Fratura de Voronoi** | Decomposição convexa 3D real por recorte de planos bissetores em malhas e colisores convexos ([`entities/props/voronoi_fracture.gd`](entities/props/voronoi_fracture.gd)) |
| 21 | **Destruição procedural** | Coberturas que acumulam dano e estilhaçam dinamicamente ao redor do ponto de impacto ([`entities/props/destructible_cover.gd`](entities/props/destructible_cover.gd)) |
| 22 | **Exposição automática** | `CameraAttributesPractical` com adaptação dinâmica de exposição no `WorldEnvironment` ([`maps/greybox_test/test_arena.tscn`](maps/greybox_test/test_arena.tscn)) |
| 23 | **Flare anamórfico** | Estrias horizontais em alta luminância no shader de pós-processamento ([`shaders/post_process_cinematic.gdshader`](shaders/post_process_cinematic.gdshader)) |
| 24 | **Grão de filme (Film Grain)** | Granulação cinematográfica animada ponderada por luminância ([`shaders/post_process_cinematic.gdshader`](shaders/post_process_cinematic.gdshader)) |

## Compilar e Rodar no Mobile (Android)

O projeto já inclui renderizador **Vulkan Mobile** (`mobile` + compressão `ETC2/ASTC`), orientação paisagem automática (`SENSOR_LANDSCAPE`), modo imersivo, ícone vetorial (`icon.svg`), preset oficial (`export_presets.cfg`) e controles **multitouch completos**:

* **Esquerda:** joystick virtual dinâmico (inclinação parcial = *walk* silencioso).
* **Direita:** arraste para mirar; botão **FIRE** suporta atirar e arrastar o polegar ao mesmo tempo.
* **Botões táticos:** `HOLO`/`SCOPE`/`HEAVY`/`ALT`, `JUMP`, `CROUCH` (toggle), `R`, faixa `1 AK` / `2 AWP` / `3 DEAG` / `4 KAT`, `BOTS: OFF/ON` e `RESET`.

### Opção 1 — Compilador CLI (1 comando)

Requer **JDK 17/21** e **Android SDK** (`ANDROID_HOME` e `JAVA_HOME` configurados). Os scripts baixam automaticamente os templates Android da Godot 4.4 se ainda não estiverem instalados e geram `build/android/anime-tactical-fps-debug.apk`:

* **Linux / macOS:**
  ```bash
  ./tools/build_android.sh --debug
  # Para release (com keystore própria):
  # ANDROID_RELEASE_KEYSTORE=... ANDROID_RELEASE_KEYSTORE_USER=... ANDROID_RELEASE_KEYSTORE_PASS=... ./tools/build_android.sh --release
  ```
* **Windows (PowerShell):**
  ```powershell
  .\tools\build_android.ps1
  # Para release: .\tools\build_android.ps1 -Release
  ```

### Opção 2 — Pela interface da Godot 4.4

1. Instale os templates de exportação (`Editor -> Manage Export Templates`).
2. Configure o caminho do Android SDK e JDK em `Editor -> Editor Settings -> Export -> Android`.
3. Acesse `Project -> Export -> Android -> Export Project...`.

### Opção 3 — GitHub Actions (Nuvem)

O workflow `.github/workflows/build-android.yml` compila automaticamente o APK em cada `push` na `main` (ou manualmente em **Actions -> Build Android APK -> Run workflow**). Baixe o artefato `anime-tactical-fps-android-debug` e instale no celular.

### Instalar no celular via USB

```bash
adb install -r build/android/anime-tactical-fps-debug.apk
```

## Zonas de Teste na Arena

1. **Galeria de Spray (Esquerda):** parede limpa com marcadores de `10m`/`15m` e `BOT_Target` parado para testar multiplicadores de hitbox (`4.0x` cabeça, `1.0x` peito, `1.25x` barriga, `0.75x` pernas) e padrão de spray da AK-47.
2. **Estação de Wallbang (Centro-Esquerda):** painel de **Madeira (`0.22m`)** penetrável com `BOT_Wallbang` atrás dele, ao lado de um bloco de **Concreto (`0.90m`)** que bloqueia disparos.
3. **Estação de Ricochete, Voronoi, Corpos Rígidos e Fluido (Centro-Direita):** placa de aço anisotrópico para testar ricochetes direto do spawn, barreiras destrutíveis por Fratura de Voronoi, caixas/barris `RigidBody3D` e bacia de água com ondas em tempo real.
4. **Ala Modular Booleana & Set Dressing (Noroeste / Norte):** arco e janela esculpidos por CSG Subtraction, pilares chanfrados, painéis de Displacement Mapping, grades de Parallax Occlusion Mapping e exaustor com Heat Haze.
5. **Pista de Movimentação CS (Direita):** escada de 5 degraus retos (`0.30m`) para testar *stair-stepping*, túnel baixo (`1.50m`) com SpotLight dinâmico para *crouch* + `CeilingCheck`, caixas chanfradas e plataforma de *bhop/air-strafe*.
6. **Mini Bombsite A (Norte):** `BOT_Kaito` e `BOT_Yuki` (*Strafe Runners*) + `BOT_Ren` e `BOT_Sora` (patrulha e combate em rajada ao ativar `F1`), iluminados pelo farol dinâmico pulsante.

## Verificação Headless (CLI)

```bash
godot4 --headless --path . --import --quit
godot4 --headless --path . res://tests/smoke_test.tscn
```

## Estrutura de Pastas

- `core/autoloads/`: `EventBus`, `WeaponRegistry`, `SoundSynth` (áudio procedural com oclusão 3D, ricochete, estilhaço e água).
- `core/physics/`: `CsMovementParams`, `SurfaceMaterialData`.
- `core/rendering/`: `PathTracerGI` (Monte Carlo multi-rebote + Denoiser bilateral).
- `shaders/`: `cel_character`, `cel_world`, `outline_inverted_hull`, `cel_displacement`, `cel_parallax_surface`, `heat_haze`, `holographic_sight`, `fluid_water`, `post_process_cinematic`.
- `weapons/`: `WeaponData`, `SpringRecoil`, `BallisticsSolver` (hitscan + wallbang + ricochete + melee) e `ViewmodelRig` (Layer 2 + mira holográfica + heat haze).
- `entities/player/`: `PlayerController`, `MovementController`, `WeaponManager`, `HealthComponent`, `HitboxZone`.
- `entities/bot/`: `TacticalBot` e `BotVisuals`.
- `entities/props/`: `PhysicsProp`, `VoronoiFracture`, `DestructibleCover`.
- `effects/`: `AirborneDust`, `DynamicLightManager`, `FluidSimulation`.
- `maps/modular/`: `BeveledMeshBuilder`, `ModularKit`, `SetDressingBuilder`.
- `maps/greybox_test/`: `test_arena.tscn` e `test_arena.gd`.
- `ui/hud/`: `MatchHUD`, `DynamicCrosshair`, `RadarControl`.
- `ui/mobile/`: `MobileControls` (joystick virtual, look pad e botões multitouch).
- `ui/vfx/`: `CinematicPostProcess` (Denoiser + Flare Anamórfico + Film Grain).
- `tools/`: `build_android.sh` e `build_android.ps1` (compiladores Android APK).
- `.github/workflows/`: `build-android.yml` (CI para gerar APK na nuvem).
- `tests/`: `smoke_test.gd` / `smoke_test.tscn`.

## Próximos Passos (Evolução conforme Arquitetura)

- Fase 2: Migrar `MovementController` e `BallisticsSolver` para C# (.NET 8) caso necessário para 128-tick, adicionar `DedicatedServer` (`ENetMultiplayerPeer` + *Client-Side Prediction*, *Reconciliation* e *Lag Compensation*) e modelos `.glb` anime do Blender com normais suavizadas em Vertex Color.
