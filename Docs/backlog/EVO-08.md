---
id: EVO-08
title: Expand Enemy Assets, Mob Variety and Skeletal Animations
status: In Progress
assignee: 김종곤
branch: feature/evo-08
area: EVO
depends_on: [EVO-05, STAGE-03]
created: 2026-12-05
---

# EVO-08 - Expand Enemy Assets, Mob Variety and Skeletal Animations

## Scope & Completion Criteria

Expand enemy 3D model variety and skeletal animation coverage for Stages 4-9 + Final Boss in `HitoriProject/Content/FBX/` and `HitoriProject/Content/Scripts/jrpg_evo_enemy.lua`. Related: [Evolution](../design/Evolution.md), [Scripts](../codemap/Scripts.md), [UIAndAssets](../codemap/UIAndAssets.md).

- Add new mob skeletal/static models so Stage 4-9 mobs (`s4_mob_echo` .. `s9_mob_elem`) have distinct silhouettes beyond the current 3 shared mobs (`Mob_Rat`, `Mob_Spider`, `Mob_Enemy01`).
- Rig and import missing skeletal animation clips (`Idle`, `Attack`, optional `Skill` / `Hit`) for existing animated-era bosses (`Boss_Slasher`, `Boss_Lion`, `Boss_Dragon`, `Boss_Final`, optionally dedicated `Boss_Shadow` replacing resized `Mob_Spider`) and mobs (`Mob_Rat`, `Mob_Enemy01`, and newly added mobs).
- Register new models, textures, facing `Yaw`, target `Size`, and `Clips` entries in `HitoriProject/Content/Scripts/jrpg_evo_enemy.lua` (`Enemy.Models`, `Enemy.BossModels`, `Enemy.MobModels`), and optionally map specific mob IDs to matching models.
- Record external asset licenses/attributions in `HitoriProject/Content/Evo/CREDITS.md`.

Done when new/rigged enemy models and animations play cleanly in Stage 5+ (`Evo.Stage >= 5`) inside PIE (`evotest.scene` / `Test_B_EnemyDB.scene`) with correct `+X` facing, scale, and fallback behavior, and `Tools/Agent/code-rules-check.ps1` passes.
