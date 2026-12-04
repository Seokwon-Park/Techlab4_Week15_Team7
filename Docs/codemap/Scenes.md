# Scenes & Manual Verification Map

> Purpose: Active game scenes and isolated per-role test scenes under `HitoriProject/Content/Scenes/`. | Parent: [codemap/README](README.md)

## Active Scenes

| Scene | Owner | Purpose |
|---|---|---|
| `HitoriProject/Content/Scenes/JRPG_Prototype.scene` | C | Current integrated prototype scene (field + battle arena, entry script `jrpg_main.lua`) |
| `HitoriProject/Content/Scenes/Test_A_Battle.scene` | A | Isolated scene for testing battle clock, AP, dodge grid, parry, multi-enemy, and class skills (`Test/test_a_battle.lua`) |
| `HitoriProject/Content/Scenes/evotest.scene` | B | Isolated scene for testing the 9 evolution toggles and boss exceptions |
| `HitoriProject/Content/Scenes/Test_B_Shatter.scene` | B | Isolated scene for the screen shatter effect (`Test/test_screen_shatter.lua`) |
| `HitoriProject/Content/Scenes/Test_D_UI.scene` | D | Isolated scene for testing Tier 0/1/2 UI evolution, battle overlays, notices, and FX |
| `HitoriProject/Content/Scenes/Test_B_Require.scene` | B | Lua `require` verification scene (`Content/Scripts/Test/req_*.lua`) |

## Planned Stage Scenes (`STAGE-02`, `STAGE-04`, `STAGE-05`)

Stages 1-9 plus Final Boss (`수료 심사`) will each be authored by Role C from the stage scene template (field + embedded battle arena + next-stage exit gate).
