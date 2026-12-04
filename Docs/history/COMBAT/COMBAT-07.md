# COMBAT-07 | 2026-12-04 | Combat - Mage Casting, Paladin Buff, Priest Heal & Swap Rules

> Purpose: Completion log for `feat/battle-core-step3-4` (`19f4c6a`). | Parent: [history/README](../README.md) | Related: [Combat](../../design/Combat.md), [JRPG_Contract](../../JRPG_Contract.md)

### 2026-12-04: COMBAT-07 - Mage, Paladin, Priest & Swap Reworks

- Owner: `박석원` (Role A). Merged to `main` via `19f4c6a` (`84a38de`, `6e4be8d`, `ab15c7e`).
- Implemented Mage 10-key `W/A/S/D` sequence casting (`UI.RefreshMageSequence`), Paladin evolution-stacking `강화` buff, Priest no-revive `상점 제출하세요` heal, and updated party swap/KO/buff persistence rules (`Battle.BuffChanged`).
- Connected combat events to `jrpg_present.lua` via `jrpg_battle_present.lua` and evolution feature queries via `S.GetEvoStage()` / `S.HasEvoFeature()`.
