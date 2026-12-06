---
id: EVO-10
title: World Atmosphere Progression for Stages 6-8
status: In Progress
assignee: 김종곤
branch: feature/evo-10
area: EVO
depends_on: [STAGE-11]
created: 2026-12-06
---

# EVO-10 - World Atmosphere Progression for Stages 6-8

## Scope & Completion Criteria

Build the per-stage sky and surroundings from [Evolution](../design/Evolution.md#6-world-atmosphere-progression-stages-6-8) in the Jungle Campus scene:

- **Engine bindings (C++, Role B)**: Lua can swap the sky light panorama (skybox plus IBL cube) and set height fog density/color at runtime; directional light intensity/color already reachable from Lua is reused for lightning flashes.
- **Stage 6 (Light)**: Dark sky panorama, lowered sun and sky light, floating rock meshes around the campus animated by a Lua coroutine (slow bob and rotation).
- **Stage 7 (Shadows)**: Lightning (short sun/sky flash plus thunder SFX at random intervals), solemn tone.
- **Stage 8 (Particles)**: Camera-following rain particles outside, a red moon (emissive mesh or panorama), red fog and light tint.
- **Lookdev follow-up**: Re-tune `STAGE-11` glass, frame, and material brightness under the Stage 6+ sky.
- **Stage 9**: Decide the climax atmosphere with the user before implementing.
- **Verification**: `Evo.SetStage(5..9)` transitions in PIE show each stage's elements accumulating, with no frame drops from rain or floating rocks.

## Asset Requests (from user)

- Dark/stormy sky HDRI (`.hdr`, equirectangular, CC0) for Stage 6-7.
- Night or red sky HDRI for Stage 8, or a moon texture for a separate red moon mesh.
- 3-5 floating rock meshes (`.obj` or `.fbx` with color/normal textures).
- Rain streak texture (alpha), optional splash texture.
- Thunder SFX (2-3 variants) and a rain ambience loop (`.wav`, free license).

## Coordination Notes

- Thunder and rain sounds follow the Role D / `AUDIO-05` audio tier rules; coordinate with `황성민` before adding SFX keys to `jrpg_fx.lua`.
- Implement on the test scene first (`Test_B_JungleCampus.scene`); do not edit `JRPG_JungleCampus.scene` while `STAGE-09` / `STAGE-10` are `In Progress`.
