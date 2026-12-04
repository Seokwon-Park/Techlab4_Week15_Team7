---
id: AUDIO-02
title: Audio Spec Sheet, Boss 3 Exception Key Separation and Scene BGM Actor Guide
status: In Progress
assignee: 황성민
branch: feature/audio-02
area: AUDIO
depends_on: []
created: 2026-12-04
---

# AUDIO-02 - Audio Spec Sheet, Boss 3 Exception Key Separation and Scene BGM Actor Guide

## Scope & Completion Criteria

Standalone audio preparation for Role D ahead of `AUDIO-01` final asset swap so Roles B (`EVO-04`) and C (`STAGE-02`) share one consistent audio convention. References: [Evolution](../design/Evolution.md), [Team](../plan/Team.md).

- Finalize the complete BGM (4 tracks: `field`, `battle`, `boss`, `ending`) and SFX cue specification table (UI clicks/focus/back, turn transition, hits, dodge/parry, judgment grades, attack telegraph cue, Barbarian rhythm beat, evolution unlock, and Boss 3 exception cues) and align free-license sourcing boundaries with Role B (`EVO-04`).
- Separate Boss 3 exception sound keys and file paths from shared SFX entries in `HitoriProject/Content/Scripts/jrpg_fx.lua` so path-based `SetSoundAllowed` never leaks audio to regular UI/combat SFX during Stages 1-3 silence.
- Document the required scene BGM actor naming and `AudioComponent` setup convention (`BGM_Field`, `BGM_Battle`, `BGM_Boss`, `BGM_Ending`, auto-play disabled) so Role C can embed them into the reusable stage scene template (`STAGE-02`).

Done when the audio cue spec and Boss 3 path-separation rules are implemented in `jrpg_fx.lua` and documented for Roles B and C with zero pre-Audio mute leaks.
