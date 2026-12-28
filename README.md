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
| `ESC` | Liberar / capturar o cursor do mouse |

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
- `tests/`: `smoke_test.gd`.

## Próximos Passos (Evolução conforme Arquitetura)

- Fase 2: Migrar `MovementController` e `BallisticsSolver` para C# (.NET 8) caso necessário para 128-tick, adicionar `DedicatedServer` (`ENetMultiplayerPeer` + *Client-Side Prediction*, *Reconciliation* e *Lag Compensation*) e modelos `.glb` anime do Blender com normais suavizadas em Vertex Color.
