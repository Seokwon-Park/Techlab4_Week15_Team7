-- ============================================================================
-- jrpg_present.lua — 화면·연출·사운드 통합 창구 (소유: D)
-- ============================================================================
-- A·B·C는 이 모듈 하나만 require하고, 게임 이벤트가 일어난 자리에서 한 줄씩 부르면 된다.
-- 판정 팝업·피해 숫자·회피 격자·튜토리얼·효과음·히트스톱·카메라 확대를 여기서 알아서 묶어 처리한다.
--
--   local Present = require("jrpg_present")
--
-- 자동으로 되는 것 (호출할 필요 없음)
--   - 진화 단계가 바뀌면 UI 티어 전환 + 진화 안내 배너 + 효과음 (B의 Evo.OnChanged에 연결)
--   - 오버레이 타이머: 이미 매 프레임 불리는 UI.RefreshBattle / UI.RefreshFieldHUD가 대신 돌린다
--     (둘 다 안 불리는 화면에서도 돌리고 싶으면 Present.Tick(dt)를 부르면 된다. 같은 프레임 중복 호출은 무시)
--
-- 전투 (A: jrpg_battle.lua)
--   Present.OnBattleStart({ isBoss = true })                  전투 시작: 오버레이 초기화, 보스/잡몹 UI, BGM
--   Present.OnBattleEnd(victory)                               전투 종료: 연출 해제, 필드 BGM
--   Present.OnEnemiesChanged(enemies, selectedIdx)             잡몹 슬롯 갱신 { {name, hp, maxHp, intent}, ... }
--   Present.OnTurnOrderChanged(entries, activeIdx)             턴 순서 6칸 { {name, heroId | isEnemy, state, spd}, ... }
--   Present.OnAttackTimingStart() / OnAttackTimingEnd()        공격 타이밍 바 열림/닫힘 (첫 공격 튜토리얼, 슬로모)
--   Present.OnAttackJudge(grade, opts)                         내 공격 판정
--       grade: "PERFECT" | "GOOD" | "MISS" (A의 기존 라벨 "★ PERFECT!! (x1.5) ★", "GREAT!" 등도 그대로 받는다)
--       opts : { attacker = 액터, target = 액터, damage = 숫자, enemySlot = 1~3 }
--   Present.OnEnemyAttackWarning(cells, opts)                  적 공격 예고: 회피 격자 + 예고음 + 회피 튜토리얼(1회)
--       cells: { center = true, left = true } 또는 { "center", "left" }
--       opts : { is3D = 생략 시 진화 3D 여부, prompt = 안내 문구 }
--   Present.OnDefenseJudge(result, opts)                       적 공격 결과
--       result: "DODGE" | "PARRY" | "HIT"
--       opts  : { defender = 액터, attacker = 액터, damage = 숫자, allySlot = 1~3 }
--   Present.OnDamage(side, slot, value, isHeal)                판정과 무관한 피해/회복 숫자 ("ally" | "enemy")
--   Present.OnRhythmBeat(count, maxCount)                      바바리안 연타 한 박자 (박자 플래시 + 박자음)
--   Present.OnRhythmEnd()
--   (활 차징·마법사 시퀀스는 매 프레임 값이 바뀌므로 UI.RefreshArcherCharge / UI.RefreshMageSequence를 직접 부른다)
--
-- 진행 (A·C)
--   Present.OnFieldEnter()                                     필드 BGM
--   Present.OnHeroJoined(heroId)                               동료 합류 배너 ("seunghyun" | "jeonghwan")
--   Present.OnEnding()                                         엔딩 BGM
--   Present.ShowTutorialOnce(key)                              Text.TUTORIAL_LINES 키를 이번 판에 한 번만 표시
--
-- 설정
--   Present.EnableTimingSlowMo = false   공격 타이밍 슬로모. 엔진 히트스톱이 월드 시간(액터 Tick의 dt)을 늦추므로
--                                        A가 타이밍 바를 실시간 GetDeltaTime()으로 돌리게 바꾼 뒤에 true로 켠다.
-- ============================================================================

local S    = require("jrpg_session")
local UI   = require("jrpg_ui")
local FX   = require("jrpg_fx")
local Evo  = require("jrpg_evolution")

local P = {}

P.EnableTimingSlowMo = false

local Run = S.Run
local EvoUnsub = nil
local LastTickTime = -1.0
local RhythmFlash = 0.0
local RhythmActive = false
local RhythmCount, RhythmMax = 0, 5

-- ---------------------------------------------------------------- 내부 도우미
local function NormalizeGrade(grade)
    local g = string.upper(tostring(grade or ""))
    if g:find("PERFECT") then return "PERFECT" end
    if g:find("GREAT") or g:find("GOOD") then return "GOOD" end
    return "MISS"
end

local function Is3D(opts)
    if opts and opts.is3D ~= nil then return opts.is3D end
    local ok, has = pcall(Evo.Has, "3D")
    return ok and has or false
end

-- 진화 단계 변경 → UI 티어 + 안내 배너 + 효과음 (위젯을 만들 때 한 번 연결, 중복 연결 안 함)
function P.AttachEvolution()
    if EvoUnsub then return end
    EvoUnsub = Evo.OnChanged(function(newStage, oldStage)
        UI.ApplyUIEvolution(newStage)
        if newStage > (oldStage or 0) then
            UI.ShowEvolutionNotice(newStage, 4.0)
            FX.PlaySfx("evolve")
        end
    end)
