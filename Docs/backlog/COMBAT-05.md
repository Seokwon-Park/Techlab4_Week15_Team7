---
id: COMBAT-05
title: Evolution Combat Telegraph Gimmicks, Tutorial Hook and Boss Unlock Wiring
status: In Progress
assignee: 박석원
branch: feature/combat-05
area: COMBAT
depends_on: []
created: 2026-12-04
---

# COMBAT-05 - Evolution Combat Telegraph Gimmicks, Tutorial Hook and Boss Unlock Wiring

## Scope & Completion Criteria

Follow-up after `feat/battle-core-step3-4` (`19f4c6a`); open items listed in [JRPG_Contract](../JRPG_Contract.md) Sections 1.6, 2.3 and Planning Doc Section 3.4 (Role A, with B for visuals).

- Wire `Battle.Ended` `unlockEvo` to Role B's `Evo.Advance()` / evolution director upon Boss victory (currently unhooked per `JRPG_Contract.md` §1.6).
- Wire enemy `bossException` to `Evo.SetAlwaysOn` when spawning a stage boss (currently combat-rule-only per §1.6).
- Wire encounter `tutorialId` (`ENCOUNTER_DB`) to trigger first-encounter one-line tutorial popups once (`Tutorial.Seen.<ID>`, currently unread per §2.3).
- Verify and polish evolution telegraph gimmicks (feint animations, dazzle flash, shadow drop cue, elemental fire/electric rules) with Role B/C content.

Done when defeating Boss N triggers evolution progression, boss exceptions apply visually, and first-encounter tutorials display once per mechanic.
