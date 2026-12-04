---
id: COMBAT-08
title: Combat Balance Config Lock, Hero Join Hook and Judgment Window Debug Overlay
status: Waiting
assignee: 박석원
branch:
area: COMBAT
depends_on: [COMBAT-05]
created: 2026-12-04
---

# COMBAT-08 - Combat Balance Config Lock, Hero Join Hook and Judgment Window Debug Overlay

## Scope & Completion Criteria

Follow-up after `feat/battle-core-step3-4` (`19f4c6a`); open items listed in [JRPG_Contract](../JRPG_Contract.md) Sections 1.5, 5 and Planning Doc Sections 10, 14 (Role A).

- Lock undecided combat tuning values in `jrpg_data_party.lua` (`JUDGE_CONFIG`) and `jrpg_battle_judge.lua` (`DEFAULT_CONFIG`): multi-hit window cap vs `350ms` gap, late-hit commit timing, party-wide parry AP, multi-hit KO interruption, skill Perfect AP, Paladin single-target multiplier, Mage AP/range, taunt duration.
- Keep `JUDGE_CONFIG` hitstop/timestop durations synchronized with `jrpg_fx.lua` (Role D).
- Hook `Present.OnHeroJoined` when Priest (after Stage 3) and Paladin (after Stage 5) join.
- Add debug judgment-window visualization toggle alongside existing `Battle.DebugForceWin()`.

Done when all `DEFAULT_CONFIG` edge cases are locked after playtesting, hero join presentation triggers cleanly, and debug judgment overlay works.
