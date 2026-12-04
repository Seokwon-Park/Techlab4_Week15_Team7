# Scenes & Manual Verification Map

> Purpose: Active game scenes and isolated per-role test scenes under `HitoriProject/Content/Scenes/`. | Parent: [codemap/README](README.md)

## Active Scenes

| Scene | Owner | Purpose |
|---|---|---|
| `HitoriProject/Content/Scenes/JRPG_Prototype.scene` | C | Current integrated prototype scene (field + battle arena, entry script `jrpg_main.lua`) |
| `HitoriProject/Content/Scenes/Test_C_Stage01.scene` | C | Playable Stage 1 preview with a single field encounter, a short texture boss fight, and an exit to the separate Stage 2 preview (`Test/test_c_stage_01.lua`) |
| `HitoriProject/Content/Scenes/Test_C_Stage01_TopDown.scene` | C | Stage 1 field and arena textures reveal at full white after the field-return dialogue. The 2D Unlit preview includes an interactable double door on the approach to the boss. |
| `HitoriProject/Content/Scenes/Test_C_Stage02.scene` | C | Arrival area for reviewing the transferred evolution stage, party order, and HP (`Test/test_c_stage_02.lua`) |
| `HitoriProject/Content/Scenes/Test_C_Stage02_TopDown.scene` | C | Paired arrival area for verifying that Texture is reapplied while orthographic view, Unlit materials, and silence continue |
| `HitoriProject/Content/Scenes/Test_A_Battle.scene` | A | Isolated scene for testing battle clock, AP, dodge grid, parry, multi-enemy, and class skills (`Test/test_a_battle.lua`) |
| `HitoriProject/Content/Scenes/evotest.scene` | B | Isolated scene for testing the 9 evolution toggles and boss exceptions |
| `HitoriProject/Content/Scenes/Test_B_Shatter.scene` | B | Isolated scene for the screen shatter effect (`Test/test_screen_shatter.lua`) |
| `HitoriProject/Content/Scenes/Test_D_UI.scene` | D | Isolated scene for testing Tier 0/1/2 UI evolution, battle overlays, notices, and FX |
| `HitoriProject/Content/Scenes/Test_B_Require.scene` | B | Lua `require` verification scene (`Content/Scripts/Test/req_*.lua`) |

## Planned Stage Scenes (`STAGE-02`, `STAGE-04`, `STAGE-05`)

Stages 1-9 plus Final Boss (`수료 심사`) will each be authored by Role C from the stage scene template (field + embedded battle arena + next-stage exit gate).
