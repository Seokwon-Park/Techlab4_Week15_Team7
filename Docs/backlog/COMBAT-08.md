---
id: COMBAT-08
title: Combat Balance Config Lock, Hitstop Sync and Hero Join Hook
status: In Progress
assignee: 박석원
branch: feature/combat-08
area: COMBAT
depends_on: [COMBAT-05]
created: 2026-12-04
---

# COMBAT-08 - Combat Balance Config Lock, Hitstop Sync and Hero Join Hook

## Scope & Completion Criteria

Follow-up after `feat/battle-core-step3-4` (`19f4c6a`); open items listed in [JRPG_Contract](../JRPG_Contract.md) Sections 1.5, 5 and Planning Doc Section 10 (Role A). Note: `Battle.DebugForceWin()` and `Battle.ToggleDebugJudgeWindow()` are already completed in `COMBAT-02`.

- Wire `jrpg_battle.lua` combat actions (attack, hit, dodge, jump, crouch, recenter, KO, revive) to Role B's `jrpg_action.lua` (`Action.PlayAction`, Contract #9) so pre-animation tweens and skeletal animations swap automatically by evolution stage.
- Lock undecided combat tuning values in `jrpg_data_party.lua` (`JUDGE_CONFIG`) and `jrpg_battle_judge.lua` (`DEFAULT_CONFIG`): multi-hit window cap vs `350ms` gap, late-hit commit timing, party-wide parry AP, multi-hit KO interruption, skill Perfect AP, Paladin single-target multiplier, Mage AP/range, taunt duration.
- Keep `JUDGE_CONFIG` hitstop/timestop durations (`dodgeTimestopMs`, `parryTimestopMs`, `perfectHitstopMs`, `goodHitstopMs`) synchronized with `jrpg_fx.lua` (Role D).
- Hook `Present.OnHeroJoined` when Priest (after Stage 3) and Paladin (after Stage 5) join the roster.

Done when `Action.PlayAction` is wired for combat actions, all `DEFAULT_CONFIG` edge cases are locked after playtesting, hitstop timings stay aligned with `jrpg_fx.lua`, and hero join presentation triggers cleanly.
