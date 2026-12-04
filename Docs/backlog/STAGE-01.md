---
id: STAGE-01
title: Cross-Stage Persistence and Pre-Battle Snapshot Checkpoints
status: In Progress
assignee: 고준원
branch: feature/stage-01
area: STAGE
depends_on: []
created: 2026-12-04
---

# STAGE-01 - Cross-Stage Persistence and Pre-Battle Snapshot Checkpoints

## Scope & Completion Criteria

From Planning Doc Sections 9, 17.2, 17.3 and Contract #3 (Role C). Rules in [StagesAndFlow](../design/StagesAndFlow.md).

- Finalize and implement `SetGameValue` / `GetGameValue` persistence keys across stage level loads (`OpenLevel`):
  - `Evo.Stage`, `Field.Level`, `Field.Return`, `Party.Joined.<class>`, `Party.Active`, `Party.HP.<class>`, `Enemy.Defeated.<ID>`, `Battle.Encounter`, `Tutorial.Seen.<ID>`, `Score.*`, `Checkpoint.*` (plus `Checkpoint.Valid` for Title Continue).
- Implement automatic pre-battle snapshot checkpoint: copy all persistence keys into `Checkpoint.*` right before battle starts; restore snapshot on GameOver Retry or Title Continue (`이어하기`). Revert battle score on retry, keeping total elapsed time continuous.
- Re-apply `Evo.Stage` automatically whenever a stage level loads; fully heal all 6 heroes upon Boss defeat (evolution).

Done when stage transitions preserve all run state, retrying a battle restores exact pre-battle HP/score/defeated flags, and Title Continue works until app exit.
