---
id: STORY-05
title: Story Narrative and Dialogue Improvement
status: In Progress
assignee: 황성민
branch: feature/story-05
area: STORY
depends_on: []
created: 2026-12-07
---

# STORY-05 - Story Narrative and Dialogue Improvement

## Scope & Completion Criteria

Review and improve overall story narrative, dialogue quality, and pacing across the game. Rules in [StagesAndFlow](../design/StagesAndFlow.md).

- Audit and refine story beats, character voices, and dialogue flow across opening, mid-game, stage progression, and ending scenes in `HitoriProject/Content/Scripts/jrpg_text.lua`.
- Align narrative cues with the 9-stage engine evolution theme and ensure smooth transitions between story beats and gameplay.
- Coordinate with `STORY-02` and `STORY-04` to avoid duplicate text tables or conflicting dialogue edits.
- Verify all updated UI/story strings render cleanly with zero missing glyphs in `HitoriProject/Content/Fonts/Galmuri11.json`.

Done when the revised story and dialogue flow cleanly end-to-end across all scenes and `code-rules-check.ps1` reports 0 glyph violations.
