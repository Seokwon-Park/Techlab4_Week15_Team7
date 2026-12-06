---
id: BUG-lookdev-stairs
title: Stairs Lose Collision in the Lookdev Campus
status: In Progress
assignee: 황성민
branch: fix/bug-lookdev-stairs
area: STAGE
depends_on: []
created: 2026-12-06
---

# BUG-lookdev-stairs - Stairs Lose Collision in the Lookdev Campus

- From stage 4 the character cannot climb stairs in `JRPG_JungleCampus.scene`.
- `Tools/Stage/fix_lookdev_collision.py` dropped 2,596 collision boxes from `Models/CampusLookdevMerged/*.obj.bodysetup`, including stair treads.
- Done when the lookdev meshes use every original box and the stairs can be climbed.
