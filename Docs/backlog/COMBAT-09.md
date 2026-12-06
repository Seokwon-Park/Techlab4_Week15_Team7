---
id: COMBAT-09
title: Combat Experience Polish and Per-Character AP
status: In Progress
assignee: 김종곤
branch: feature/combat-09
area: COMBAT
depends_on: []
created: 2026-12-06
---

# COMBAT-09 - Combat Experience Polish and Per-Character AP

## Scope & Completion Criteria

Improve overall combat game feel, readability, and resource flow across the turn-based battle loop:

- **Battle Camera Framing**: Adjust battle camera positions and transitions so player actions, enemy attacks, and dodge/parry moments are framed clearly.
- **Hit Feel Enhancement**: Strengthen impact feedback (hitstop, camera shake, reaction timing, and audio-visual punch) on player and enemy hits.
- **Dodge & Parry Visualization**: Make dodge and parry timing windows, telegraphs, and success/fail feedback visually clearer and easier to read in real time.
- **Turn Transition & Enemy Attack Feel**: Improve pacing, anticipation, and experiential cues when turns switch and when enemies wind up and execute attacks.
- **Combat VFX Enhancement**: Upgrade hit, skill, dodge, parry, and enemy attack visual effects.
- **Per-Character AP System**: Refactor AP from a shared party pool to individual per-character AP (including battle state, cost/recovery rules, and HUD bindings).

### Confirmed Design Decisions (2026-12-06)

1. **Field Preemptive Wave Strike**: Left-click in field fires a short-range forward wave (`PS_FieldStrikeWave`); hitting a **normal mob** (not bosses) triggers a Preemptive Strike battle (`+1 AP` to all active heroes on start, all allies act before enemies in Round 1, `"선제 타격!"` banner).
2. **Battle Opening & Turn Flow**: Fade-in -> rear wide shot with party `DoReady` -> smooth camera glide to active hero shoulder view. Top-center action announcement banner (`"<Name>이(가) 공격합니다."`, `"<Enemy>이(가) 공격합니다."`, `"<Name>이(가) 카운터를 수행합니다."`).
3. **Approach-First Attack & Enemy Sync**:
   - Melee allies dash up to the enemy first, then enter a close two-shot (`attacker + target`) during wind-up where the timing diamond appears; impact plays universal hit slowmo + upgraded VFX.
   - Melee enemies approach the target hero first (`ENEMY_APPROACH`) into a close two-shot defense camera; enemy animation hit timing is synced to `timeMs` (`0ms` offset).
4. **Parry Counter Sequence**: Multi-hit attacks accumulate parry shockwave + `AP +1` per hit; parrying **all hits** of the pattern (or single hit) triggers a `0.2s` beat -> **all classes (including ranged)** dash close to the enemy -> brief wind-up slowmo -> basic `Attack` animation -> impact slowmo + shockwave burst -> return.
5. **Universal Hit SlowMo & Upgraded VFX**: Unified hitstop/slowmo table across all hits (MISS/GOOD/PERFECT/Skill/Parry/Counter/AllyHit/Kill) with `BattleCam` integrated punch-kick (resolving `FX.PunchZoom` conflict). Multi-layer painterly VFX (mage radial burst, shockwave rings, sparks, ink debris) + element icon next to elemental damage numbers.
6. **Per-Character AP & Balance**:
   - Start `2` AP per hero (`3` on preemptive strike), max `9`.
   - Basic attack grants `+1` AP (fixed regardless of grade; `PERFECT` grants damage multiplier + punch only).
   - Parry grants `+1` AP per defender (`+1` each on AoE parry).
   - High-power skills AP cost `+1`; enemy HP increased to match higher skill cadence.
   - UI: Personal AP diamond + 9-pip bar above `CommandPanel`, per-hero AP on party cards.
   - Skill menu (decided 2026-12-06): every hero's main command is `[1] 공격 / [2] 기술 / [4] 아이템 / [5 / Q] 교체`. `[2]` opens the skill submenu, where the command rows turn into brush skill cards (keycap, skill name, top-right blue AP diamond, 2-3 wrapped description lines; dimmed with a red cost number when AP is short). Number keys `[1]~[3]` cast directly, `[Q]` goes back.
8. **Defense Timing Bar**: The dodge/parry `TimingPanel` stays visible during the enemy real-time judgment (shown after `ENEMY_APPROACH` ends), not only in debug mode.
10. **Party Card AP Row**: Each party card shows a blue diamond with the current AP number plus 9 square cells that fill one per AP (no max number). Card portraits use keyed `T_PortraitCard_<id>.png` (navy backdrop removed, bottom fade); the HP number sits right of the portrait.
11. **Hit Reaction Fallback**: Enemies without a hit clip (11 of 12 models; flag `AnimSet_HasHit`) play a white blink + side shake + `0.24m` knockback tween (`jrpg_action.lua`). Actors with a hit clip add the white blink only.
12. **Dodge Body Language**: Left/right dodge leans `12°` toward the move (settles to 35% while held), jump stretches on takeoff and squashes on landing, crouch leans forward `10°`. Tunables live at the top of `jrpg_action.lua`.
13. **Single Judge Source**: `jrpg_data_party.lua` `JUDGE_CONFIG` is the only source for judgment windows and timestops; the stale fallback copies in `jrpg_battle_judge.lua` and `jrpg_battle.lua` were removed.
14. **Two-Shot Hold**: While a close two-shot is up (`BattleCam.TwoShotHold`, set by `CloseTwoShot`, cleared by any other shot), `Shot("Attack"/"Rapid")` and `ImpactShot` are ignored, and `HitShot` / dodge `DefenseShot` become camera punches (`BattleCam.HoldPunch`) instead of cuts. Parry still tightens the two-shot.
15. **No Emoji in Combat Strings**: Emoji absent from `Galmuri11` were removed from battle/field banners, logs and toasts instead of relying on runtime sanitizing.
16. **Wider Battle Spacing & Enclosed Arenas**: Heroes move back and enemies move forward by `2.3m` each (`BATTLE_SPACING` in `jrpg_battle.lua`), roughly doubling the gap; approach/counter dash timings were lengthened to match. Arena floors grow to `40m x 36m` (`Arena.Bounds` in `jrpg_evo_arena.lua`). The mob arena is ringed by natural boulders with a tree line behind; the stage boss arena is enclosed by the dungeon-pack stone wall modules with columns at every second seam; the final boss arena stays open (wider floor only). Stage 0-3 blockout gets plain cube walls.
9. **Counter Hit Sync**: Counter damage lands at the primary hero's basic-attack hit frame (`HERO_ACTION_TIMING.hitAt`, counted in game time so the wind-up slowmo stretches it with the animation).
7. **Assets & Ownership**: Procedural/fallback textures and layered existing SFX/Mixamo animations; cross-role edits approved on `feature/combat-09`.

### Coordination & Verification Notes

- Coordinate with Role A (`박석원`) and Role D (`황성민`) when updating shared combat Lua (`jrpg_battle.lua`, `jrpg_data_party.lua`, `jrpg_session.lua`) or UI/FX scripts (`jrpg_ui.lua`, `jrpg_fx.lua`, `jrpg_present.lua`, `.widget`).
- Preserve the battle clock timing rules (`>= ±24ms` judgment windows, paused in hitstop/timestop) and `Galmuri11.json` glyph rules.
- Update relevant [Docs/design/Combat.md](../design/Combat.md) and [Docs/codemap/](../codemap/Scripts.md) leaves upon completion, and verify in PIE across full battle turns.
