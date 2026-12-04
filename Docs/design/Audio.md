# Audio Specification, Boss 3 Exception Isolation & Scene BGM Actor Guide

> Purpose: Confirmed BGM/SFX cue specification, free-license sourcing boundaries, Boss 3 path-separation rules, and scene BGM actor setup convention for Roles B (`EVO-04`), C (`STAGE-02`), and D (`AUDIO-01`). | Parent: [design/README](README.md) | Related: [Evolution](Evolution.md), [Team](../plan/Team.md), [JRPG_Contract](../JRPG_Contract.md)

## 1. Audio Gate & Free-License Sourcing Boundaries

- **Pre-Audio Silence (`Evo.Stage < 3`)**: `jrpg_evo_audio.lua` (Role B) mutes all world sound (`PlaySound2D` and `AudioComponent:PlayAudio()`) via `SetAudioGate(0)`. BGM and SFX still trigger normally in Lua so audio fades in smoothly (`Audio.FadeTime = 1.0s`) the moment Stage 3 Boss (`공명의 수호자`) is defeated.
- **License Rules (Aligned with Role B `EVO-04`)**:
  - Allowed: `CC0` / Public Domain, `CC-BY 4.0` (with attribution in `jrpg_text.lua` `STAFF_ROLL_PAGES`), or original procedural/synthesized WAVs.
  - Forbidden: Commercial game rips, copyrighted anime/Eurobeat tracks, or unverified third-party audio. Prototype file `HitoriProject/Content/Sounds/Dejavu.mp3` is excluded from final shipping builds and will be replaced during `AUDIO-01`.
- **Ownership Boundary**:
  - Role D (`황성민`): Maintains `jrpg_fx.lua` cue tables (`FX.BGM`, `FX.SFX`, `FX.BOSS3_KEYS`), final BGM/SFX file swap (`AUDIO-01`), and `STAFF_ROLL_PAGES` license credits.
  - Role B (`김종곤`): Maintains `jrpg_evo_audio.lua` (`SetAudioGate`, `SetSoundAllowed`) and coordinates free-license pack boundaries (`EVO-04`).
  - Role C (`고준원`): Places the 4 named BGM actors in the reusable stage scene template (`STAGE-02`) and invokes `FX.AllowDefaultBoss3Sounds()` / `FX.ClearBoss3Sounds()` in Stage 3.

## 2. BGM Specification (4 Tracks)

| `FX.BGM` Key | Scene Actor Name | Target Asset Path (`AUDIO-01`) | Loop | Target Mood / Tempo | Trigger Call |
|---|---|---|---|---|---|
| `field` | `BGM_Field` | `Content/Sounds/BGM/BGM_Field.ogg` | Yes | Calm exploratory synth/piano, 95-108 BPM | `Present.OnFieldEnter()` / `Present.OnBattleEnd()` |
| `battle` | `BGM_Battle` | `Content/Sounds/BGM/BGM_Battle.ogg` | Yes | Energetic turn-based rhythm groove, 124-136 BPM | `Present.OnBattleStart({ isBoss = false })` |
| `boss` | `BGM_Boss` | `Content/Sounds/BGM/BGM_Boss.ogg` | Yes | High-tension orchestral/electronic boss theme, 140-152 BPM | `Present.OnBattleStart({ isBoss = true })` |
| `ending` | `BGM_Ending` | `Content/Sounds/BGM/BGM_Ending.ogg` | Yes | Uplifting graduation/credits theme, 100-112 BPM | `Present.OnEnding()` |

## 3. SFX Cue Specification (`FX.SFX` in `jrpg_fx.lua`)

### 3.1 Standard SFX (Muted when `Evo.Stage < 3`)

