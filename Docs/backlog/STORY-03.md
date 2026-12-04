---
id: STORY-03
title: Fix Credits Role Swap, Clean Duplicate Key and Draft Stage/Evolution Story Keys
status: In Progress
assignee: 황성민
branch: feature/story-03
area: STORY
depends_on: []
created: 2026-12-04
---

# STORY-03 - Fix Credits Role Swap, Clean Duplicate Key and Draft Stage/Evolution Story Keys

## Scope & Completion Criteria

Standalone Role D text cleanup and story-key scaffolding ahead of final `STORY-02` polish (unblocked by `Q-01`/`STAGE-05`). References: [StagesAndFlow](../design/StagesAndFlow.md), [Team](../plan/Team.md), [Principles](../workflow/Principles.md).

- Fix swapped member role descriptions for `고준원` and `김종곤` in `TEAM_CREDITS.members` inside `HitoriProject/Content/Scripts/jrpg_text.lua` so credits match [Team](../plan/Team.md) (`김종곤` = Role B evolution/rendering/camera/assets, `고준원` = Role C stages/terrain/enemies/persistence).
- Remove the duplicate `MID_DIALOGUE` key in the `jrpg_text.lua` return table.
- Lock key conventions and draft initial Korean dialogue entries in `STORY` (`evolve_1`..`9`, `stage_1`..`9`, `battle_<bossId>`, `join_seunghyun`, `join_jeonghwan`) so Roles B (`EVO-03`) and C (`STAGE-04`, `STAGE-05`) can wire story triggers immediately.
- Draft the ending graduation ceremony sequence outline (`완성된 세계 카메라 -> 수료식 -> 크레딧`) with beat count and camera framing needs for Role B/C coordination.
- Verify all text strings contain only glyphs present in `HitoriProject/Content/Fonts/Galmuri11.json` and `Pretendard.json` via `Tools/Agent/code-rules-check.ps1`.

Done when `jrpg_text.lua` has accurate team credits, zero duplicate return keys, drafted `STORY` entries for all planned triggers, and zero glyph violations from `code-rules-check.ps1`.
