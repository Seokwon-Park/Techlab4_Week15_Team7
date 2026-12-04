# EVO-01 | 2026-12-04 | Evolution - Core System & 9 Global Feature Toggles

> Purpose: Completion log for PR #2 (`feat/evolution-core`). | Parent: [history/README](../README.md) | Related: [Evolution](../../design/Evolution.md), [Scripts](../../codemap/Scripts.md)

### 2026-12-04: EVO-01 - Evolution Core & 9 Feature Toggles

- Owner: `고준원` (Role B). Merged to `main` via PR #2 (`f757637`).
- Implemented evolution core registry, director, action router, and all 9 global feature toggles with boss exception support:
  - Stage 1 Texture (`jrpg_evo_look.lua`, average-color monochrome <-> textured, hit flash & KO gray)
  - Stage 2 3D View (`jrpg_evo_view.lua`, orthographic top-view <-> perspective dolly transition)
  - Stage 3 Audio (`jrpg_evo_audio.lua`, engine mute gate + boss exception allowance)
  - Stage 4/5 Static Mesh & Skeletal Animation (`jrpg_evo_anim.lua`, T-pose lock <-> animation playback)
  - Stage 6 Lighting + Normal Map (Unlit <-> Lit per material with boss exception)
  - Stage 7 Shadows (`jrpg_evo_shadow.lua`, runtime `CastShadow` toggle)
  - Stage 8 Particles (`jrpg_evo_particle.lua`, particle visibility toggle with boss exception)
  - Stage 9 Terrain (`jrpg_evo_terrain.lua`, `_Flat` <-> `_Terrain` visibility & collision toggle)
- Verification scene: `HitoriProject/Content/Scenes/evotest.scene`.
