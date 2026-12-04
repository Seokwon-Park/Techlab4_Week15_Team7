---
id: AUDIO-03
title: Original Synthesized Standard SFX Pack (20 Cues) and jrpg_fx Wiring
status: In Progress
assignee: 황성민
branch: feature/audio-03
area: AUDIO
depends_on: [AUDIO-02]
created: 2026-12-04
---

# AUDIO-03 - Original Synthesized Standard SFX Pack (20 Cues) and jrpg_fx Wiring

## Scope & Completion Criteria

Generate 20 original synthesized WAV sound effects matching [Audio.md](../design/Audio.md) Section 3.1 under `HitoriProject/Content/Sounds/SFX/` and wire them into `HitoriProject/Content/Scripts/jrpg_fx.lua` so all standard UI, combat, judgment, rhythm, feedback, buff/heal, and evolution SFX stop relying on shared prototype placeholders (`Footstep_Stone*.flac`, `AE86_BackfirePop.wav`, `Hit.wav`).

- Produce 20 distinct, clean, original 44.1kHz 16-bit mono WAV files (`SFX_UI_Click`, `SFX_UI_Focus`, `SFX_UI_Back`, `SFX_TurnChange`, `SFX_Hit`, `SFX_HitHeavy`, `SFX_Dodge`, `SFX_Parry`, `SFX_JudgePerfect`, `SFX_JudgeGood`, `SFX_JudgeMiss`, `SFX_AttackCue`, `SFX_RhythmBeat`, `SFX_Evolve`, `SFX_InputLocked`, `SFX_InputBlocked2D`, `SFX_BuffApply`, `SFX_BuffExpire`, `SFX_Heal`, `SFX_HiddenPath`) under `HitoriProject/Content/Sounds/SFX/`.
- Update `FX.SFX` in `HitoriProject/Content/Scripts/jrpg_fx.lua` to map every standard key to its dedicated `Content/Sounds/SFX/SFX_*.wav` path while preserving Boss 3 path isolation (`Content/Sounds/Boss3/`).
- Update [Audio.md](../design/Audio.md) Section 3.1 status so `AUDIO-01` only needs final BGM 4-track integration and prototype file cleanup.

Done when all 20 WAVs exist, `jrpg_fx.lua` maps every key to its dedicated file with zero shared paths against `Boss3/`, and `Tools/Agent/code-rules-check.ps1` passes with zero violations.
