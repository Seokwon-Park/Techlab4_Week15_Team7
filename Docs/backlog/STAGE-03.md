---
id: STAGE-03
title: Enemy Database - 9 Mobs, 9 Feature Bosses and Final Boss Design
status: In Progress
assignee: 김종곤
branch: feature/stage-03
area: STAGE
depends_on: [COMBAT-05]
created: 2026-12-04
---

# STAGE-03 - Enemy Database - 9 Mobs, 9 Feature Bosses and Final Boss Design

## Scope & Completion Criteria

From Planning Doc Sections 4, 7, 17.3, 19 and Contract #4 (Role C). Rules in [Combat](../design/Combat.md) and [Evolution](../design/Evolution.md).

- Populate `HitoriProject/Content/Scripts/jrpg_data_enemy.lua` using Role A's finalized hit-timeline schema:
  - 9 mob types (`HP 130-300`, `DMG 14-30`, `SPD 8-14`, ~`+10%`/stage).
  - 9 feature bosses (`HP 450-800`, `DMG 30-45`, `SPD 10-14`, each showcasing its exception feature and unlocking Feature N; e.g. Stage 2 Boss horizontal 2-hit forcing parry in 2D).
  - 1 Final Boss (`수료 심사`, `HP 1000-1300`, `DMG 40-55`, `SPD 12`) — finalize detailed phase & multi-gimmick design.
- Remove legacy prototype enemies (`tutorial` referencing `리나·브람`, `goblin`, `knight`, `boss` `심연의 군주`) and deprecated `gold` reward fields from `jrpg_data_enemy.lua`.
- Attach first-encounter tutorial keys (`Tutorial.Seen.<ID>`) to the first enemy introducing each new mechanic.

Done when all 19 enemy definitions load cleanly in Lua and play through Role A's pattern executor without invalid timings (`>= 0.5s` warning, `>= 0.35s` gap).
