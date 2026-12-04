# Stages, Field, Persistence & Controls Design

> Purpose: Core loop, 9-stage structure, field rules, cross-stage persistence, snapshot checkpoints, controls, and non-goals (Sections 1, 2, 4, 8, 9, 14, 20). | Parent: [design/README](README.md)

## 1. Core Loop & Stage Structure

- **Target Playtime**: 30-40 minutes total (3-4 minutes per stage).
- **Stage Layout**: 9 stages + Final Boss. Each stage is a single `.scene` containing both the field and the battle arena (camera and actors move to the battle arena on encounter; level transitions happen only between stages).
- **Encounters per Stage**: 2-3 mob encounters (1-3 enemies each; 1 new mob type + reused earlier types) + 1 Boss (1 enemy). Defeated mobs stay removed.
- **Tutorials**: Play once on first encounter with a new mechanic (one-line prompt + slow-mo key cue; skipped on retry).
- **Field Rules**:
  - Stages 1-2 (2D): Orthographic top-down following player, fixed angle, mouse cursor visible.
  - Stages 3+ (3D): Spring-arm third-person, mouse rotation, cursor hidden.
  - Recovery Point: Jungle Signature Drink Vending Machine (`정글 시그니처 음료 자판기`) heals all 6 heroes to full (replaces Healing Fountain; treasure chests and save crystals are removed).
  - Stage Gates: Blocked until Boss N is defeated and Feature N unlocks the hidden path.

## 2. State Persistence & Snapshot Checkpoints

No disk save/load. "Continue" (`이어하기`) works until the application closes.
Within a stage, Lua session state suffices; across stage level loads, persist via `SetGameValue` / `GetGameValue`:
- `Evo.Stage` (`0..9`)
- `Field.Level`, `Field.Return`
- `Party.Joined.<class>`, `Party.Active`, `Party.HP.<class>`
- `Enemy.Defeated.<ID>`
- `Battle.Encounter`
- `Tutorial.Seen.<ID>`
- `Score.*` (parries, dodges, damage taken, elapsed time)
- `Checkpoint.*` (automatic pre-battle snapshot of all keys above; restored on retry or Title Continue). AP is not persisted.

## 3. Controls (Section 14)

| Context | Key | Action |
|---|---|---|
| Field | `WASD` | Move |
| Field (3D+) | Mouse Move | Rotate camera |
| Field | `F` | Interact (boss dialogue, vending machine) |
| Field | `1/2/3`, `Q` | Select party slot, swap with reserve |
| Battle Menu | Left Click | Select command / enemy target |
| Player Turn | `1 / 2 / 3 / 5 (Q)` | Attack / Skill / Priest 2nd Skill / Swap |
| Player Turn | `Space` (or Click) | Attack timing (incl. Archer hold charge) |
| Mage Skill | `W/A/S/D` | 10-key sequence input |
| Enemy Turn | `A / D` | Left / Right dodge |
| Enemy Turn (3D+) | `W / S` | Jump / Crouch dodge |
| Enemy Turn | `E` | Parry |
| Dialogue / Cutscene | `Space` / `Enter` / `Tab` | Advance / Skip |
| Global | `F1` / `H`, `Esc` | Help / Pause |
| Debug | `F9` + extra debug keys | Boss warp, evolution skip, stage jump, instant win, judgment window overlay |

## 4. Non-Goals (Section 20)

Explicitly out of scope: items, inventory, shops, equipment, level-ups, file save/load, branching dialogue, multiple endings, cars/vehicles, fleeing, ambush/preemptive strikes, in-battle resurrection, settings menu (volume/rebind).
