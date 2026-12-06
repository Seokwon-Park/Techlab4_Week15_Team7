---
id: BUG-stairs-step-up
title: Characters Cannot Climb Stairs (Blocked at the First Step)
status: In Progress
assignee: 황성민
branch: fix/bug-stairs-step-up
area: BUG
depends_on: []
created: 2026-12-07
---

# BUG-stairs-step-up - Characters Cannot Climb Stairs (Blocked at the First Step)

## Scope & Completion Criteria

`Source/Runtime/Components/CharacterMovementComponent.cpp` (Role B, 김종곤; fixed at the user's request, so B should review before merge).

- Repro: `JRPG_JungleCampus.scene` PIE, new game. Walking into almost any stair stops the character at the first step. Reported by the user after [BUG-lookdev-stairs](../history/BUG/BUG-lookdev-stairs.md) restored the stair collision boxes.
- Suspected cause: PhysX capsule sweeps report the contact normal, not the surface normal. On a stair's front edge the normal leans toward the capsule (Z about 0.6), below the walkable limit (0.71). The down sweep in `StepUp` lands on that edge, sees an unwalkable floor and reverts. The revert also projects the velocity away, so later frames retry with almost no forward motion.
- Fix: for floor checks (step-up landing, `FindFloor`, falling landing), when the sweep normal is not walkable, read the real surface normal with a short raycast next to the contact point, as UE does with its opposing-face normal.
- Done: the character walks up and down campus stairs without stopping. Walls and steep slopes still block.
