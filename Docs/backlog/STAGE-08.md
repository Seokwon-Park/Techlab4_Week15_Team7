---
id: STAGE-08
title: Single-World Jungle Campus Main Gameplay Integration
status: In Progress
assignee: 황성민
branch: feature/stage-08
area: STAGE
depends_on: []
created: 2026-12-06
---

# STAGE-08 - Single-World Jungle Campus Main Gameplay Integration

## Scope & Completion Criteria

Integrate the surveyed Jungle Campus scenes from `origin/codex/jungle-campus-survey` (`Projects/JungleCampusSurvey/`) into `HitoriProject/` as a **Single-World Jungle Campus** main gameplay scene, replacing multi-scene `OpenLevel()` transitions so boss-defeat evolution cinematics run without variable load-time breaks. Rules in [StagesAndFlow](../design/StagesAndFlow.md), [Evolution](../design/Evolution.md), and [Decisions-Resolved](../plan/Decisions-Resolved.md).

### Architecture & Fallback

- **Primary Target (Single World)**: One playable Jungle Campus `.scene` hosts Stages 1-9 and Final Boss. Campus architecture switches between only **2 geometry sets** (`Stage 0..3` Primitive vs `Stage 4..9` Detailed Campus via `_Shape`/`_Tex`/`_Mesh`), while Stages 5-9 reuse the Detailed Campus with live `jrpg_evo_*.lua` toggles (Animation, Lighting/Normal Map, Shadows, Particles, `_Flat` -> `_Terrain`).
- **Documented Fallback (2-Scene Hybrid)**: Split into Scene 1 (`Stage 1..4` Primitive) -> one `OpenLevel()` on Stage 4 Static Mesh unlock -> Scene 2 (`Stage 5..9 + Final` Detailed Campus) **only** if single-scene initial load time or VRAM/framerate profiling exceeds acceptable limits.

### Deliverables

1. **Asset & Scene Migration (`Projects/JungleCampusSurvey/` -> `HitoriProject/`)**:
   - Port campus models (`.obj`/`.mtl`), materials (`.mat`), textures, landscape heightmaps/splatmaps, and base scenes (`Test_C_Campus_Survey.scene`, `Test_C_Campus_Primitive.scene`) into `HitoriProject/Content/` with verified relative asset paths.
   - Remove survey-only preview scripts and actors (`CampusStage_Test`, `CampusStage_SkeletalDemo`, `CampusStage_View`, `campus_stage_preview.lua`, `campus_stage_profiles.lua`).
2. **Live Evolution Wiring (`jrpg_evolution.lua` / `jrpg_evo_terrain.lua`)**:
   - Align Primitive and Detailed Campus components to the `_Shape` / `_Tex` / `_Mesh` versioned-component contract so `Evo.SetStage()` transitions visuals in-place.
   - Bind the exterior approach road (`_Flat` flat mesh vs `_Terrain` landscape heightfield) to `jrpg_evo_terrain.lua`.
   - Ensure Stages 6-8 lighting/unlit material swaps, shadows, and wind/elemental particles respond cleanly to `Evo.SetStage()` without baked per-stage scene copies.
3. **Stage-Scoped Entity Groups (Visibility + Collision + Triggers Together)**: moved to [STAGE-09](STAGE-09.md) (mob/boss placement and game progression). Kept below for reference.
   - Organize stage-specific mobs (2-3 encounters per stage), bosses, hidden-path blockers/unlocks, ally join events (Stage 3 `백승현 코치님`, Stage 5 `임정환 코치님`), and zone progression gates into stage groups (`Stage01`..`Stage10`).
   - Toggle visibility, collision (`bBlockComponent`), and encounter/interaction triggers simultaneously when switching active stages so inactive stages never cause invisible walls or phantom encounters.
   - Verify bidirectional transitions (`F7`/`F8`/`F9` debug stage jumps) and pre-battle checkpoint restoration (`Checkpoint.*`).
4. **Core JRPG Loop & Arena Integration**:
   - Place `JRPG_GameDirector` (`jrpg_main.lua`), 4 BGM actors (`BGM_Field`, `BGM_Battle`, `BGM_Boss`, `BGM_Ending`, `bAutoPlay = false`, `bLooping = true`), `정글 시그니처 음료 자판기` (`[F]` full heal), and 2D/3D field camera modes (coordinate with `STAGE-02`, `STAGE-04`, `STAGE-05`).
   - Reserve a clear exterior 3 x 90m area for `BattleArenaAnchor` (`STAGE-07`) and verify field <-> battle lighting/sky/fog restoration.
5. **Performance Profiling & Verification**:
   - Measure PIE startup load time and runtime FPS with Primitive + Detailed Campus + `BattleArenaAnchor` in one scene; record whether Single World passes or triggers the 2-Scene Hybrid fallback.
   - Pass `Tools/Agent/code-rules-check.ps1` and verify uninterrupted `Evo.Stage 0 -> 9` progression in PIE.

### Ownership & Coordination

- **Primary Owner**: Role C (`고준원`) — shared campus scene, stage entity groups, field progression, and coordination with `STAGE-02`, `STAGE-04`, `STAGE-05`, `STAGE-07`.
- **Cross-Role Coordination**: Role B (`김종곤`) for `_Shape`/`_Tex`/`_Mesh` & `_Flat`/`_Terrain` evolution hooks and `BattleArenaAnchor`; Role A (`박석원`) for `jrpg_main.lua` / session checkpoint sync; Role D (`황성민`) for `BGM_*` actors and `ZoneTitle` labels.
