# Week15 JRPG — 모듈 약속 공개 (3단계)

> 기준: 기획서 (제3차 게임잼 기획서), 커밋 `d8108a4` 모듈 구조(`jrpg_session`, `jrpg_util`, `M.Flow`), `origin/feat/UI` Phase 2 위젯(`c69b825`).  
> 의존성 방향은 아래로만 흐른다 (순환 `require` 금지):  
> `jrpg_main` → `jrpg_field`, `jrpg_battle` → `jrpg_ui` → `jrpg_util`, `jrpg_session`, `jrpg_battle_clock`, `jrpg_battle_judge` → `jrpg_data_*`, `jrpg_text`

---

## 1. 모듈 간 함수 목록

### 1.1 `jrpg_session.lua` (소유: A)
- 공용 상태 테이블: `State`, `HelpOpen`, `InputLock`, `Actors`, `Run`, `SavedEnemyPositions`
  - **주의:** `Actors`와 `Run`은 테이블 참조를 교체하지 않고 내부 키만 수정한다.
- 공용 함수: `GetHeroEffectiveAtk(hero)`, `GetHeroEffectiveSpd(hero)`, `ForEachAllHeroes(fn)`, `ApplyFieldLeaderVisual()`, `ResetRunState()`, `ComputeScoreBreakdown()`

### 1.2 `jrpg_battle.lua` (소유: A)
- `Battle.Flow`: `jrpg_main.lua`가 채우는 전환 콜백 (`EnterField(showWelcome)`, `EnterEndingCutscene()`, `EnterGameOver()`)
- `Battle.Start(encounterId)` — 조우 ID로 전투 시작 (AP 1 초기화, 적 1~3마리 배치, 속도순 턴 구성)
- `Battle.Tick(dt, pressed)` — 전투 상태 머신 갱신 (판정은 내부 `BattleClock`의 `GetDeltaTime()` 실시간 기준)
- `Battle.TriggerCommand(cmd, arg)` — `"ATTACK" | "SKILL" | "SKILL2" | "SWITCH"`
- `Battle.SelectTarget(enemyIdx)` — 다수 적 대상 선택 (`1..3`)
- `Battle.OpenReserveSwapMenu()` / `Battle.ConfirmReserveSwap(reserveIdx)` / `Battle.CloseReserveSwapMenu()`
- `Battle.HandleTimingClick()` — 타이밍 바 클릭 처리
- `Battle.Subscribe(listener)` — 판정·전투 이벤트 리스너 등록 `(eventName, payload)` (D/B가 구독)
- `Battle.DebugForceWin()` — 디버그 즉시 승리

### 1.3 `jrpg_field.lua` (소유: C)
- `Field.Flow`: `jrpg_main.lua`가 채우는 전환 콜백 (`StartBattle(encounterId)`)
- `Field.Enter(showWelcomeToast)` / `Field.Tick(dt, pressed)`
- `Field.SelectSlot(idx)` / `Field.SwapWithReserve()` / `Field.ExecuteInteraction(target)`
- `Field.SaveCheckpoint()` / `Field.RestoreCheckpoint()` (전투 직전 스냅샷 저장·복원, `SetGameValue` 숫자 키 사용)

### 1.4 `jrpg_ui.lua` (소유: D)
- `UI.W`: 생성된 위젯 테이블 (`Boot`, `Title`, `Dialogue`, `FieldHUD`, `Battle`, `Help`, `Credits`, `Result`, `GameOver`, `Pause`, `Notice`)
- `UI.InitWidgets()` / `UI.DestroyWidgets()` / `UI.ShowOnlyScreen(widget, zOrder)`
- `UI.SetChildText` / `UI.SetChildVisible` / `UI.SetChildSlider` / `UI.BindButton`
- `UI.OnBattleEvent(eventName, payload)` — 아래 3장 판정 이벤트 수신 (회피 격자 경고, 판정 팝업, 피해 숫자, 공용 AP 갱신)

### 1.5 `jrpg_evolution.lua` (소유: B)
- `Evo.GetStage()` → 현재 진화 단계 (`0..9`)
- `Evo.HasFeature(key)` → `"texture" | "3d" | "audio" | "static_mesh" | "anim" | "light" | "shadow" | "particle" | "terrain"`
- `Evo.ApplyStage(stage)` / `Evo.ApplyBossException(actor, key)`
- `Evo.PlayUnlockSequence(stage, onComplete)`
- `Evo.PlayActionVisual(actor, actionType, params)` — 1~5단계는 트윈, 6단계~는 애님 그래프 재생

---

## 2. 적 · 조우 패턴 형식 (`jrpg_data_enemy.lua`, 소유: C)

### 2.1 공격 칸(`cells`) & 예고(`telegraph`) & 속성(`element`)
- `cells` 프리셋 또는 칸 이름 배열(`"CENTER"`, `"LEFT"`, `"RIGHT"`, `"UP"`, `"DOWN"`):
  - `"SINGLE"` = `{ "CENTER" }` (아무 방향 회피 또는 쳐내기)
  - `"HORIZONTAL"` = `{ "LEFT", "CENTER", "RIGHT" }` (`W/S` 회피 또는 쳐내기; 2D 단계에선 쳐내기 전용)
  - `"VERTICAL"` = `{ "UP", "CENTER", "DOWN" }` (`A/D` 회피 또는 쳐내기)
  - `"ALL_CELLS"` = `{ "UP", "DOWN", "LEFT", "CENTER", "RIGHT" }` (쳐내기 전용)
