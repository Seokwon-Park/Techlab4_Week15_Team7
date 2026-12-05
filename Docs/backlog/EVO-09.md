---
id: EVO-09
title: Portable Battle Arena Scene & Evolution 1-9 Showcase Props
status: In Progress
assignee: 김종곤
branch: feature/evo-09
area: EVO
depends_on: [EVO-08]
created: 2026-12-05
---

# EVO-09 - Portable Battle Arena Scene & Evolution 1-9 Showcase Props

## Scope & Completion Criteria

Build a reusable, high-portability battle arena (`HitoriProject/Content/FBX/Arena/` + `jrpg_evo_arena.lua` / `Test_B_BattleArena.scene`) using curated assets from `FANTASTIC_-_Dungeon_Pack`, designed so that visual upgrades across Evolution Stages 1 to 9 read unmistakably in a single battle space and can be dropped cleanly into Role C (`고준원`)'s field scenes. Related: [Evolution](../design/Evolution.md), [Scripts](../codemap/Scripts.md), [StagesAndFlow](../design/StagesAndFlow.md).

- Import a focused subset of modular dungeon architecture and props (stone floor tiles, walls/archways, pillars, braziers/torches, banners, altar/throne backdrop, rubble/vegetation) with BaseColor + Normal textures into `HitoriProject/Content/FBX/Arena/`.
- Design the battle arena around a single portable origin/anchor (matching `jrpg_battle.lua` battle formation coordinates or an optional scene anchor) so Role C can drop the battle arena into any field scene without manually re-laying dozens of actors.
- Stage-by-stage visual clarity across Evolution 1-9:
  - Stage 1 (Texture): Bold stone brick/carpet/banner albedo patterns contrast sharply against Stage 0 flat-color shapes.
  - Stage 2 (3D): Multi-layered depth (foreground pillars, raised altar/stairs, archway depth) reads dramatically when shifting from top-down 2D to 3D perspective.
  - Stage 4 (Static Mesh): Geometric blockout (`_Shape`) swaps to detailed stone columns, arches, braziers, and props.
  - Stage 6 (Lighting + Normal Map): Point/spot lights on braziers/torches (`EvoLamp_*`) + stone/metal normal maps turn the flat unlit hall into a dramatic lit dungeon arena.
  - Stage 7 (Shadows): Tall columns, railings, banners, and angled directional/torch shadows cast crisp ground shadows across the battle floor.
  - Stage 8 (Particles): Brazier fire flames, floating dust motes/embers, and ambient dungeon mist/glow activate automatically via `jrpg_evo_particle.lua`.
  - Stage 9 (Terrain): Flat arena perimeter (`_Flat`) swaps to raised uneven rocky/ruined terrain (`_Terrain`) framing the battle stage.
- Record asset license/credits in `HitoriProject/Content/Evo/CREDITS.md`.

Done when the portable battle arena showcases all Evolution 1-9 transitions cleanly in PIE (`Test_B_BattleArena.scene` and drop-in test), `Tools/Agent/code-rules-check.ps1` passes, and Role C integration steps are documented.
