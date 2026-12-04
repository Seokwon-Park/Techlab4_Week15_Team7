---
id: EVO-02
title: 2D and 3D Battle Camera Modes and Post-3D First-Battle Transition
status: In Progress
assignee: 김종곤
branch: feature/evo-02
area: EVO
depends_on: []
created: 2026-12-04
---

# EVO-02 - 2D and 3D Battle Camera Modes and Post-3D First-Battle Transition

## Scope & Completion Criteria

From Planning Doc Sections 5.11, 17.3 (Role B). Rules in [Evolution](../design/Evolution.md). Note: Pre-animation tween actions (`jrpg_action.lua`) are already implemented in `EVO-01`; battle call-site wiring is tracked under `COMBAT-05`.

- Implement 2D Stage (1-2) battle camera framing via `jrpg_evo_view.lua` (`View.SetFocus(arenaCenter, allyToEnemyYaw, arenaWidth)`): orthographic top-down view showing the entire arena (enemies top, allies bottom).
- Preserve 3D Stage (3+) perspective battle camera behind and slightly above allies, adding subtle zoom toward the targeted hero during enemy attacks.
- Implement the first-battle-after-3D transition: camera smoothly drops from top-down ortho to behind-ally perspective to highlight the newly unlocked vertical axis (jump/crouch tutorial).
- Verify `jrpg_action.lua` home-pose updates (`Action.SetHome`) across battle entry, swaps, and multi-enemy arena placement with Role A.

Done when battle cameras frame both 2D and 3D arenas cleanly and the post-3D first-battle transition plays smoothly without clipping.
