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
| `Mouse Dir.` | Scope (AWP) / Corte pesado (Katana — 2x pelas costas) |
| `R` | Recarregar |
| `1` `2` `3` `4` | AK-47 / AWP / Desert Eagle / Katana |
| `F1` | Ligar/desligar combate ativo dos bots (`BOT_Ren` e `BOT_Sora`) |
| `F2` | Resetar e reviver todos os bots imediatamente |
| `F3` | Alternar pré-visualização dos controles mobile (touch) no PC |
| `ESC` | Liberar / capturar o cursor do mouse |

## Compilar e Rodar no Mobile (Android)

O projeto já inclui renderizador **Vulkan Mobile** (`mobile` + compressão `ETC2/ASTC`), orientação paisagem automática (`SENSOR_LANDSCAPE`), modo imersivo, ícone vetorial (`icon.svg`), preset oficial (`export_presets.cfg`) e controles **multitouch completos**:

* **Esquerda:** joystick virtual dinâmico (inclinação parcial = *walk* silencioso).
* **Direita:** arraste para mirar; botão **FIRE** suporta atirar e arrastar o polegar ao mesmo tempo.
* **Botões táticos:** `SCOPE`/`HEAVY`/`ALT`, `JUMP`, `CROUCH` (toggle), `R`, faixa `1 AK` / `2 AWP` / `3 DEAG` / `4 KAT`, `BOTS: OFF/ON` e `RESET`.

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
3. **Pista de Movimentação CS (Direita):** escada de 5 degraus retos (`0.30m`) para testar *stair-stepping*, túnel baixo (`1.50m`) para *crouch* + `CeilingCheck`, caixas escalonadas e plataforma de *bhop/air-strafe*.
4. **Mini Bombsite A (Norte):** `BOT_Kaito` e `BOT_Yuki` (*Strafe Runners*) + `BOT_Ren` e `BOT_Sora` (patrulha e combate em rajada ao ativar `F1`).

## Verificação Headless (CLI)

```bash
godot4 --headless --path . --import --quit
godot4 --headless --path . res://tests/smoke_test.tscn
```

## Estrutura de Pastas

- `core/autoloads/`: `EventBus`, `WeaponRegistry`, `SoundSynth` (áudio procedural com oclusão 3D).
- `core/physics/`: `CsMovementParams`, `SurfaceMaterialData`.
- `shaders/`: `cel_character.gdshader`, `cel_world.gdshader`, `outline_inverted_hull.gdshader`.
- `weapons/`: `WeaponData`, `BallisticsSolver` (hitscan + wallbang + melee) e `ViewmodelRig` (Layer 2).
- `entities/player/`: `PlayerController`, `MovementController`, `WeaponManager`, `HealthComponent`, `HitboxZone`.
- `entities/bot/`: `TacticalBot` e `BotVisuals`.
- `maps/greybox_test/`: `test_arena.tscn` e `test_arena.gd`.
- `ui/hud/`: `MatchHUD`, `DynamicCrosshair` (reage à precisão e scope da AWP) e `RadarControl`.
- `ui/mobile/`: `MobileControls` (joystick virtual, look pad e botões multitouch).
- `tools/`: `build_android.sh` e `build_android.ps1` (compiladores Android APK).
- `.github/workflows/`: `build-android.yml` (CI para gerar APK na nuvem).
- `tests/`: `smoke_test.gd` / `smoke_test.tscn`.

## Próximos Passos (Evolução conforme Arquitetura)

- Fase 2: Migrar `MovementController` e `BallisticsSolver` para C# (.NET 8) caso necessário para 128-tick, adicionar `DedicatedServer` (`ENetMultiplayerPeer` + *Client-Side Prediction*, *Reconciliation* e *Lag Compensation*) e modelos `.glb` anime do Blender com normais suavizadas em Vertex Color.
