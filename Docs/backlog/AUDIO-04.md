---
id: AUDIO-04
title: Battle Sound Upgrade - Weapon Attacks, Bow Draw, Elemental Attacks
status: In Progress
assignee: 김종곤
branch: feature/audio-04
area: AUDIO
depends_on: [AUDIO-03]
created: 2026-12-06
---

# AUDIO-04 - Battle Sound Upgrade - Weapon Attacks, Bow Draw, Elemental Attacks

## Scope & Completion Criteria

The current battle SFX are a small shared set (`SFX_Hit`, `SFX_HitHeavy`, `SFX_Parry`, `SFX_Dodge`, judge cues) from [AUDIO-03](../history/AUDIO/AUDIO-03.md) plus `Boss3` cues, so most attacks, skills and elemental effects sound the same or play nothing. Add dedicated cues and wire them to the battle events. Rules in [Audio](../design/Audio.md); sound playback goes through `jrpg_fx.lua` and `jrpg_evo_battlevfx.lua`, and stays muted before the Audio evolution stage (Stage 3).

- Hero attacks (per class, in sync with `Battle.actionHitAt` like the VFX):
  - Melee swings and impacts: barbarian axe, tank sword/shield, paladin holy sword (whoosh + hit variants, light vs heavy).
  - Archer: bow string draw on charge start (`StartArcherChargeAura`), release twang, arrow flight, pierce hit.
  - Mage: cast/chant loop, fireball launch and explosion, lightning skill strike.
  - Priest: holy bolt launch and hit, heal chime.
- Elemental attacks (enemy and hero):
  - Fire: ignition, fireball whoosh, Boss 9 dragon breath stream.
  - Electric: charge hum for the final-boss orb (`PS_ElectricOrb`), ring burst crackle (`PS_ElectricRingBurst`), lightning strike (`PS_ElectricStrike`), ground step crackles.
  - Ice: Boss 8 ice attacks and the ice-shatter death.
- Enemy and boss cues for Bosses 4-10 and mobs: roar/telegraph before strong or AoE attacks, multi-hit combo swings, enemy death/dissolve.
- Use 2-3 random variants (or pitch/volume jitter) for frequent cues so repeated hits do not sound identical, and balance levels against the BGM.
- Record every new file and its source/license in `HitoriProject/Content/Evo/CREDITS.md` (or the audio credits table) and update the asset table in `Docs/design/Audio.md`.

Done when every hero action, elemental attack and Boss 4-10 pattern plays a matching sound in sync with its hit in PIE (`Test_B_EnemyDB.scene`, `Test_B_Particles.scene`), cues stay silent before the Audio stage, and `Tools/Agent/code-rules-check.ps1` passes.
