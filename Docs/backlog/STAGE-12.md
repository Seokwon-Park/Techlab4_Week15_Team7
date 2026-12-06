---
id: STAGE-12
title: Jungle Campus Encounter and Gate Actor Placement
status: In Progress
assignee: 황성민
branch: feature/stage-12
area: STAGE
depends_on: [STAGE-09, STAGE-10]
created: 2026-12-06
---

# STAGE-12 - Jungle Campus Encounter and Gate Actor Placement

## Scope & Completion Criteria

Place the per-stage actors in the single-world `HitoriProject/Content/Scenes/JRPG_JungleCampus.scene` with the editor. The code that drives them comes from [STAGE-09](STAGE-09.md) (encounter markers) and [STAGE-10](STAGE-10.md) (gates and hidden paths). Stage rules come from [StagesAndFlow](../design/StagesAndFlow.md).

- **Encounters**: For every encounter id in `ENCOUNTER_DB` (`jrpg_data_enemy.lua`, `s1_mob_1` through `final_boss`), place an empty actor `Enc_<encounter id>`. The actor is the spawn transform, and the monster is attached to it. The current stage's mobs and boss appear from the stage start.
- **Gates and hidden paths**:
  - `StageNN_Gate_*` blocks the way to the next campus zone until the stage NN boss falls (`Evo` stage >= NN). It needs collision (`bBlockComponent`).
  - `StageNN_Path_*` appears at the same point.
  - Both are moved below ground while absent.
- **Rebuild safety**: `Tools/Stage/build_jungle_campus.py` keeps actors whose names start with `Enc_` or `StageNN_`, and actors in the outliner `Stages` folder.
- **Done when**: In PIE, each stage from 1 to 10 shows its own mobs and boss, its gate blocks until the boss is defeated, and its hidden path opens afterwards. The saved scene is committed.

### Coordination

- `고준원` (Role C): the shared scene and `jrpg_field.lua`.
- [STAGE-11](STAGE-11.md) (`김종곤`) edits the same campus look. Rebuild the scene with the script only after syncing with that branch.

## Progress

- Placed 27 `Enc_` markers (stages 1-9), `Stage00_Wall_0`-`3` (always blocking Box walls), and Box gates `Stage01_Gate_1`-`4`, `Stage02_Gate_1`-`5`, `Stage03_Gate_1`. Further gates are not planned because they restrict free movement. The gate feature stays in place.
- Engine: a shape component with `bBlockComponent` on now blocks character movement even when hidden (`CollisionQueryFilterCallback.cpp`), so a Box Component works as an invisible wall.
- Open: `Enc_final_boss` is not placed yet. Its path is meant to open with the stage-9 terrain rise.
