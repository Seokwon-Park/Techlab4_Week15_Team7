---
id: STORY-04
title: Game Intro Opening Cutscene and Dialogue Sequence
status: Waiting
assignee: Unassigned
branch:
area: STORY
depends_on: []
created: 2026-12-05
---

# STORY-04 - Game Intro Opening Cutscene and Dialogue Sequence

## Scope & Completion Criteria

Implement the game intro opening cutscene and dialogue sequence played when starting a New Game before entering Stage 1 gameplay. Rules in [StagesAndFlow](../design/StagesAndFlow.md).

- Build the New Game opening cutscene sequence (coroutine-driven pacing/camera staging, portrait and dialogue presentation, and audio cues) connecting Title New Game to Stage 1 field start.
- Hook into the data-driven opening dialogue entries in `HitoriProject/Content/Scripts/jrpg_text.lua` (`STORY`) without duplicating text tables.
- Support clean transition into Stage 1 field control upon completion (and skip support), keeping the main loop (`Title -> Intro -> Field -> Battle -> Evolution -> Return -> Next Stage`) intact.
- Coordinate file edits across Role A (`jrpg_main.lua`), Role B (camera/cutscene bindings), and Role D (`jrpg_ui.lua`, `jrpg_text.lua`, `JRPG_*.widget`) as needed.

Done when selecting New Game plays the opening intro cutscene and dialogue end-to-end and transitions cleanly into Stage 1 control, with `code-rules-check.ps1` passing (0 missing `Galmuri11.json` glyphs).
