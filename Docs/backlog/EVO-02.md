---
id: EVO-02
title: Pre-Animation Tween Actions and 2D/3D Battle Camera Modes
status: Waiting
assignee: 고준원
branch:
area: EVO
depends_on: []
created: 2026-12-04
---

# EVO-02 - Pre-Animation Tween Actions and 2D/3D Battle Camera Modes

## Scope & Completion Criteria

From Planning Doc Sections 3.3, 5.11, 17.3 and Contract #9 (Role B). Rules in [Evolution](../design/Evolution.md).

- Complete `jrpg_action.lua` pre-animation tween behaviors for Stages 1-5:
  - Attack (lunge & return), Hit (shake + flash), Dodge (slide to adjacent cell), Jump (translate +Z), Crouch (squash Z scale), KO (tip over & turn gray).
  - Automatically route to prototype skeletal `jrpg_battle_actor.lua` state machine once Stage 5 (Skeletal + Animation) is unlocked.
- Implement battle camera modes:
  - 2D Stages (1-2): Orthographic top-down view of the entire arena (enemies top, allies bottom).
  - 3D Stages (3+): Perspective camera behind and slightly above allies; subtle zoom toward target during enemy attack.
  - First battle right after 3D unlock: smooth camera drop from top-down to behind-ally perspective showcasing the vertical axis (jump/crouch tutorial).

Done when all 6 action verbs read clearly in both primitive/T-pose and animated stages and battle cameras transition smoothly across 2D and 3D stages.
