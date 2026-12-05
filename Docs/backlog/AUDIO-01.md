---
id: AUDIO-01
title: Replace Placeholder Sounds With Final BGM, Combat/UI SFX and Cues
status: In Progress
assignee: 황성민
branch: feature/audio-01
area: AUDIO
depends_on: [EVO-04]
created: 2026-12-04
---

# AUDIO-01 - Replace Placeholder Sounds With Final BGM, Combat/UI SFX and Cues

## Scope & Completion Criteria

From Planning Doc Sections 13, 17.2, 17.3 (Role D, using free-license audio assets delivered by Role B). Rules in [Evolution](../design/Evolution.md).

- Replace temporary audio assets (`Hit.wav`, `AE86_BackfirePop.wav`, `AE86_EngineLoop.wav`, `AE86_TireSkidLoop.wav`, `Dejavu.mp3`, `Footstep_Stone*.flac`) in `jrpg_fx.lua` / `jrpg_util.lua`.
- Hook final free-license/original audio (enabled only at `Evo.Stage >= 3`):
  - BGM: Field, Battle, Boss, Ending.
  - SFX: Attack hit, dodge, parry, judgment (`Perfect`/`Good`/`Miss`), UI click/focus/turn transition.
  - Combat cues: Enemy attack sound telegraph cue, Barbarian `광폭 연타` `0.4s` rhythm beat.
- Verify complete silence across Stages 1-3 prior to Stage 3 Boss defeat, with Boss 3 exception sound strictly allowed.

Done when zero temporary/commercial audio files remain in use and the pre-Audio mute rule holds across every UI and combat event.
