# UI Widgets, Textures & Font Map

> Purpose: Inventory of all JRPG `.widget` assets, `T_UI_*` textures, fonts, and runtime Lua widget API. | Parent: [codemap/README](README.md)

## Widget Assets (`HitoriProject/Content/UI/JRPG/`)

| Widget | Purpose | Key Named Elements |
|---|---|---|
| `JRPG_Battle.widget` | Main battle HUD (192 named) | `SharedApPanel`/`SharedApNum`/`SharedApPip1..5_*`, `MultiEnemyPanel`/`EnemySlot1..3`, `TurnQueueBg/Active/Txt1..6`, `DodgeGridPanel`/`DodgeCell_*`, `JudgePopupText`, `DamageNum_{Ally,Enemy}1..3`, `TimingPanel` (`Rhythm*`, `ChargeBar`, `ChargeZone_0..3`), `QtePanel` (`QteSeqText`), `CommandPanel`, `SwapPanel` |
| `JRPG_Pause.widget` | Pause menu (`Esc`) | `PauseDim`, `PauseCard`, `BtnResume`, `BtnPauseTitle`, `BtnPauseQuit` |
| `JRPG_Notice.widget` | Global notice overlay | `TutorialPanel`/`TutorialText`, `NoticeBannerPanel`/`NoticeKicker`/`NoticeTitle`/`NoticeSub` |
| `JRPG_Title.widget` | Title menu (5 buttons) | `BtnNewGame`, `BtnContinue`, `BtnHowToPlay`, `BtnCredits`, `BtnQuit`, `TitleBestScore` |
| `JRPG_FieldHUD.widget` | Field HUD | `ZoneTitle`, `ObjectiveText`, `TimerText`, `EvoKillsText`, `CheckpointText`, `FieldHpText/Bar1..3`, `ToastPanel` |
| `JRPG_Result.widget` | Battle/Run result | `StatTime`, `StatParry`, `StatDodge`, `StatDamage`, `StatPerfect`, `TotalScore`, `RankLetter`, `RankTitle` |
| `JRPG_Dialogue.widget` | Story/NPC dialogue | `SceneBanner`, `SpeakerName`, `DialogueLine1..2`, `BtnSkip`, `BtnAdvance` |
| `JRPG_GameOver.widget` | Defeat screen | `BtnRetryBoss`, `BtnGameOverTitle` |
| `JRPG_Help.widget` | Controls overlay (`F1/H`) | `HelpSec1..3`, `HelpLine1..6`, `BtnCloseHelp` |
| `JRPG_Credits.widget` | Staff roll | `CreditsHeader`, `CreditsPage`, `CreditLine1..7`, `BtnCreditsNext` |
| `JRPG_Boot.widget` | Boot splash | `BootEngineTitle`, `BootCohort`, `BootSubtitle`, `BtnBootSkip` |

## Textures & Fonts

- **UI Textures** (`HitoriProject/Content/UI/JRPG/Textures/`):
  - 10 `T_UI_*.png` files (`T_UI_ApDiamond`, `T_UI_ApPipOff`, `T_UI_ApPipOn`, `T_UI_BossBarFrame`, `T_UI_ChargeIcon`, `T_UI_CommandBg`, `T_UI_PartyCardActive`, `T_UI_PartyCardBg`, `T_UI_TopLeftCrest`, `T_UI_TurnPillBg`) — retouched to chamfered tech/blueprint styling (`UI-05`); also reused across non-battle Tier 1/2 screen skins (`JRPG_FieldHUD`, `JRPG_Dialogue`, `JRPG_Title`, `JRPG_Pause`).
  - 6 active hero portraits (`T_Portrait_junwon.png`, `T_Portrait_seongmin.png`, `T_Portrait_jonggon.png`, `T_Portrait_seokwon.png`, `T_Portrait_seunghyun.png`, `T_Portrait_jeonghwan.png`). Legacy prototype portraits removed.
- **Fonts**:
  - `HitoriProject/Content/Fonts/Galmuri11.json` + `.png` (SIL OFL 1.1, MTSDF 1708x1708, 2,526 glyphs) — Tier 0/1 pixel font.
  - `EngineResources/Fonts/Pretendard.json` + `.png` — Tier 2 high-res font.

## Runtime Lua Widget API (`Source/Runtime/Script/LuaBindings.cpp`)

`w.Visible`, `w.Opacity`, `w:Find(name)`, `w:AddToViewport(z)`, `w:RemoveFromViewport()`, `w:Destroy()`, `w:SetText(str)`, `w:SetFont(path)`, `w:SetFontAll(path)`, `w:SetFontSize(sz)`, `w:SetTexture(path)`, `w:SetColor(r,g,b[,a])`, `w:SetBackgroundColor(r,g,b[,a])`, `w:SetHoveredColor(...)`, `w:SetPressedColor(...)`, `w:GetPercent()`, `w:SetPercent(p)`, `w:GetValue()`, `w:SetValue(v)`, `w:BindClick(fn)`.