| Key | Category | Default Vol / Pitch | Current Placeholder Path | Target Asset Path (`AUDIO-01`) | Primary Caller |
|---|---|---|---|---|---|
| `ui_click` | UI | `0.35 / 1.35` | `Footstep_StoneL.flac` | `Content/Sounds/SFX/SFX_UI_Click.wav` | `jrpg_ui.lua` / `jrpg_main.lua` |
| `ui_focus` | UI | `0.25 / 1.60` | `Footstep_StoneL.flac` | `Content/Sounds/SFX/SFX_UI_Focus.wav` | `jrpg_ui.lua` / `jrpg_main.lua` |
| `ui_back` | UI | `0.35 / 0.90` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_UI_Back.wav` | `jrpg_ui.lua` / `jrpg_main.lua` |
| `turn_change` | Battle Flow | `0.40 / 1.20` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_TurnChange.wav` | `Present.OnTurnOrderChanged` |
| `hit` | Combat | `0.70 / 1.00` | `Hit.wav` | `Content/Sounds/SFX/SFX_Hit.wav` | `FX.OnAttackJudge` (`GOOD`) / `Present.OnDefenseJudge` (`HIT`) |
| `hit_heavy` | Combat | `0.80 / 1.10` | `AE86_BackfirePop.wav` | `Content/Sounds/SFX/SFX_HitHeavy.wav` | `FX.OnAttackJudge` (`PERFECT`) |
| `dodge` | Defense | `0.50 / 1.80` | `Footstep_StoneL.flac` | `Content/Sounds/SFX/SFX_Dodge.wav` | `FX.OnDefenseJudge` (`DODGE`) |
| `parry` | Defense | `0.75 / 1.50` | `AE86_BackfirePop.wav` | `Content/Sounds/SFX/SFX_Parry.wav` | `FX.OnDefenseJudge` (`PARRY`) |
| `judge_perfect` | Judgment | `0.60 / 1.50` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_JudgePerfect.wav` | `FX.OnAttackJudge` (`PERFECT`) |
| `judge_good` | Judgment | `0.45 / 1.20` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_JudgeGood.wav` | `FX.OnAttackJudge` (`GOOD`) |
| `judge_miss` | Judgment | `0.40 / 0.70` | `Footstep_StoneL.flac` | `Content/Sounds/SFX/SFX_JudgeMiss.wav` | `FX.OnAttackJudge` (`MISS`) |
| `attack_cue` | Telegraph | `0.70 / 0.80` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_AttackCue.wav` | `Present.OnEnemyAttackWarning` |
| `rhythm_beat` | Skill | `0.50 / 1.40` | `Hit.wav` | `Content/Sounds/SFX/SFX_RhythmBeat.wav` | `Present.OnRhythmBeat` (pitch scales per beat) |
| `evolve` | Evolution | `0.70 / 0.80` | `AE86_BackfirePop.wav` | `Content/Sounds/SFX/SFX_Evolve.wav` | `Present.AttachEvolution` / `OnHeroJoined` |
| `input_locked` | Feedback | `0.45 / 0.62` | `Footstep_StoneL.flac` | `Content/Sounds/SFX/SFX_InputLocked.wav` | `Present.OnInputLocked` |
| `input_blocked2d` | Feedback | `0.42 / 0.55` | `Footstep_StoneL.flac` | `Content/Sounds/SFX/SFX_InputBlocked2D.wav` | `Present.OnInputBlocked2D` |
| `buff_apply` | Buff/Heal | `0.55 / 1.45` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_BuffApply.wav` | `Present.OnBuffChanged` |
| `buff_expire` | Buff/Heal | `0.35 / 0.85` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_BuffExpire.wav` | `Present.OnBuffChanged` |
| `heal` | Buff/Heal | `0.55 / 1.65` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_Heal.wav` | `Present.OnDamage` (`isHeal = true`) |
| `hidden_path` | Field | `0.60 / 1.55` | `Footstep_StoneR.flac` | `Content/Sounds/SFX/SFX_HiddenPath.wav` | `Present.OnHiddenPathFound` |

### 3.2 Boss 3 Exception SFX (`boss3Only = true`, Dedicated Paths Only)

| Key | Dedicated Asset Path | Default Vol / Pitch | Purpose |
|---|---|---|---|
| `boss3_telegraph` | `Content/Sounds/Boss3/SFX_Boss3_Telegraph.wav` | `0.85 / 1.00` | Boss 3 (`공명의 수호자`) audible attack telegraph during muted Stage 3 |
| `boss3_hit` | `Content/Sounds/Boss3/SFX_Boss3_Hit.wav` | `0.80 / 1.00` | Boss 3 impact sound during muted Stage 3 |
| `boss3_roar` | `Content/Sounds/Boss3/SFX_Boss3_Roar.wav` | `0.85 / 1.00` | Boss 3 encounter intro / phase resonance cue |

## 4. Boss 3 Exception Path-Isolation Rules (Zero Mute Leaks)

`SetSoundAllowed(path, true)` operates strictly on the **file path string**. If a Boss 3 cue shared a file path with a regular SFX (such as `Footstep_StoneR.flac`), allowing the Boss 3 cue would inadvertently unmute regular UI and combat cues during Stages 1-3.

To guarantee zero pre-Audio leaks:
1. All Boss 3 exception cues must live under `HitoriProject/Content/Sounds/Boss3/` and never be referenced by any standard `FX.SFX` entry.
2. In `jrpg_fx.lua`, only entries marked `boss3Only = true` (listed in `FX.BOSS3_KEYS`) are permitted through `SetSoundAllowed`. `FX.AllowBoss3Sounds` and `FX.PlaySfx(..., { isBoss3Exception = true })` check `SharedSoundPaths` and reject any shared path with a console warning.
3. Stage 3 scene setup calls `FX.AllowDefaultBoss3Sounds()` on `BeginPlay` (or battle start) and `FX.ClearBoss3Sounds()` on `EndPlay` / battle exit.

## 5. Scene BGM Actor & `AudioComponent` Setup Guide (Role C `STAGE-02`)

Every playable stage scene (and the reusable `STAGE-02` stage template) must include 4 BGM actors with exact names matching `FX.BGM`:

| Required Actor Name | Component | Required Properties |
|---|---|---|
| `BGM_Field` | 1x `AudioComponent` | `bAutoPlay = false`, `bLooping = true`, assigned `field` track |
| `BGM_Battle` | 1x `AudioComponent` | `bAutoPlay = false`, `bLooping = true`, assigned `battle` track |
| `BGM_Boss` | 1x `AudioComponent` | `bAutoPlay = false`, `bLooping = true`, assigned `boss` track |
| `BGM_Ending` | 1x `AudioComponent` | `bAutoPlay = false`, `bLooping = true`, assigned `ending` track (optional in non-final stages; required in Final Stage) |

- **Actor Placement**: Place near world origin `(0, 0, 0)` under a shared `Audio` folder/group; BGM playback is 2D/non-spatialized.
- **Auto-Play Disabled**: `bAutoPlay` must be `false` so `FX.PlayBgm(key)` owns single-track exclusivity (`StopAudio()` on previous actor before `PlayAudio()` on the new actor).
- **Missing Actor Safety**: If a test scene omits a BGM actor, `FX.PlayBgm` logs once per actor name and continues without error.
