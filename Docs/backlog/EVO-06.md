---
id: EVO-06
title: Effect Timing, Visual Polish, and Placement Visibility
status: In Progress
assignee: 김종곤
branch: feature/evo-06
area: EVO
depends_on: [EVO-04]
created: 2026-12-05
---

# EVO-06 - Effect Timing, Visual Polish, and Placement Visibility

## Scope & Completion Criteria

Role B (`jrpg_evo_vfx.lua`, `jrpg_evo_battlevfx.lua`, `Content/Evo/Effects/*`). Related: [Evolution](../design/Evolution.md), [Scripts](../codemap/Scripts.md).

- **Timing & Visual Polish**:
  - Refine trigger timing, duration, scale, and fade curves across combat, skill, elemental, parry, dodge, heal, taunt, and evolution particle effects so they sync naturally with animations and hit impacts.
- **Placement & Visibility**:
  - Adjust local forward/right/height offsets, bone attachments, and camera-relative framing so every effect spawns at the intended visual location and reads clearly during both 2D and 3D combat and field play.

Done when all combat and evolution VFX read cleanly at the right positions and timings in PIE without clipping, lingering, or missing cues.
