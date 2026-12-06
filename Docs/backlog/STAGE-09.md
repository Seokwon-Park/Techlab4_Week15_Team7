---
id: STAGE-09
title: Jungle Campus Stage Groups, Mob and Boss Placement and Game Progression
status: In Progress
assignee: 황성민
branch: feature/stage-09
area: STAGE
depends_on: [STAGE-08]
created: 2026-12-06
---

# STAGE-09 - Jungle Campus Stage Groups, Mob and Boss Placement and Game Progression

## Scope & Completion Criteria

Split out of [STAGE-08](../history/STAGE/STAGE-08.md) deliverable 3. STAGE-08 delivers the single-world `JRPG_JungleCampus.scene`:
- Primitive and Detailed campus sets, switched at Evo stage 4.
- The landscape heightmap swap at stage 9.
- `JRPG_GameDirector`, the game `Player`, the battle rig, `BGM_*` actors, `Prop_VendingMachine`.
- `BattleArenaAnchor` at `(-0.5, -1500, 0)`.

This task fills that campus with the playable Stage 1 -> Final Boss progression. Stage rules come from [StagesAndFlow](../design/StagesAndFlow.md) and [Evolution](../design/Evolution.md).

### Deliverables

1. **Stage Groups (`Stage01`..`Stage10`)**
   - Place per stage: 2-3 mob encounters and 1 boss. Hidden-path blockers/unlocks and zone progression gates moved to [STAGE-10](../history/STAGE/STAGE-10.md).
   - Done: encounter markers `Enc_<encounter id>` (empty actors placed in the editor). The monster is dressed on the marker. Only the current stage's (`Evo` stage + 1) living encounters stay in place; other stages and defeated encounters are moved below ground with their triggers off. `F9` warps to the current stage boss.
   - Include the ally join events: Stage 3 `백승현 코치님`, Stage 5 `임정환 코치님`.
   - Group the actors by a stage naming rule so the active stage toggles visibility, collision (`bBlockComponent`) and encounter/interaction triggers together. Inactive stages must leave no invisible walls or phantom encounters.
2. **Encounters and Bosses**
   - Today `jrpg_field.lua` reads only three fixed encounter actors (`Enemy_Goblin`, `Enemy_Knight`, `Enemy_Boss`).
   - Extend it to drive per-stage encounters from `jrpg_data_enemy.lua` (`ENCOUNTER_DB`).
   - Boss defeat advances `Evo` and plays the evolution reveal.
3. **Game Progression**
   - Title -> Stage 1 -> ... -> Stage 9 -> Final Boss (`수료 심사`) -> Ending, all inside the campus without `OpenLevel()`.
   - Pre-battle checkpoint restore (`Checkpoint.*`).
   - Debug stage jumps (`F6`/`F7`, NumPad, `F9` warp to boss) stay consistent with the active stage group.
4. **Verification**
   - Play Stage 1 through the Ending in PIE.
   - Verify both directions of the debug stage jumps.
   - Pass `Tools/Agent/code-rules-check.ps1`.

### Coordination

- **`고준원` (Role C)**: [STAGE-04](STAGE-04.md) and [STAGE-05](STAGE-05.md) describe the same stage content as separate `.scene` files. Agree together on which content moves into the campus under this task.
  - Owned files: `jrpg_field.lua`, `jrpg_data_enemy.lua`, the shared scene.
- **`박석원` (Role A)**: `jrpg_main.lua` state flow and `jrpg_session.lua` checkpoints.
- **`김종곤` (Role B)**:
  - Evo hooks and `jrpg_evo_*.lua`.
  - Evolution reveal paths: `EvoPath_*` and `EvoReveal_*` actors are not yet placed in the campus.
