---
id: BUG-boss-warp-floor
title: F9 Boss Warp Drops the Player Off Indoor Floors
status: In Progress
assignee: 황성민
branch: fix/bug-boss-warp-floor
area: BUG
depends_on: []
created: 2026-12-07
---

# BUG-boss-warp-floor - F9 Boss Warp Drops the Player Off Indoor Floors

## Scope & Completion Criteria

`HitoriProject/Content/Scripts/jrpg_field.lua` (Role C, 고준원; fixed at the user's request, so C should review before merge).

- Repro: `JRPG_JungleCampus.scene` PIE, new game, `PageUp` x5 (stage 6), `F9`. The player falls into the void instead of landing next to `Enc_s6_boss` (B1 cafeteria, Z -5.15). At stage 8, `F9` drops the player to the ground floor below `Enc_s8_*` (3F, Z 7.1).
- Cause: `M.WarpToBoss` always places the player `radius + 1.5` m in -X of the boss. For the B1 and 3F bosses that point lies outside the building slab, so there is no floor.
- Fix: probe candidate directions around the boss with `PhysicsRaycast` and use the first one with floor at the boss height.
- Done: stage 6 and 8 `F9` land on the boss floor; other stages still warp next to their boss.
