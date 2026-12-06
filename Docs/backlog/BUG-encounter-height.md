---
id: BUG-encounter-height
title: Field Encounters Trigger Across Different Heights
status: In Progress
assignee: 황성민
branch: fix/bug-encounter-height
area: STAGE
depends_on: []
created: 2026-12-06
---

# BUG-encounter-height - Field Encounters Trigger Across Different Heights

- Field encounters and the field strike wave in `jrpg_field.lua` use 2D (XY) distance only, so an enemy on another floor or on the ground below a roof starts a battle.
- Done when encounters need the player and the enemy at about the same height.
