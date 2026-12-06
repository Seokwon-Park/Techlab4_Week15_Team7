---
id: STAGE-11
title: Jungle Campus Static Mesh Textures and Lighting Lookdev
status: In Progress
assignee: 김종곤
branch: feature/stage-11
area: STAGE
depends_on: []
created: 2026-12-06
---

# STAGE-11 - Jungle Campus Static Mesh Textures and Lighting Lookdev

## Scope & Completion Criteria

Improve visual quality of the Jungle Campus scene on an isolated copy (`HitoriProject/Content/Scenes/Test_B_JungleCampus.scene`), keeping the shared original `HitoriProject/Content/Scenes/JRPG_JungleCampus.scene` untouched during lookdev:

- **Isolated Scene Copy**: Duplicate `JRPG_JungleCampus.scene` into `Test_B_JungleCampus.scene` for safe iteration without conflicting with active `STAGE-09` / `STAGE-10` edits.
- **Static Mesh Materials & Textures (Stage 4 / Stage 6)**: Upgrade flat/blockout campus surfaces (rooftop concrete, walls, glazing, walkways, courtyard ramps, orange balcony accent, parking lot) with higher-quality diffuse textures, normal maps, and tuned roughness/specular values so Stage 4 (Static Mesh) and Stage 6 (Lighting + Normal Map) unlocks deliver a clear visual leap.
- **Lighting & Atmosphere Placement (Stage 6)**: Place and tune directional sun light, sky/ambient fill, courtyard/balcony/pathway accent point and spot lights, and evolution-aware lighting lookdev so depth, contrast, and readability improve across the campus.
- **Verification**: Validate scene JSON integrity, verify `Evo.SetStage(4)` / `Evo.SetStage(6)` / `Evo.SetStage(9)` visual transitions in PIE on `Test_B_JungleCampus.scene`, and prepare clean merge/handoff notes for integration into `JRPG_JungleCampus.scene` after `STAGE-09` / `STAGE-10`.

## Coordination Notes

- Do **not** modify `HitoriProject/Content/Scenes/JRPG_JungleCampus.scene` directly while `STAGE-09` / `STAGE-10` (`황성민`) are `In Progress`.
- Record new scene entry in `Docs/codemap/Scenes.md` on completion if retained.
