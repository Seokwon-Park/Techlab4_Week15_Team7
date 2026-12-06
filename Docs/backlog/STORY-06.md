---
id: STORY-06
title: Coach Story Framing and Dialogue Content Polish
status: In Progress
assignee: 황성민
branch: feature/story-06
area: STORY
depends_on: []
created: 2026-12-07
---

# STORY-06 - Coach Story Framing and Dialogue Content Polish

## Scope & Completion Criteria

`HitoriProject/Content/Scripts/jrpg_text.lua` (Role D).

- The `STORY-05` lines treat the coaches as lost and later found (unreachable at Stage 3, frozen at Stage 5). This conflicts with the opening, where Team 7 and both coaches are trapped together. The user found the content awkward.
- The battle join timing stays as designed: Priest after the Stage 3 boss, Paladin after the Stage 5 boss.
- Rewrite so the coaches travel with the team from the start but cannot fight until a feature returns:
  - the Priest's prayers do not reach anyone without sound;
  - the Paladin freezes when the static meshes appear and moves again when animation returns.
- Also fix lines that do not match the screen, such as an unverified vending machine logo and the wrong location in the Stage 7 banner.
- Done: `stage_*`, `evolve_*`, `join_*` and `MID_DIALOGUE` read consistently with the opening, and `code-rules-check.ps1` reports 0 missing glyphs.
