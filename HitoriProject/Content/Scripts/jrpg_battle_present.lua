-- 전투 이벤트를 D의 연출 창구(jrpg_present)에 잇는다 (소유: A)
-- 판정 팝업, 피해 숫자, 회피 격자, 효과음, 히트스톱, 카메라 확대는 여기서만 부른다.
-- jrpg_battle은 규칙과 액터 위치만 다루고, 같은 연출을 따로 틀지 않는다.

local S       = require("jrpg_session")
local UI      = require("jrpg_ui")
local Present = require("jrpg_present")

local M = {}

local Actors, Run = S.Actors, S.Run

local function HeroActor(slotIdx)
    return slotIdx and Actors["BattleHero_" .. slotIdx] or nil
end

local function EnemyActor(Battle, enemyIdx)
    local e = Battle.enemies and Battle.enemies[enemyIdx or 1]
    return e and e.actor or Actors.BattleEnemy
end

-- ============================================================================
-- 화면에 넘길 목록 만들기
-- ============================================================================
local function TurnEntries(Battle)
    local entries = {}
    for i, q in ipairs(Battle.turnQueue or {}) do
        local isEnemy = (q.side == "ENEMY")
        local unit
        if isEnemy then unit = Battle.enemies[q.enemyIdx] else unit = Run.party[q.slot] end
        entries[i] = {
            name    = unit and unit.name or q.name,
            heroId  = (not isEnemy) and unit and unit.id or nil,
            isEnemy = isEnemy,
            spd     = q.spd,
            state   = (not unit or unit.hp <= 0) and "dead" or (unit.acted and "done" or nil),
        }
    end
    return entries, Battle.turnCursor or 0
end

-- 턴 순서와 적 목록을 다시 그린다 (소리 없음)
function M.RefreshLists(Battle)
    UI.RefreshTurnOrder(TurnEntries(Battle))
    local list = {}
    for i, e in ipairs(Battle.enemies or {}) do
        list[i] = {
            name   = e.name,
            hp     = e.hp,
            maxHp  = e.maxHp,
            intent = (Battle.activeEnemyIdx == i) and "공격 중" or (e.acted and "행동 완료" or nil),
        }
    end
    Present.OnEnemiesChanged(list, Battle.selectedEnemyIdx)
end

-- ============================================================================
-- 회피 격자: 격자는 하나뿐이므로 아직 타격 시각이 지나지 않은 가장 빠른 타격만 보여 준다.
-- 다음 타격의 예고가 먼저 와도 앞 타격의 시각이 지난 뒤에 바꾼다 (늦은 입력은 그 뒤에도 앞 타격에 적용된다).
-- ============================================================================
local function WarningPrompt(seq, h)
    if h.element == "fire" then
        return seq.allowVertical and "화염: 회피만 가능 [A / D / W / S]" or "화염: 회피만 가능 [A / D]"
    elseif h.element == "electric" then
        return "전기: 쳐내기만 가능 [E]"
    end
end

-- 적 턴 동안 매 프레임 부른다
function M.UpdateDodgeGrid(Battle)
    local seq = Battle.rtSeq
    if not seq or seq.finished then return end
    local nowMs = seq.clock:NowMs()
    for _, h in ipairs(seq.hits) do
        if not h.resolved and nowMs < h.timeMs then
            if h.warned and Battle.gridHitIdx ~= h.index then
                Battle.gridHitIdx = h.index
                Present.OnEnemyAttackWarning(h.cells, { is3D = seq.allowVertical, prompt = WarningPrompt(seq, h) })
            end
            return
        end
    end
end

-- Present.OnDefenseJudge는 격자를 숨긴다. 이미 다음 타격을 보여 주던 중이면 소리 없이 되살린다.
local function RestoreDodgeGrid(Battle)
    local seq = Battle.rtSeq
    local h = seq and Battle.gridHitIdx and seq.hits[Battle.gridHitIdx]
    if h and not h.resolved then
        UI.ShowDodgeGrid(h.cells, seq.allowVertical, WarningPrompt(seq, h))
    end
