---
id: COMBAT-09
title: Combat Experience Polish and Per-Character AP
status: In Progress
assignee: 김종곤
branch: feature/combat-09
area: COMBAT
depends_on: []
created: 2026-12-06
---

# COMBAT-09 - Combat Experience Polish and Per-Character AP

## Scope & Completion Criteria

Improve overall combat game feel, readability, and resource flow across the turn-based battle loop:

- **Battle Camera Framing**: Adjust battle camera positions and transitions so player actions, enemy attacks, and dodge/parry moments are framed clearly.
- **Hit Feel Enhancement**: Strengthen impact feedback (hitstop, camera shake, reaction timing, and audio-visual punch) on player and enemy hits.
- **Dodge & Parry Visualization**: Make dodge and parry timing windows, telegraphs, and success/fail feedback visually clearer and easier to read in real time.
- **Turn Transition & Enemy Attack Feel**: Improve pacing, anticipation, and experiential cues when turns switch and when enemies wind up and execute attacks.
- **Combat VFX Enhancement**: Upgrade hit, skill, dodge, parry, and enemy attack visual effects.
- **Per-Character AP System**: Refactor AP from a shared party pool to individual per-character AP (including battle state, cost/recovery rules, and HUD bindings).

### Coordination & Verification Notes

- Coordinate with Role A (`박석원`) and Role D (`황성민`) when updating shared combat Lua (`jrpg_battle.lua`, `jrpg_data_party.lua`, `jrpg_session.lua`) or UI/FX scripts (`jrpg_ui.lua`, `jrpg_fx.lua`, `jrpg_present.lua`, `.widget`).
- Preserve the battle clock timing rules (`>= ±24ms` judgment windows, paused in hitstop/timestop) and `Galmuri11.json` glyph rules.
- Update relevant [Docs/design/Combat.md](../design/Combat.md) and [Docs/codemap/](../codemap/Scripts.md) leaves upon completion, and verify in PIE across full battle turns.
