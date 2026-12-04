# Resolved Design & Architecture Decisions

> Purpose: Record of locked design and technical decisions. | Parent: [INDEX](../INDEX.md) | Related: [Decisions-Pending](Decisions-Pending.md)

- **2026-12-03 — Planning Doc v3.1 Baseline**: Confirmed 6-hero roster & join timing (4 at start, Priest after Stage 3, Paladin after Stage 5), shared party AP (1 start / 5 max), battle clock (`±24ms` minimum window), 5-cell dodge grid + `E` parry, single-scene field + battle arena per stage, and script modularization.
- **2026-12-04 — UI Evolution Architecture (Role D)**: Confirmed **Option C** (single `.widget` per screen + C++ runtime Lua bindings `SetTexture`/`SetFont`/`SetFontAll`/`SetColor` + Lua theme tables) with **3 tiers (`Tier 0 / Tier 1 / Tier 2`)** and Korean pixel font `Galmuri11` (SIL OFL 1.1, MTSDF atlas).
- **2026-12-04 — Agent & Backlog Workflow**: Adopted per-task `Docs/backlog/<TASK-ID>.md` + `Docs/history/<PREFIX>/<TASK-ID>.md` workflow with shared `Tools/Agent/*.ps1` wrappers, `.claude/` subagents/skills, `.agents/` Codex skills, and `origin/main` as the integration branch.
