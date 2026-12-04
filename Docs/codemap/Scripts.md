# Scripts & Engine Bindings Map

> Purpose: Inventory of all JRPG Lua modules on `main` and relevant C++ Lua binding files. | Parent: [codemap/README](README.md)

## Lua Modules (`HitoriProject/Content/Scripts/`)

| File | Owner | Role |
|---|---|---|
| `jrpg_main.lua` | A | Main state machine (boot/title/story/field/battle/result/credits), input edges, tick dispatch |
| `jrpg_battle.lua` | A | Turn-based battle state machine, multi-enemy encounters, dodge grid, parry, class skills |
| `jrpg_battle_clock.lua` | A | Dedicated millisecond battle clock (paused in hitstop/timestop, isolated from attack slowmo) |
| `jrpg_battle_judge.lua` | A | Attack/defense judgment windows (`>= 24ms`), spam lockout, parry priority, timing-bar math |
| `jrpg_battle_present.lua` | A | Adapter routing `Battle.*` events to `jrpg_present.lua` and `jrpg_ui.lua` |
| `jrpg_data_party.lua` | A | Hero roster stats, skills, `JUDGE_CONFIG`, portrait IDs |
| `jrpg_session.lua` | A | Shared run state (`S.Run`, `S.Actors`), hero stat helpers, score breakdown |
| `jrpg_util.lua` | A | Shared helpers (audio, VFX, camera aim, hit-test rects, anim flags) |
| `jrpg_evolution.lua` | B | Evolution stage (`0..9`) registry, toggle dispatch, boss exceptions |
| `jrpg_evolution_director.lua` | B | Evolution reveal sequence orchestration |
| `jrpg_evo_look.lua` | B | Stage 1 Texture toggle (average color monochrome <-> textured) & hit/KO visual states |
| `jrpg_evo_view.lua` | B | Stage 2 3D toggle (orthographic top-view <-> perspective dolly transition) |
| `jrpg_evo_audio.lua` | B | Stage 3 Audio toggle (global mute gate + boss exception allowance) |
| `jrpg_evo_anim.lua` | B | Stage 4/5 Static mesh & Skeletal T-pose <-> animation playback toggle |
| `jrpg_evo_shadow.lua` | B | Stage 7 Shadow `CastShadow` toggle |
| `jrpg_evo_particle.lua` | B | Stage 8 Particle component visibility toggle (with boss exception) |
| `jrpg_evo_terrain.lua` | B | Stage 9 `_Flat` <-> `_Terrain` actor visibility & collision toggle |
| `jrpg_evo_hero.lua` | B | Ally visuals: class primitive (`EvoHeroShape`, added at runtime) before Static Mesh, class-colored mannequin after; follows `Run.party` slots and `Run.leaderIndex` |
| `jrpg_evo_cutscene.lua` | B | Common evolution reveal sequence (`EvoCut.Play`): slow-mo, freeze, unlock banner, feature reveal, result, field, hidden path |
| `jrpg_evo_turnon.lua` | B | Per-feature reveal cinematics (3D tilt, lights on, sun sweep shadows, terrain rise) |
| `jrpg_evo_path.lua` | B | Hidden path camera (`EvoPath_<Id>` targets, `EvoPathCam` / `EvoPathCam_<Id>`) |
| `jrpg_battle_camera.lua` | B | Battle camera shots computed from the ally/enemy frame; 2D top-view framing and first-3D-battle drop-in |
| `jrpg_action.lua` | B | Action playback router (pre-anim fallback vs skeletal anim) |
| `jrpg_battle_actor.lua` | B | Battle character animation state machine |
| `jrpg_npc_anim.lua` | B | Field NPC animation controller |
| `jrpg_player_anim.lua` | B | Field player animation controller |
| `jrpg_field.lua` | C | Field movement, interactions, encounters, checkpoints |
| `jrpg_data_enemy.lua` | C | Enemy definitions and patterns |
| `jrpg_ui.lua` | D | Widget lifecycle, HUD/battle/overlay refresh, tiered UI evolution (`Tier 0/1/2`), class colors |
| `jrpg_text.lua` | D | Team 7 story (`STORY` table), dialogue beats, staff roll, tutorial/unlock/join notices |
| `jrpg_fx.lua` | D | Sound playback wrapper & combat presentation (hitstop, timestop, slowmo, camera zoom) |
| `jrpg_present.lua` | D | Presentation integration facade combining `jrpg_ui`, `jrpg_fx`, and `jrpg_text` |

## Key Engine C++ Binding Files (`Source/Runtime/`)

- `Source/Runtime/Script/LuaBindings.cpp` — Core Lua bindings (`PlaySound2D`, `OpenLevel`, `SetGameValue`/`GetGameValue`, `Widget` runtime setters, coroutines).
- `Source/Runtime/Script/LuaBindingsInput.cpp` — Input, time, and camera bindings (`StartHitStop`, `StartCameraFade`, `StartCameraShake`) and the screen shatter effect (`StartScreenShatter`, `StopScreenShatter`, `IsScreenShattering`; renderer in `Render/PostProcess/ScreenShatterRenderer.*`).
- `Source/Runtime/Script/LuaScriptManager.cpp` / `.h` — Engine `require()` loader and `FScopedOwner`.
- `Source/Runtime/UI/Image.h`, `Border.h`, `TextBlock.h`, `ProgressBar.h`, `Button.h`, `Slider.h`, `Widget.h` — UI widget classes and `EUIVisibility`.
