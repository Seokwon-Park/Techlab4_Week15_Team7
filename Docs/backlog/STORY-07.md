---
id: STORY-07
title: Remove Instructor NPC and Tutorial Battle Text
status: In Progress
assignee: 황성민
branch: feature/story-07
area: STORY
depends_on: []
created: 2026-12-07
---

# STORY-07 - Remove Instructor NPC and Tutorial Battle Text

## Scope & Completion Criteria

- `JRPG_JungleCampus.scene` no longer has the instructor NPC (`NPC_Instructor`), the party NPCs or the tutorial battle. Text and UI still point players to them:
  - the new-game field toast in `jrpg_field.lua`;
  - the first HUD objective in `jrpg_ui.lua` (it waits for `Run.tutorialDone`, which never becomes true);
  - the NPC dialogue tables in `jrpg_text.lua`.
- Replace that text with guidance that fits the campus flow. Controls are taught by the first-encounter one-line tips (`TUTORIAL_LINES`) and the `F1` help.
- Remove the dead NPC dialogue and its field interactions. `jrpg_field.lua` is Role C; the user asked for this change.
- Done: no player-facing string mentions the instructor, NPC talk or a tutorial battle, and `code-rules-check.ps1` passes.