end

-- ============================================================================
-- 전투 이벤트 (Docs/JRPG_Contract.md 3장)
-- ============================================================================
local Handlers = {}

Handlers["Battle.Started"] = function(p)
    Present.OnBattleStart({ isBoss = p.isBoss })
    -- 보스 바에는 한 마리만 나오므로, 부하가 함께 나오면 여러 적 패널을 쓴다
    if p.isBoss and p.enemyCount > 1 then UI.SetEnemyMode(false) end
end

Handlers["Battle.TurnStarted"] = function(_, Battle)
    Present.OnTurnOrderChanged(TurnEntries(Battle))
end

-- 적중 연출은 실제로 맞는 순간에 M.AttackImpact가 튼다. 여기서는 판정만 알려 준다.
Handlers["Battle.AttackJudge"] = function(p)
    Present.OnAttackTimingEnd()
    if p.grade == "MISS" then
        Present.OnAttackJudge("MISS")
    else
        UI.ShowJudgePopup(p.grade)
    end
end

-- 피해 숫자는 DamageApplied에서 띄우므로 damage를 넘기지 않는다
Handlers["Battle.DefenseJudge"] = function(p, Battle)
    Present.OnDefenseJudge(p.result, {
        defender = HeroActor(p.targetSlots[1]),
        attacker = EnemyActor(Battle, Battle.activeEnemyIdx),
    })
    RestoreDodgeGrid(Battle)
end

Handlers["Battle.DamageApplied"] = function(p)
    if p.amount > 0 then
        Present.OnDamage(p.side == "ALLY" and "ally" or "enemy", p.slotIdx, p.amount, p.isHeal)
    end
end

function M.OnEvent(eventName, payload, Battle)
    local fn = Handlers[eventName]
    if fn then fn(payload, Battle) end
end

-- ============================================================================
-- 이벤트가 아닌 연출 시점
-- ============================================================================
M.AttackTimingStart = Present.OnAttackTimingStart

-- 공격이 실제로 맞는 순간 (PERFECT / GOOD)
function M.AttackImpact(Battle, grade, enemyIdx)
    Present.OnAttackJudge(grade, {
        attacker = HeroActor(Battle.activeSlot),
        target   = EnemyActor(Battle, enemyIdx),
    })
end

M.RhythmBeat = Present.OnRhythmBeat
M.RhythmEnd  = Present.OnRhythmEnd

-- 정밀사격: 차징부터 조준이 끝날 때까지. tierIdx는 SKILL_CONFIG.snipe.tiers의 번호(1~4)
function M.SnipeCharge(tierIdx, ratio, mult)
    for _, name in ipairs({ "TimingGreatZone", "TimingPerfectZone", "TimingGreatZoneWide", "TimingPerfectZoneWide" }) do
        UI.SetChildVisible(UI.W.Battle, name, false)   -- 정밀사격은 ChargeZone을 쓴다
    end
    UI.RefreshArcherCharge(true, tierIdx - 1, ratio, mult)
end

function M.SnipeEnd()
    UI.RefreshArcherCharge(false)
end

function M.MageSequence(Battle)
    local keys = {}
    for i, item in ipairs(Battle.qteSeq or {}) do keys[i] = item.label end
    UI.RefreshMageSequence(keys, Battle.qteIdx, Battle.qteTimer, Battle.qteDuration)
end

-- 입력 도중에 전투가 끊길 때 (디버그 승리)
function M.CancelInput()
    Present.OnAttackTimingEnd()
    Present.OnRhythmEnd()
    UI.RefreshArcherCharge(false)
end

-- 전투 화면을 떠날 때. Battle.Ended에서 부르면 마지막 피해 숫자와 승리 화면이 바로 지워진다.
M.Leave = Present.OnBattleEnd

return M