end

function P.DetachEvolution()
    if EvoUnsub then EvoUnsub() end
    EvoUnsub = nil
end

-- 한 프레임에 한 번만 돈다 (RefreshBattle·RefreshFieldHUD·직접 호출이 겹쳐도 안전)
function P.Tick(dt)
    local now = GetTime()
    if now == LastTickTime then return end
    local realDt = (LastTickTime < 0) and (dt or 0.0) or math.min(0.1, now - LastTickTime)
    LastTickTime = now

    UI.TickBattleOverlays(realDt)
    UI.TickNotice(realDt)
    FX.Tick(realDt)

    if RhythmActive and RhythmFlash > 0 then
        RhythmFlash = math.max(0.0, RhythmFlash - realDt * 4.0)
        UI.RefreshBarbarianRhythm(true, RhythmCount, RhythmMax, RhythmFlash)
    end
end

-- ---------------------------------------------------------------- 튜토리얼
function P.ShowTutorialOnce(key, duration)
    Run.tutorialSeen = Run.tutorialSeen or {}
    if Run.tutorialSeen[key] then return false end
    Run.tutorialSeen[key] = true
    UI.ShowTutorial(key, duration or 4.0)
    return true
end

-- ---------------------------------------------------------------- 전투 흐름
function P.OnBattleStart(info)
    info = info or {}
    UI.ResetBattleOverlays()
    UI.SetEnemyMode(info.isBoss ~= false)
    RhythmActive, RhythmFlash = false, 0.0
    FX.PlayBgm(info.isBoss and "boss" or "battle")
end

function P.OnBattleEnd(victory)
    FX.SetAttackTimingSlowMo(false)
    FX.Reset()
    UI.ResetBattleOverlays()
    UI.HideTutorial()
    RhythmActive = false
    FX.PlayBgm("field")
end

function P.OnEnemiesChanged(enemies, selectedIdx)
    UI.RefreshMultiEnemies(enemies, selectedIdx)
end

function P.OnTurnOrderChanged(entries, activeIdx)
    UI.RefreshTurnOrder(entries, activeIdx)
    FX.PlaySfx("turn_change")
end

-- ---------------------------------------------------------------- 내 공격
function P.OnAttackTimingStart()
    P.ShowTutorialOnce("attack")
    if P.EnableTimingSlowMo then FX.SetAttackTimingSlowMo(true) end
end

function P.OnAttackTimingEnd()
    FX.SetAttackTimingSlowMo(false)
end

function P.OnAttackJudge(grade, opts)
    opts = opts or {}
    local g = NormalizeGrade(grade)
    FX.SetAttackTimingSlowMo(false)
    UI.ShowJudgePopup(g)
    FX.OnAttackJudge(g, opts.attacker, opts.target)
    if opts.damage and g ~= "MISS" then
        UI.ShowDamageNumber("enemy", opts.enemySlot or 1, opts.damage)
    end
    return g
end

-- ---------------------------------------------------------------- 적 공격
function P.OnEnemyAttackWarning(cells, opts)
    opts = opts or {}
    local is3D = Is3D(opts)
    UI.ShowDodgeGrid(cells, is3D, opts.prompt)
    FX.PlaySfx("attack_cue")
    if not P.ShowTutorialOnce(is3D and "dodge_3d" or "dodge_lr") then
        P.ShowTutorialOnce("parry")   -- 회피 안내를 이미 봤으면 다음 예고에서 쳐내기 안내
    end
end

function P.OnDefenseJudge(result, opts)
    opts = opts or {}
    local r = string.upper(tostring(result or "HIT"))
    UI.HideDodgeGrid()
    if r == "DODGE" or r == "PARRY" then
        UI.ShowJudgePopup(r)
        FX.OnDefenseJudge(r, opts.defender, opts.attacker)
    else
        FX.PlaySfx("hit")
        StartCameraShake(0.3)
        if opts.damage then
            UI.ShowDamageNumber("ally", opts.allySlot or 1, opts.damage)
        end
    end
    return r
end

function P.OnDamage(side, slot, value, isHeal)
    UI.ShowDamageNumber(side, slot, value, isHeal)
end

-- ---------------------------------------------------------------- 직업 기술
function P.OnRhythmBeat(count, maxCount)
    RhythmActive = true
    RhythmCount, RhythmMax = count or 0, maxCount or 5
    RhythmFlash = 1.0
    UI.RefreshBarbarianRhythm(true, RhythmCount, RhythmMax, RhythmFlash)
    FX.PlaySfx("rhythm_beat", { pitch = 1.2 + 0.08 * RhythmCount })
end

function P.OnRhythmEnd()
    RhythmActive = false
    UI.RefreshBarbarianRhythm(false)
end

-- ---------------------------------------------------------------- 진행
function P.OnFieldEnter()
    FX.PlayBgm("field")
end

function P.OnHeroJoined(heroId)
    if UI.ShowJoinNotice(heroId, 4.0) then FX.PlaySfx("evolve", { pitch = 1.3 }) end
end

function P.OnEnding()
    FX.PlayBgm("ending")
end

return P
