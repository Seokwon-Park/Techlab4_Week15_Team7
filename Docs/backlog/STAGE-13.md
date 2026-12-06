---
id: STAGE-13
title: Apply STAGE-11 Lookdev to the Main Jungle Campus Scene
status: In Progress
assignee: 황성민
branch: feature/stage-13
area: STAGE
depends_on: [STAGE-11, STAGE-12]
created: 2026-12-06
---

# STAGE-13 - Apply STAGE-11 Lookdev to the Main Jungle Campus Scene

## Scope & Completion Criteria

[STAGE-11](../history/STAGE/STAGE-11.md) upgraded a copy of the campus, `Test_B_JungleCampus.scene`. It changed lighting, PBR materials, the replaced trees, bushes, benches, lamps and air conditioners, and the landscape layer textures. The game scene `JRPG_JungleCampus.scene` has received the [STAGE-12](../history/STAGE/STAGE-12.md) placements since then.

- Build the game scene from the lookdev copy.
- Keep from the game scene:
  - the game rig (director, player, cameras, battle slots, BGM, vending machine);
  - the `Enc_` markers, `Stage00_Wall_*` and `StageNN_Gate_*` actors;
  - the saved visibility that `jrpg_evo_campus.lua` treats as each component's original state.
- `Tools/Stage/build_jungle_campus.py` can no longer regenerate this scene without losing the lookdev. Guard it and record the new workflow.
- **Done when**: In PIE the game scene looks like the lookdev copy from stage 4. At stages 0-3 the Primitive campus shows. Markers, walls and gates behave as in STAGE-12.
