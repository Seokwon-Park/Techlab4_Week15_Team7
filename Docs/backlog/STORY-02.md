---
id: STORY-02
title: Dialogue Polish, Ending Graduation Ceremony and Text Cleanup
status: In Progress
assignee: 황성민
branch: feature/story-02
area: STORY
depends_on: [Q-01, STAGE-05]
created: 2026-12-04
---

# STORY-02 - Dialogue Polish, Ending Graduation Ceremony and Text Cleanup

## Scope & Completion Criteria

From Planning Doc Sections 1, 12, 19 (Role D). Rules in [StagesAndFlow](../design/StagesAndFlow.md).

- Polish final Korean lines for the three story scenes (Opening trapped in Week 1 engine, Mid-game evolution check-in, Ending graduation) in `HitoriProject/Content/Scripts/jrpg_text.lua`, incorporating final game title (`Q-01`) and KRAFTON Jungle props (`정글 시그니처 음료`, `군고구마라떼`).
- Wire the Ending graduation ceremony beat between the completed-world panorama camera and Staff Roll (`완성된 세계 카메라 -> 수료식 -> 크레딧`).
- Remove duplicate `MID_DIALOGUE` key in `jrpg_text.lua` return table and verify zero missing glyphs in `Galmuri11.json` and `Pretendard.json`.

Done when all three story scenes play end-to-end with `Tab` skip support, final title/credits match `Q-01`/`Q-02`, and `code-rules-check.ps1` reports 0 glyph violations.
