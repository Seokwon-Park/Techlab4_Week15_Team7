---
id: BUG-zfighting-seams
title: Z-Fighting Where Static Meshes With Different Materials Meet
status: In Progress
assignee: 황성민
branch: fix/bug-zfighting-seams
area: BUG
depends_on: []
created: 2026-12-07
---

# BUG-zfighting-seams - Z-Fighting Where Static Meshes With Different Materials Meet

## Scope & Completion Criteria

- In `JRPG_JungleCampus.scene`, surfaces flicker where static meshes with different materials intersect or overlap.
- Find whether the cause is coplanar or overlapping geometry in the generated campus meshes, depth precision (camera near/far planes, depth format), or render-state differences between material passes. Fix it at the cause.
- Done: the reported spots no longer flicker in PIE at the field camera distances, with no new artifacts elsewhere.
