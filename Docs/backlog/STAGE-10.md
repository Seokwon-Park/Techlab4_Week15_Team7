---
id: STAGE-10
title: Jungle Campus Stage Gates and Hidden-Path Unlocks
status: In Progress
assignee: 황성민
branch: feature/stage-12
area: STAGE
depends_on: [STAGE-09]
created: 2026-12-06
---

# STAGE-10 - Jungle Campus Stage Gates and Hidden-Path Unlocks

## Scope & Completion Criteria

This task is split out of [STAGE-09](STAGE-09.md). It adds progression gates and hidden-path unlocks to the single-world `JRPG_JungleCampus.scene`. Stage rules come from [StagesAndFlow](../design/StagesAndFlow.md) and [Evolution](../design/Evolution.md).

- **Blocking**: Each stage has a gate (blocker) that closes the way to the next campus zone until that stage's boss is defeated. Each stage also has a hidden path that opens with the unlocked feature (Stage 1 Texture, Stage 2 3D, ...). Examples are in the per-stage lists of [STAGE-04](STAGE-04.md) and [STAGE-05](STAGE-05.md).
- **Placement**: Place gates and hidden paths in the editor, as with the STAGE-09 `Enc_` markers. A naming rule ties each one to its stage, for example `Stage02_Gate_*`. Keep them under the outliner `Stages` folder or use an `Enc_`-style prefix, so that `Tools/Stage/build_jungle_campus.py` keeps them on rebuild.
- **Toggling**: Visibility and collision (`bBlockComponent`) change together. An open gate leaves no invisible wall. A closed gate cannot be walked through.
- **Debug and checkpoints**: Gates follow `Evo` stage changes in both directions (debug keys, boss defeat) and checkpoint restore.
- **Done when**: In PIE the player cannot pass a stage's gate before its boss falls, can pass after, and hidden paths open with their feature.

### Coordination

- `고준원` (Role C): `jrpg_field.lua`, the shared scene, and the overlap with STAGE-04/05.
- `김종곤` (Role B): evolution toggle hooks if a hidden path needs a feature-specific reveal.

## Progress

- The gate code (`jrpg_field_gates.lua`) and the 2D field width change were committed on `feature/stage-10`. That branch was replaced by `feature/stage-12`, which carries those commits. In-editor placement and the PIE check continue in [STAGE-12](STAGE-12.md).
