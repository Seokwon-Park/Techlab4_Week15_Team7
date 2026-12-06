---
id: BUG-field-enemy-look
title: Field Enemies Look Different from the Battle Arena
status: In Progress
assignee: 황성민
branch: fix/bug-field-enemy-look
area: STAGE
depends_on: []
created: 2026-12-06
---

# BUG-field-enemy-look - Field Enemies Look Different from the Battle Arena

- Field `Enc_` enemies in `JRPG_JungleCampus.scene` show the basic shapes while the same enemy in the battle arena shows its model (boss exceptions), and rigged models cannot be applied to the empty `Enc_` actors.
- Done when a field enemy looks the same as in the arena at every evolution stage.