- `telegraph`: `"grid"`, `"pattern"`, `"audio"`, `"weapon"`, `"windup"`, `"feint"`, `"flash"`, `"shadow"`, `"particle"`
- `element`: `"none"`(기본), `"fire"`(회피만 가능), `"electric"`(쳐내기만 가능)
- `targetRule`: `"random"`(도발 우선), `"lowest_hp"`, `"all_allies"`(파티 전체)

### 2.2 적 패턴 예시 (3연타 포함)
```lua
s2_boss_3d = {
    id            = "s2_boss_3d",
    name          = "입체 큐브 수호자",
    stage         = 2,
    kind          = "boss",         -- "mob" | "boss" | "final_boss"
    maxHp         = 500,
    atk           = 32,
    spd           = 11,
    scale         = 1.45,
    unlockFeature = "3d",
    bossException = "3d",
    patternSelect = "cycle",        -- "random" | "cycle" | "hp_phase"
    patterns = {
        {
            id         = "triple_test",
            name       = "삼연격 (수직 → 수평 → 전체)",
            targetRule = "random",
            warnLeadMs = 600,       -- 빨간 칸 예고 → 첫 타격 (최소 500ms)
            hits = {
                { timeMs = 600,  cells = "VERTICAL",   dmgMult = 0.85, telegraph = { "grid" }, element = "none" },
                { timeMs = 1150, cells = "HORIZONTAL", dmgMult = 0.95, telegraph = { "grid" }, element = "none" },
                { timeMs = 1700, cells = "ALL_CELLS",  dmgMult = 1.15, telegraph = { "grid" }, element = "none" },
            },
        },
    },
}
```

### 2.3 조우 테이블 (`ENCOUNTER_DB`)
```lua
s2_boss = {
    id         = "s2_boss",
    stage      = 2,
    isBoss     = true,
    enemies    = { "s2_boss_3d" },  -- 1~3마리
    tutorialId = "tut_s2_boss_3d",
    introMsg   = "2D 세상에서 혼자 입체로 회전하는 적이 나타났다!",
}
```

---

## 3. 판정 · 전투 이벤트 목록 (소비자: D UI/사운드, B 연출)

| 이벤트명 | 발생 시점 | Payload | 관련 `feat/UI` 위젯 |
|---|---|---|---|
| `Battle.Started` | 전투 진입 | `{ encounterId, isBoss, enemyCount }` | `JRPG_Battle` |
| `Battle.TurnStarted` | 턴 시작 | `{ side, slotIdx, actorId, turnQueue }` | `TurnOrderPanel`, `TurnQueueBg1..6` |
| `Battle.ApChanged` | 공용 AP 변동 | `{ ap, maxAp, delta, reason }` | `SharedApPanel`, `SharedApPip1..5_On` |
| `Battle.TargetChanged` | 대상 적 변경 | `{ enemyIdx }` | `EnemySelected1..3` |
| `Battle.AttackJudge` | 아군 공격 판정 | `{ slotIdx, enemyIdx, grade, offsetMs, mult, apGain }` | `JudgePopupText` |
| `Battle.DodgeWarn` | 적 타격 예고 시작 | `{ targetSlots, hitIdx, cells, leadMs, telegraph, element, allowVertical }` | `DodgeGridPanel` (`DodgeCell_*`) |
| `Battle.DefenseJudge` | 회피/쳐내기/피격 판정 | `{ targetSlots, hitIdx, result, dir, offsetMs, apGain, counterDmg }` | `JudgePopupText`, `DodgeGridPanel` |
| `Battle.InputLocked` | 판정 창 밖 오입력 잠금 | `{ lockMs, key }` | `DodgePromptText` |
| `Battle.DamageApplied` | 피해/회복 확정 | `{ side, slotIdx, amount, isHeal, isCounter, isDead }` | `DamageNum_Enemy1..3`, `DamageNum_Ally1..3` |
| `Battle.BuffChanged` | 버프/도발 변동 | `{ buffs }` | `BattleBuffText` |
| `Battle.Ended` | 승패 확정 | `{ outcome, encounterId, isBoss, unlockEvo, stats }` | `JRPG_Result` / `JRPG_GameOver` |

---

## 4. 전투 시계 API (`jrpg_battle_clock.lua`, 소유: A)

```lua
local BattleClock = require("jrpg_battle_clock")
local clock = BattleClock.New()

clock:Reset()                        -- 0ms 초기화, 정지·입력잠금 해제
clock:Update(realDtSec)              -- GetDeltaTime() 전달 (슬로모 무관, Pause 중 0ms 진행)
clock:NowMs()                        -- 현재 전투 시계 누적 시각 (ms)
clock:Pause(durationMs, reason)      -- 히트스톱/타임스톱 동안 시계 완전 정지
clock:SetManualPause(bool, reason)   -- 일시정지/튜토리얼 수동 정지
clock:IsPaused()                     -- 정지 여부
clock:OffsetMs(targetTimeMs)         -- NowMs() - targetTimeMs (음수=빠름, 양수=늦음)
clock:IsInWindow(targetTimeMs, halfMs) -- |offset| <= max(24, halfMs)
```

---

## 5. 미결정 항목 ([AGENTS.md](../../AGENTS.md) 5장)

- 연타 간격(350ms) 대비 판정 창 상한, 늦은 입력 피해 확정 시점, 전체 공격 쳐내기 AP, 연타 중 사망 시 중단, 기술 Perfect AP, 성기사 강화 단일 대상 배율, 마법사 AP/범위, 도발 지속 시간은 `jrpg_battle_judge.lua`의 `opts` 설정값으로 분리해 두었으며, 확정 시 데이터 파일로 고정한다.
