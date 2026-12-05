---
id: EVO-07
title: Field Character Movement Polish (Diagonal Anim, Jump, Walk/Sprint, Cloth)
status: In Progress
assignee: 김종곤
branch: feature/evo-07
area: EVO
depends_on: [EVO-02]
created: 2026-12-05
---

# EVO-07 - Field Character Movement Polish (Diagonal Anim, Jump, Walk/Sprint, Cloth)

## Scope & Completion Criteria

Role B (`Source/` character/cloth/anim bindings, `jrpg_player_anim.lua`, `jrpg_evo_animset.lua`, `Content/FBX/*`). Related: [Evolution](../design/Evolution.md), [Scripts](../codemap/Scripts.md).

- **Diagonal Movement Animations**:
  - Import and wire diagonal locomotion animation assets into the field animation state machine / blend space so 8-way movement transitions smoothly without awkward foot sliding.
- **Jump**:
  - Polish field jump behavior and animations (takeoff, airborne/loop, landing) so jumping feels responsive in 3D field exploration.
- **Walk Default + Shift Sprint**:
  - Set default field locomotion to walking speed/animation and switch to running/sprinting while holding `LeftShift` (or `RightShift`).
- **Cloth Simulation**:
  - Apply cloth simulation to character clothing and hair meshes where supported so movement, sprinting, and jumping produce natural secondary motion.

Done when 8-way diagonal locomotion, jump, default walk + `Shift` sprint, and cloth/hair simulation all work cleanly in PIE without animation snaps or cloth explosions.
