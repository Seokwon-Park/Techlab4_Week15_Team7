-- 전투 (소유: A): 다수 적(1~3), 아군+적 속도순 턴, 파티 공용 AP, 실시간 연타 회피/쳐내기 판정, 파티 교체, 승패 처리

local S           = require("jrpg_session")
local Util        = require("jrpg_util")
local UI          = require("jrpg_ui")
local PartyData   = require("jrpg_data_party")
local EnemyData   = require("jrpg_data_enemy")
local BattleClock = require("jrpg_battle_clock")
local Judge       = require("jrpg_battle_judge")

local M = {}

-- 다른 모듈로 넘어가는 함수. jrpg_main.lua가 채운다.
--   EnterField(showWelcomeToast), EnterEndingCutscene(), EnterGameOver()
M.Flow = {}

local Actors, Run, W, SOUNDS = S.Actors, S.Run, UI.W, Util.SOUNDS
local AimCamera = Util.AimCamera
local SetBattleAnim = Util.SetBattleAnim
local SetChildText = UI.SetChildText
local SetChildVisible = UI.SetChildVisible
local SetChildSlider = UI.SetChildSlider
local SetTimingZoneVisual = UI.SetTimingZoneVisual
local ShowOnlyScreen = UI.ShowOnlyScreen
local ShowToast = UI.ShowToast
local GetHeroEffectiveAtk = S.GetHeroEffectiveAtk
local GetHeroEffectiveSpd = S.GetHeroEffectiveSpd
local ForEachAllHeroes = S.ForEachAllHeroes

local Battle = {}                -- 이번 전투의 상태. M.Start가 새로 만든다
local Listeners = {}             -- 이벤트 구독자 (B/D 연동용)

-- 기획서 3.1 / 3.2: 진화 단계에 따른 오디오/파티클 게이팅 (보스 예외 포함)
local function GetCurrentBossException()
    if not Battle or not Battle.enemies then return nil end
    local e = Battle.enemies[Battle.activeEnemyIdx or 0] or Battle.enemies[1]
    return e and e.bossException or nil
end

local function HasBattleFeature(featureKey)
    return S.HasEvoFeature(featureKey, GetCurrentBossException())
end

local function SafePlaySound(path, vol, pitch)
    if not HasBattleFeature("audio") then return end
    Util.SafePlaySound(path, vol, pitch)
end

local function SafePlayVFX(actor, pos, scale)
    if not HasBattleFeature("particle") then return end
    Util.SafePlayVFX(actor, pos, scale)
end

local function HasTelegraph(hit, key)
    if not hit or not hit.telegraph then return false end
    for _, t in ipairs(hit.telegraph) do
        if t == key then return true end
    end
    return false
end

local AP_CFG    = PartyData.AP_CONFIG    or { start = 1, max = 5, perfectGain = 1, parryGain = 1 }
local JUDGE_CFG = PartyData.JUDGE_CONFIG or {
    dodgeHalfMs = 150.0, parryHalfMs = 70.0,
    attackPerfectMs = 50.0, attackGoodMs = 120.0,
    inputLockMs = 300.0, minWarnLeadMs = 500.0,
    softSkillMult = 1.3, blindMult = 1.2,
    skillPerfectGrantsAp = false,
}
local SKILL_CFG = PartyData.SKILL_CONFIG or {}

-- 0.50 = 0ms(정확한 타격 시각). 슬라이더 0.36..0.64 ≈ ±156ms(회피), 0.44..0.56 ≈ ±67ms(쳐내기)
local REALTIME_TRACK_HALF_MS = 560.0

-- ============================================================================
-- 이벤트 버스 (Docs/JRPG_Contract.md 규약)
-- ============================================================================
function M.Subscribe(fn)
    if type(fn) ~= "function" then return end
    for _, existing in ipairs(Listeners) do
        if existing == fn then return end
    end
    table.insert(Listeners, fn)
end

function M.Unsubscribe(fn)
    for i = #Listeners, 1, -1 do
        if Listeners[i] == fn then
            table.remove(Listeners, i)
        end
    end
end

local function Emit(eventName, payload)
    for _, fn in ipairs(Listeners) do
        local ok, err = pcall(fn, eventName, payload)
        if not ok then print("[JRPG] 이벤트 처리 실패: " .. eventName .. " / " .. tostring(err)) end
    end
end

function M.GetBattleState()
    return Battle
end

-- ============================================================================
-- 3D 전투 배치 & 카메라 상수
-- ============================================================================
local SLOT_ACTORS = { "BattleHero_1", "BattleHero_2", "BattleHero_3" }
local SLOT_POSITIONS = {
    FVector(-3.10, -36.85, 0.0),  -- Slot 1: Center-left foreground
    FVector(-2.00, -39.20, 0.0),  -- Slot 2: Left flank midground
    FVector(-1.50, -33.75, 0.0),  -- Slot 3: Right flank midground
}
local SLOT_YAWS = { 19.0, 50.0, -31.0 }
local SUMMON_POS = FVector(-0.55, -37.25, 0.0)
local SUMMON_YAW = 32.0

local ENEMY_ACTORS = { "BattleEnemy", "BattleEnemy_2", "BattleEnemy_3" }
local BattleEnemyBasePos = FVector(1.20, -35.35, 0.0)
local BattleEnemyBaseYaw = 195.0

local ENEMY_FORMATION_POS = {
    [1] = {
        FVector(1.20, -35.35, 0.0),
    },
    [2] = {
        FVector(1.20, -36.55, 0.0),
        FVector(1.55, -34.15, 0.0),
    },
    [3] = {
        FVector(1.10, -37.15, 0.0),
        FVector(1.35, -35.35, 0.0),
        FVector(1.10, -33.55, 0.0),
    },
}

local BattleCamIntroStartPos    = FVector(-9.80, -36.90, 2.60)
local BattleCamIntroStartTarget = FVector(1.20,  -35.35, 0.85)
local BattleCamDefaultPos       = FVector(-8.50, -36.55, 2.30)
local BattleCamDefaultTarget    = FVector(1.20,  -35.35, 0.72)

local BattleSlotCamOffsets = {
    FVector(0.35, -0.15, -0.05),
    FVector(0.25, -0.65, -0.05),
    FVector(0.25,  0.55, -0.05),
}

-- ============================================================================
-- 기본 실시간 적 패턴 (EnemyData에 patterns 필드가 아직 없을 때 사용)
-- ============================================================================
local DEFAULT_PATTERNS = {
    tutorial = {
        {
            id = "tut_combo2",
            name = "훈련 2연타",
            targetRule = "random",
            warnLeadMs = 600,
            hits = {
                { timeMs = 950,  cells = "VERTICAL",   dmgMult = 0.85, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1750, cells = "HORIZONTAL", dmgMult = 1.00, telegraph = { "grid", "anim" }, element = "none" },
            },
        },
    },
    goblin = {
        {
            id = "goblin_slash2",
            name = "척후 2연 베기",
            targetRule = "random",
            warnLeadMs = 550,
            hits = {
                { timeMs = 850,  cells = "VERTICAL",   dmgMult = 0.75, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1500, cells = "HORIZONTAL", dmgMult = 0.90, telegraph = { "grid", "anim" }, element = "none" },
            },
        },
        {
            id = "goblin_flurry3",
            name = "난도질 3연타",
            targetRule = "random",
            warnLeadMs = 520,
            hits = {
                { timeMs = 800,  cells = "SINGLE",     dmgMult = 0.55, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1350, cells = "VERTICAL",   dmgMult = 0.65, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1950, cells = "ALL_CELLS",  dmgMult = 0.85, telegraph = { "grid", "anim" }, element = "none" },
            },
        },
    },
    knight = {
        {
            id = "knight_cleave2",
            name = "수문장 강타 2연",
            targetRule = "random",
            warnLeadMs = 550,
            hits = {
                { timeMs = 900,  cells = "HORIZONTAL", dmgMult = 0.90, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1600, cells = "ALL_CELLS",  dmgMult = 1.10, telegraph = { "grid", "anim" }, element = "none" },
            },
        },
        {
            id = "knight_cross3",
            name = "십자 참격 3연타",
            targetRule = "random",
            warnLeadMs = 520,
            hits = {
                { timeMs = 850,  cells = "VERTICAL",   dmgMult = 0.70, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1400, cells = "HORIZONTAL", dmgMult = 0.75, telegraph = { "grid", "anim" }, element = "none" },
                { timeMs = 1950, cells = "VERTICAL",   dmgMult = 0.95, telegraph = { "grid", "anim" }, element = "none" },
            },
        },
    },
    boss = {
        {
            id = "boss_abyss3",
            name = "심연의 3연참",
            targetRule = "random",
            warnLeadMs = 580,
            hits = {
                { timeMs = 900,  cells = "VERTICAL",   dmgMult = 0.75, telegraph = { "grid", "audio", "feint" }, element = "none" },
                { timeMs = 1520, cells = "HORIZONTAL", dmgMult = 0.85, telegraph = { "grid", "flash" },          element = "fire" },
                { timeMs = 2150, cells = "ALL_CELLS",  dmgMult = 1.05, telegraph = { "grid", "shadow" },         element = "electric" },
            },
        },
    },
    boss_aoe = {
        id = "boss_meteor3",
        name = "심연 메테오 3연타 (전체)",
        targetRule = "all_allies",
        warnLeadMs = 600,
        hits = {
            { timeMs = 900,  cells = "ALL_CELLS", dmgMult = 0.75, telegraph = { "grid", "shadow" }, element = "electric" },
            { timeMs = 1500, cells = "ALL_CELLS", dmgMult = 0.85, telegraph = { "grid", "flash" },  element = "none" },
            { timeMs = 2100, cells = "ALL_CELLS", dmgMult = 1.05, telegraph = { "grid", "audio" },  element = "electric" },
        },
    },
}

local DEFAULT_ENEMY_SPD = {
    tutorial = 10,
    goblin   = 13,
    knight   = 12,
    boss     = 14,
}

-- ============================================================================
-- 헬퍼: 액터 / 타겟 / 다수 적 / 공용 AP / 속도순 턴 큐
-- ============================================================================
local function GetEnemyActor(enemy)
    if enemy and enemy.actor and enemy.actor:IsValid() then
        return enemy.actor
    end
    return Actors.BattleEnemy
end

local function GetEnemyPos(enemy)
    if enemy and enemy.basePos then return enemy.basePos end
    return BattleEnemyBasePos
end

local function GetSelectedEnemy()
    if not Battle.enemies then return nil end
    local e = Battle.enemies[Battle.selectedEnemyIdx or 1]
    if e and e.hp > 0 then return e end
    for idx, cand in ipairs(Battle.enemies) do
        if cand.hp > 0 then
            Battle.selectedEnemyIdx = idx
            Emit("Battle.TargetChanged", { enemyIdx = idx })
            return cand
        end
    end
    return Battle.enemies[1]
end

local function GetActiveEnemy()
    if not Battle.enemies then return nil end
    if Battle.activeEnemyIdx and Battle.enemies[Battle.activeEnemyIdx] then
        return Battle.enemies[Battle.activeEnemyIdx]
    end
    return GetSelectedEnemy()
end

-- jrpg_ui.lua 하위 호환용: Battle.enemy / Battle.enemyHp를 현재 대상/행동 적과 동기화
local function SyncPrimaryEnemyAlias(preferActive)
    local e = preferActive and GetActiveEnemy() or GetSelectedEnemy()
    if not e and Battle.enemies then e = Battle.enemies[1] end
    Battle.enemy = e
    Battle.enemyHp = e and e.hp or 0
end

local function GetAliveEnemies()
    local out = {}
    if not Battle.enemies then return out end
    for idx, e in ipairs(Battle.enemies) do
        if e.hp > 0 then table.insert(out, idx) end
    end
    return out
end

local function AreAllEnemiesDead()
    return #GetAliveEnemies() == 0
end

local function GetBattleChoiceCam(slotIdx)
    local off = BattleSlotCamOffsets[slotIdx or 1] or FVector(0, 0, 0)
    local tgt = GetEnemyPos(GetSelectedEnemy())
    return BattleCamDefaultPos + off, FVector(tgt.x, tgt.y, 0.72)
end

local function Dir2DToPos(fromPos, toPos)
    local target = toPos or BattleEnemyBasePos
    local dx = target.x - fromPos.x
    local dy = target.y - fromPos.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return FVector(1, 0, 0) end
    return FVector(dx / len, dy / len, 0.0)
end

local function Dir2DToEnemy(fromPos, enemy)
    return Dir2DToPos(fromPos, GetEnemyPos(enemy or GetSelectedEnemy()))
end

local function SyncBattleSlotActorScale(slotIdx)
    local m = Run.party and Run.party[slotIdx]
    local actor = Actors[SLOT_ACTORS[slotIdx]]
    if not m or not actor or not actor:IsValid() then return end
    local s = 0.01 * m.scale
    pcall(function()
        actor:SetComponentRelativeScale("USkeletalMeshComponent", FVector(s, s, s))
    end)
    local g = actor:GetAnimGraph()
    if g then
        g:SetBool("IsDead", m.hp <= 0)
        g:SetBool("IsGuarding", false)
    end
end

local function GetSlotActor(slotIdx)
    return Actors[SLOT_ACTORS[slotIdx]]
end

local function GetActiveHero()
    return Run.party[Battle.activeSlot or 1]
end

local function GetAliveActiveSlots()
    local out = {}
    for i = 1, 3 do
        if Run.party[i] and Run.party[i].hp > 0 then table.insert(out, i) end
    end
    return out
end

local function HasAnyAliveReserve()
    for _, m in ipairs(Run.reserve) do
        if m.hp > 0 and S.IsHeroJoined(m) then return true end
    end
    return false
end

local function AddBattleAP(delta, reason)
    if not delta or delta == 0 then return 0 end
    local prev = Battle.ap or 0
    local maxAp = Battle.maxAp or AP_CFG.max or 5
    local nextAp = math.max(0, math.min(maxAp, prev + delta))
    Battle.ap = nextAp
    if nextAp ~= prev then
        Emit("Battle.ApChanged", {
            ap = nextAp,
            maxAp = maxAp,
            delta = nextAp - prev,
            reason = reason or "UNKNOWN",
        })
    end
    return nextAp - prev
end

-- 지금 걸려 있는 효과 전체를 보낸다 (걸릴 때, 라운드가 지날 때, 풀릴 때)
local function EmitBuffChanged()
    local buffs = {}
    if (Battle.softSkillTurns or 0) > 0 then
        table.insert(buffs, { id = "soft_skill", turns = Battle.softSkillTurns })
    end
    if (Battle.tauntTurns or 0) > 0 and Battle.tauntSlot then
        table.insert(buffs, { id = "taunt", turns = Battle.tauntTurns, slotIdx = Battle.tauntSlot })
    end
    if Battle.paladinBuff then
        table.insert(buffs, { id = "paladin", turns = Battle.paladinBuff.turns, slotIdx = Battle.paladinBuff.slot })
    end
    if (Battle.enemyBlindTurns or 0) > 0 then
        table.insert(buffs, { id = "enemy_blind", turns = Battle.enemyBlindTurns })
    end
    Emit("Battle.BuffChanged", { buffs = buffs })
end

local function EmitBattleEnded(outcome)
    local base = Battle.statBase or {}
    Emit("Battle.Ended", {
        outcome = outcome,
        encounterId = Battle.encounterId,
        isBoss = Battle.isBoss,
        unlockEvo = (outcome == "VICTORY") and Battle.unlockEvo or nil,
        stats = {
            rounds = Battle.round,
            parry = (Run.parryCount or 0) - (base.parry or 0),
            dodge = (Run.dodgeCount or 0) - (base.dodge or 0),
            damageTaken = (Run.totalDamageTaken or 0) - (base.damageTaken or 0),
        },
    })
end

-- jrpg_ui.lua 하위 호환용 아군 슬롯 정렬
local function GetSortedTurnSlots()
    local slots = { 1, 2, 3 }
    table.sort(slots, function(a, b)
        local ma, mb = Run.party[a], Run.party[b]
        local sa = GetHeroEffectiveSpd(ma)
        local sb = GetHeroEffectiveSpd(mb)
        if sa ~= sb then return sa > sb end
        return a < b
    end)
    return slots
end

-- Step 5 핵심: 아군(1~3) + 적(1~3) 혼합 속도순 턴 큐 생성 (동속 시 아군 우선)
local function BuildRoundTurnQueue()
    local q = {}
    for i = 1, 3 do
        local m = Run.party[i]
        if m and m.hp > 0 then
            table.insert(q, {
                side = "ALLY",
                slot = i,
                spd  = GetHeroEffectiveSpd(m),
                name = m.name,
            })
        end
    end
    for idx, e in ipairs(Battle.enemies or {}) do
        if e.hp > 0 then
            table.insert(q, {
                side     = "ENEMY",
                enemyIdx = idx,
                spd      = e.spd or 10,
                name     = e.name,
            })
        end
    end
    table.sort(q, function(a, b)
        if a.spd ~= b.spd then return a.spd > b.spd end
        if a.side ~= b.side then return a.side == "ALLY" end
        return (a.slot or a.enemyIdx or 0) < (b.slot or b.enemyIdx or 0)
    end)
    Battle.turnQueue = q
    Battle.turnCursor = 0
    return q
end

-- 다수 적 인스턴스 생성 (EnemyData.ENCOUNTER_DB가 있으면 우선 사용, 없으면 ENEMY_DB 기반 매핑)
local function MakeEnemyInstance(idx, tmpl, overrideName, overrideHpMult, overrideSpd, pos, actor)
    local maxHp = math.max(10, math.floor((tmpl.maxHp or 120) * (overrideHpMult or 1.0) + 0.5))
    local hasOwnPatterns = tmpl.patterns ~= nil and #tmpl.patterns > 0
    local patterns = hasOwnPatterns and tmpl.patterns or DEFAULT_PATTERNS[tmpl.id] or DEFAULT_PATTERNS.goblin
    local isBoss = tmpl.isBoss or tmpl.kind == "boss" or tmpl.kind == "final_boss"
    return {
        idx       = idx,
        id        = tmpl.id or "goblin",
        name      = overrideName or tmpl.name or "적",
        hp        = maxHp,
        maxHp     = maxHp,
        atk       = tmpl.atk or 18,
        spd       = overrideSpd or tmpl.spd or DEFAULT_ENEMY_SPD[tmpl.id] or 11,
        scale         = tmpl.scale or 1.0,
        isBoss        = isBoss,
        -- 프로토타입 보스의 2페이즈와 전체 메테오는 자기 패턴이 없는 보스에게만 쓴다
        usesPrototypePhase = isBoss and not hasOwnPatterns,
        -- kind가 없는 프로토타입 보스는 최종 보스로 본다
        isFinalBoss = tmpl.kind == "final_boss" or (isBoss and tmpl.kind == nil),
        unlockFeature = tmpl.unlockFeature,
        bossException = tmpl.bossException,
        actorName     = tmpl.actorName,
        acted     = false,
        patternIdx = 0,
        patterns  = patterns,
        patternSelect = tmpl.patternSelect or "cycle",
        basePos   = pos or BattleEnemyBasePos,
        actor     = actor,
    }
end

local function BuildEncounterEnemies(encounterId)
    local specs = {}
    local encounter = EnemyData.ENCOUNTER_DB and EnemyData.ENCOUNTER_DB[encounterId]
    if encounter then
        for _, eid in ipairs(encounter.enemies or {}) do
            local t = EnemyData.ENEMY_DB[eid]
            if t then
                table.insert(specs, { tmpl = t })
            else
                print(string.format("[JRPG] 조우 '%s'의 적 '%s'가 ENEMY_DB에 없습니다", encounterId, tostring(eid)))
            end
        end
    end
    if #specs == 0 then
        local base = EnemyData.ENEMY_DB[encounterId] or EnemyData.ENEMY_DB.goblin
        if encounterId == "goblin" then
            table.insert(specs, { tmpl = base, name = "정글 고블린 A", hpMult = 0.65, spd = 13 })
            table.insert(specs, { tmpl = base, name = "정글 고블린 B", hpMult = 0.65, spd = 11 })
        elseif encounterId == "knight" then
            local gob = EnemyData.ENEMY_DB.goblin or base
            table.insert(specs, { tmpl = base, name = "어둠의 수문장 기사", hpMult = 0.85, spd = 12 })
            table.insert(specs, { tmpl = gob,  name = "고블린 호위병",     hpMult = 0.65, spd = 14 })
        else
            table.insert(specs, { tmpl = base })
        end
    end

    local count = math.max(1, math.min(3, #specs))
    local positions = ENEMY_FORMATION_POS[count] or ENEMY_FORMATION_POS[1]
    local list = {}
    for i = 1, count do
        local sp = specs[i]
        local actor = Actors[ENEMY_ACTORS[i]]
        local e = MakeEnemyInstance(i, sp.tmpl, sp.name, sp.hpMult, sp.spd, positions[i], actor)
        table.insert(list, e)
    end
    return list
end

-- 패턴 선택: "cycle"(순서대로, 기본) | "random" | "hp_phase"(HP 비율이 hpMin 초과 hpMax 이하인 패턴만 순서대로)
local function PickPattern(e)
    local list = e.patterns
    if e.patternSelect == "random" then
        return list[math.random(1, #list)]
    end
    if e.patternSelect == "hp_phase" then
        local ratio = e.hp / math.max(1, e.maxHp)
        local usable = {}
        for _, p in ipairs(list) do
            if ratio > (p.hpMin or 0.0) and ratio <= (p.hpMax or 1.0) then table.insert(usable, p) end
        end
        if #usable > 0 then list = usable end
    end
    e.patternIdx = ((e.patternIdx or 0) % #list) + 1
    return list[e.patternIdx]
end

-- 대상 규칙: "random"(기본) | "lowest_hp" | "all_allies". 도발은 파티 전체 공격에만 듣지 않는다.
local function PickTargetSlots(pattern, alive)
    if pattern.targetRule == "all_allies" then return alive end
    if Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot then
        local tm = Run.party[Battle.tauntSlot]
        if tm and tm.hp > 0 then return { Battle.tauntSlot } end
    end
    if pattern.targetRule == "lowest_hp" then
        local best = alive[1]
        for _, slot in ipairs(alive) do
            if Run.party[slot].hp < Run.party[best].hp then best = slot end
        end
        return { best }
    end
    return { alive[math.random(1, #alive)] }
end

local function SyncEnemyActorsVisual()
    for i = 1, 3 do
        local actor = Actors[ENEMY_ACTORS[i]]
        local e = Battle.enemies and Battle.enemies[i]
        if actor and actor:IsValid() then
            if e then
                actor.Location = e.basePos
                actor.Rotation = FRotator(0, BattleEnemyBaseYaw, 0)
                local s = 0.01 * (e.scale or 1.0)
                pcall(function()
                    actor:SetComponentRelativeScale("USkeletalMeshComponent", FVector(s, s, s))
                end)
                SetBattleAnim(actor, "IsDead", e.hp <= 0)
                SetBattleAnim(actor, "IsVictory", false)
                SetBattleAnim(actor, "IsGuarding", false)
            else
                -- 미사용 적 슬롯은 화면 아래로 치움
                actor.Location = FVector(0, -36, -30.0)
            end
        end
    end
end

local function SyncSummonActorVisual()
    local sActor = Actors.BattleSummon
    if not sActor or not sActor:IsValid() then return end
    if Battle.summonTurns and Battle.summonTurns > 0 then
        sActor.Location = SUMMON_POS
        sActor.Rotation = FRotator(0, SUMMON_YAW, 0)
        SetBattleAnim(sActor, "IsDead", false)
    else
        sActor.Location = FVector(SUMMON_POS.x, SUMMON_POS.y, -30.0)
    end
end

local function PositionBattleTurnMarker(isEnemyTurn, hideMarker)
    local marker = Actors.BattleTurnMarker
    local light = Actors.BattleTurnLight
    local targetPos

    for i = 1, 3 do
        local m = Run.party[i]
        local a = GetSlotActor(i)
        if a and a:IsValid() then
            local stepFwd = (not hideMarker and not isEnemyTurn and i == Battle.activeSlot and m and m.hp > 0) and 0.55 or 0.0
            local dir = Dir2DToEnemy(SLOT_POSITIONS[i])
            a.Location = SLOT_POSITIONS[i] + FVector(dir.x * stepFwd, dir.y * stepFwd, 0.0)
            a.Rotation = FRotator(0, SLOT_YAWS[i] or 0.0, 0)
        end
    end
    SyncSummonActorVisual()

    if hideMarker then
        if marker and marker:IsValid() then marker.Location = FVector(0, -36, -20.0) end
        if light and light:IsValid() then light.Location = BattleEnemyBasePos + FVector(-1.2, 0.0, 3.6) end
        return
    end

    if isEnemyTurn then
        local ae = GetActiveEnemy()
        local ePos = GetEnemyPos(ae)
        targetPos = ePos + FVector(0, 0, (ae and ae.isBoss) and 3.8 or 2.8)
    else
        local slot = Battle.activeSlot or 1
        local base = SLOT_POSITIONS[slot]
        local dir = Dir2DToEnemy(base)
        targetPos = base + FVector(dir.x * 0.55, dir.y * 0.55, 2.75)
    end

    if marker and marker:IsValid() then marker.Location = targetPos end
    if light and light:IsValid() then light.Location = targetPos + FVector(0, 0, 0.5) end
end

-- ============================================================================
-- UI 갱신 (현재 main 위젯 + D의 Phase 2 위젯 동시 호환)
-- ============================================================================
local function SetProgressBarSafe(widget, childName, ratio)
    if not widget or not widget:IsValid() then return end
    local r = math.max(0.0, math.min(1.0, ratio or 0.0))
    local child = widget:Find(childName)
    if not child then return end
    local ok = pcall(function() child:SetPercent(r) end)
    if not ok then
        pcall(function() child:SetValue(r) end)
    end
end

local function SetDodgeGridVisual(cellsSet, visible)
    SetChildVisible(W.Battle, "DodgeGridPanel", visible)
    if not visible then return end
    local names = { UP = "DodgeCell_UP", DOWN = "DodgeCell_DOWN", LEFT = "DodgeCell_LEFT", CENTER = "DodgeCell_CENTER", RIGHT = "DodgeCell_RIGHT" }
    for key, wName in pairs(names) do
        SetChildVisible(W.Battle, wName, cellsSet and cellsSet[key] == true)
    end
end

local function RefreshBattleUI()
    local isEnemyTurn = (Battle.subState == "PRE_ENEMY" or Battle.subState == "ENEMY_REALTIME"
        or Battle.subState == "ENEMY_CHARGE" or Battle.subState == "BOSS_PHASE2")
    SyncPrimaryEnemyAlias(isEnemyTurn)

    local active = GetActiveHero()
    UI.RefreshBattle(Battle, active, GetSortedTurnSlots())

    local isIntro = (Battle.subState == "INTRO")
    local showCombatHud = not isIntro

    -- 기획서 5.1 / AGENTS.md 4장: 방어 명령, 아이템(포션) 없음 -> 버튼 숨김
    SetChildVisible(W.Battle, "BtnGuard", false)
    SetChildVisible(W.Battle, "BtnPotion", false)

    -- 1. 파티 공용 AP (기존 PartyApNum/Pip + D Phase 2 SharedApPanel 동시 갱신)
    local ap = Battle.ap or 0
    local maxAp = Battle.maxAp or AP_CFG.max or 5
    SetChildVisible(W.Battle, "SharedApPanel", showCombatHud)
    SetChildText(W.Battle, "SharedApNum", tostring(ap))
    for p = 1, 5 do
        SetChildVisible(W.Battle, "SharedApPip" .. p .. "_On", p <= ap)
    end
    for i = 1, 3 do
        local m = Run.party[i]
        local showAp = (m and m.hp > 0) and ap or 0
        SetChildText(W.Battle, "PartyApNum" .. i, tostring(showAp))
        SetChildText(W.Battle, "PartyMpText" .. i, string.format("AP %d/%d", ap, maxAp))
        for p = 1, 5 do
            SetChildVisible(W.Battle, string.format("PartyPip%d_%d_On", i, p), p <= showAp)
        end
    end

    -- 2. 아군+적 혼합 속도순 턴 큐 (기존 1..4 + D Phase 2 1..6 동시 갱신)
    local q = Battle.turnQueue or {}
    local curIdx = Battle.turnCursor or 0
    for qSlot = 1, 6 do
        local entry = q[qSlot]
        if entry then
            local isAlive, isActed, labelName
            if entry.side == "ALLY" then
                local m = Run.party[entry.slot]
                isAlive = m and m.hp > 0
                isActed = m and m.acted
                labelName = m and m.name or entry.name
            else
                local e = Battle.enemies and Battle.enemies[entry.enemyIdx]
                isAlive = e and e.hp > 0
                isActed = e and e.acted
                labelName = e and e.name or entry.name
            end
            local isCurrent = (not isIntro) and (qSlot == curIdx) and isAlive
            local sideTag = (entry.side == "ENEMY") and "[적] " or ""
            local txt
            if not isAlive then
                txt = "✖ " .. sideTag .. labelName
            elseif isCurrent then
                txt = string.format("▶ %s%s (%d)", sideTag, labelName, entry.spd)
            elseif isActed then
                txt = "✔ " .. sideTag .. labelName
            else
                txt = string.format("%d. %s%s (%d)", qSlot, sideTag, labelName, entry.spd)
            end
            SetChildText(W.Battle, "TurnQueueTxt" .. qSlot, txt)
            SetChildVisible(W.Battle, "TurnQueueActive" .. qSlot, isCurrent)
            SetChildVisible(W.Battle, "TurnQueueBg" .. qSlot, true)
        else
            SetChildText(W.Battle, "TurnQueueTxt" .. qSlot, "")
            SetChildVisible(W.Battle, "TurnQueueActive" .. qSlot, false)
            SetChildVisible(W.Battle, "TurnQueueBg" .. qSlot, false)
        end
    end

    -- 3. 다수 적 표시 (상단 대표 바 + D Phase 2 MultiEnemyPanel 1..3)
    local enemies = Battle.enemies or {}
    local selIdx = Battle.selectedEnemyIdx or 1
    local primary = Battle.enemy
    if primary then
        local multiPrefix = (#enemies > 1) and string.format("[대상 %d/%d · ←/→ 전환] ", selIdx, #enemies) or ""
        local phaseTag = (primary.isBoss and Battle.bossPhase == 2) and " · 광폭화" or ""
        SetChildText(W.Battle, "EnemyName", multiPrefix .. primary.name .. phaseTag)
        SetChildText(W.Battle, "EnemyHpText", string.format("HP  %d / %d", primary.hp, primary.maxHp))
        SetChildSlider(W.Battle, "EnemyHpBar", primary.hp / math.max(1, primary.maxHp))
        if #enemies > 1 then
            local parts = {}
            for i, e in ipairs(enemies) do
                local mark = (e.hp <= 0) and "✖" or ((i == selIdx) and "▶" or " ")
                table.insert(parts, string.format("%s[%d]%s(%d/%d)", mark, i, e.name, e.hp, e.maxHp))
            end
            SetChildText(W.Battle, "EnemyIntentText", table.concat(parts, "  |  "))
        end
    end

    SetChildVisible(W.Battle, "MultiEnemyPanel", showCombatHud and (#enemies > 1))
    for i = 1, 3 do
        local e = enemies[i]
        if e then
            SetChildVisible(W.Battle, "EnemySlot" .. i, true)
            SetChildVisible(W.Battle, "EnemySelected" .. i, (i == selIdx) and (e.hp > 0))
            SetChildText(W.Battle, "EnemyName" .. i, (e.hp <= 0 and "✖ " or "") .. e.name)
            SetChildText(W.Battle, "EnemyHpText" .. i, string.format("%d / %d", e.hp, e.maxHp))
            SetProgressBarSafe(W.Battle, "EnemyHpBar" .. i, e.hp / math.max(1, e.maxHp))
        else
            SetChildVisible(W.Battle, "EnemySlot" .. i, false)
        end
    end

    -- 4. 커맨드 메뉴 라벨 (AP 소모 표시 + 대상 안내)
    if active then
        local effAtk = GetHeroEffectiveAtk(active)
        local effSpd = GetHeroEffectiveSpd(active)
        SetChildText(W.Battle, "CommandTitle",
            string.format("%s (%s) · 공용 AP %d/%d · ATK %d / SPD %d",
                active.name, active.job, ap, maxAp, effAtk, effSpd))
        local apCost1 = active.apCost or 2
        SetChildText(W.Battle, "LblSkill",
            string.format("[2]  %s  (AP %d)", active.skillName, apCost1))
        if active.skill2Name then
            local apCost2 = active.skill2ApCost or 3
            SetChildVisible(W.Battle, "BtnSkill2", true)
            SetChildText(W.Battle, "LblSkill2",
                string.format("[3 / E]  %s  (AP %d)", active.skill2Name, apCost2))
        else
            SetChildVisible(W.Battle, "BtnSkill2", false)
        end
        SetChildText(W.Battle, "LblSwitch",
            string.format("[5 / Q]  파티원 교체 (턴 소모 · 대기 %d인)", #Run.reserve))
    end

    -- 5. 성기사 강화 / 실명 버프 스트립 반영
    if showCombatHud then
        local extraBuffs = {}
        if Battle.softSkillTurns and Battle.softSkillTurns > 0 then
            table.insert(extraBuffs, string.format("✨ 소프트 스킬 (×1.3 · %dR)", Battle.softSkillTurns))
        end
        if Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot then
            local tm = Run.party[Battle.tauntSlot]
            if tm and tm.hp > 0 then
                table.insert(extraBuffs, string.format("🛡 %s 도발 (%dR)", tm.name, Battle.tauntTurns))
            end
        end
        if Battle.paladinBuff and Battle.paladinBuff.turns > 0 then
            local pm = Run.party[Battle.paladinBuff.slot]
            if pm and pm.hp > 0 then
                table.insert(extraBuffs, string.format("⚜ %s 강화 (%dR)", pm.name, Battle.paladinBuff.turns))
            end
        end
        if Battle.enemyBlindTurns and Battle.enemyBlindTurns > 0 then
            table.insert(extraBuffs, string.format("☀ 적 실명 (회피·쳐내기 ×1.2 · %dR)", Battle.enemyBlindTurns))
        end
        if #extraBuffs > 0 then
            SetChildText(W.Battle, "BattleBuffText", table.concat(extraBuffs, "   |   "))
            SetChildVisible(W.Battle, "BattleBuffText", true)
        end
    end
end

local function RefreshQteUI()
    UI.RefreshQte(Battle, GetActiveHero())
end

local function SetBattleBanner(txt, duration)
    if txt and txt ~= "" then
        SetChildText(W.Battle, "BattleBanner", txt)
        SetChildVisible(W.Battle, "BannerPanel", true)
        Battle.bannerTimer = duration or 1.4
    else
        SetChildVisible(W.Battle, "BannerPanel", false)
        Battle.bannerTimer = 0
    end
end

-- ============================================================================
-- 타겟 선택 (다수 적)
-- ============================================================================
function M.SelectTarget(enemyIdx)
    if S.State ~= "BATTLE" or not Battle.enemies then return end
    local e = Battle.enemies[enemyIdx]
    if not e or e.hp <= 0 then return end
    if Battle.selectedEnemyIdx == enemyIdx then return end
    Battle.selectedEnemyIdx = enemyIdx
    SyncPrimaryEnemyAlias(false)
    SafePlaySound(SOUNDS.step, 0.35, 1.35)
    Emit("Battle.TargetChanged", { enemyIdx = enemyIdx })
    if Battle.subState == "PLAYER_CHOICE" then
        local camPos, camTgt = GetBattleChoiceCam(Battle.activeSlot)
        AimCamera(Actors.BattleCamera, camPos, camTgt)
    end
    RefreshBattleUI()
end

function M.CycleTarget(delta)
    if S.State ~= "BATTLE" or not Battle.enemies or #Battle.enemies <= 1 then return end
    local n = #Battle.enemies
    local cur = Battle.selectedEnemyIdx or 1
    for step = 1, n do
        local cand = ((cur - 1 + step * (delta >= 0 and 1 or -1)) % n) + 1
        if Battle.enemies[cand] and Battle.enemies[cand].hp > 0 then
            M.SelectTarget(cand)
            return
        end
    end
end

-- ============================================================================
-- 턴 전환 & 라운드 관리
-- ============================================================================
local BeginPlayerChoice, BeginEnemyTurn, AdvanceTurn, StartNewRound, CheckPostDamageFlow

BeginPlayerChoice = function(showCutIn)
    Battle.subState = "PLAYER_CHOICE"
    Battle.activeEnemyIdx = nil
    Battle.usedPaladinExtraAttack = false
    GetSelectedEnemy() -- 생존한 적 자동 보정
    local active = GetActiveHero()
    if active then
        active.guarding = false
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", false)
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", false)
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsRunning", false)
    end
    SetChildVisible(W.Battle, "CommandPanel", true)
    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "QtePanel", false)
    SetChildVisible(W.Battle, "SwapPanel", false)
    SetDodgeGridVisual(nil, false)
    PositionBattleTurnMarker(false, false)
    local camPos, camTgt = GetBattleChoiceCam(Battle.activeSlot)
    AimCamera(Actors.BattleCamera, camPos, camTgt)
    if showCutIn and active then
        SetBattleBanner(active.display .. "의 턴", 0.85)
    end
    Emit("Battle.TurnStarted", {
        side = "ALLY",
        slotIdx = Battle.activeSlot,
        actorId = active and active.id,
        turnQueue = Battle.turnQueue,
        round = Battle.round,
    })
    RefreshBattleUI()
end

AdvanceTurn = function()
    if AreAllEnemiesDead() then
        CheckPostDamageFlow(false)
        return
    end
    local q = Battle.turnQueue or {}
    local idx = (Battle.turnCursor or 0) + 1
    while idx <= #q do
        local entry = q[idx]
        if entry.side == "ALLY" then
            local m = Run.party[entry.slot]
            if m and m.hp > 0 and not m.acted then
                Battle.turnCursor = idx
                Battle.activeSlot = entry.slot
                local targetHint = (#(Battle.enemies or {}) > 1) and " | [←/→/Tab] 대상 전환" or ""
                Battle.log1 = string.format("다음 턴: %s! (공용 AP %d/%d)%s",
                    m.display, Battle.ap or 0, Battle.maxAp or 5, targetHint)
                Battle.log2 = string.format("고유 스킬: %s (%s · AP %d)", m.skillName, m.skillDesc, m.apCost or 2)
                BeginPlayerChoice(true)
                return
            end
        elseif entry.side == "ENEMY" then
            local e = Battle.enemies and Battle.enemies[entry.enemyIdx]
            if e and e.hp > 0 and not e.acted then
                Battle.turnCursor = idx
                Battle.activeEnemyIdx = entry.enemyIdx
                Battle.subState = "PRE_ENEMY"
                Battle.stateTimer = 0.55
                SetChildVisible(W.Battle, "CommandPanel", false)
                PositionBattleTurnMarker(true, false)
                SetBattleBanner("⚔ 적의 턴 :  " .. e.name .. " ⚔", 0.75)
                Emit("Battle.TurnStarted", {
                    side = "ENEMY",
                    slotIdx = entry.enemyIdx,
                    actorId = e.id,
                    turnQueue = q,
                    round = Battle.round,
                })
                RefreshBattleUI()
                return
            end
        end
        idx = idx + 1
    end

    -- 이번 라운드 모든 생존 유닛이 행동 완료 -> 다음 라운드 시작
    StartNewRound()
end

StartNewRound = function()
    Battle.round = (Battle.round or 1) + 1
    local hadBuff = (Battle.softSkillTurns or 0) > 0 or (Battle.tauntTurns or 0) > 0
        or Battle.paladinBuff ~= nil or (Battle.enemyBlindTurns or 0) > 0
    if Battle.softSkillTurns and Battle.softSkillTurns > 0 then
        Battle.softSkillTurns = Battle.softSkillTurns - 1
    end
    if Battle.tauntTurns and Battle.tauntTurns > 0 then
        Battle.tauntTurns = Battle.tauntTurns - 1
        if Battle.tauntTurns <= 0 then Battle.tauntSlot = nil end
    end
    if Battle.summonTurns and Battle.summonTurns > 0 then
        Battle.summonTurns = Battle.summonTurns - 1
        if Battle.summonTurns <= 0 then
            Battle.summonPower = 0
            SyncSummonActorVisual()
        end
    end
    if Battle.paladinBuff and Battle.paladinBuff.turns > 0 then
        Battle.paladinBuff.turns = Battle.paladinBuff.turns - 1
        if Battle.paladinBuff.turns <= 0 then Battle.paladinBuff = nil end
    end
    if Battle.enemyBlindTurns and Battle.enemyBlindTurns > 0 then
        Battle.enemyBlindTurns = Battle.enemyBlindTurns - 1
    end
    if hadBuff then EmitBuffChanged() end

    for i = 1, 3 do
        local m = Run.party[i]
        m.acted = false
        m.guarding = false
        SetBattleAnim(GetSlotActor(i), "IsGuarding", false)
    end
    for _, e in ipairs(Battle.enemies or {}) do
        e.acted = false
    end

    BuildRoundTurnQueue()
    Battle.log1 = string.format("ROUND %d 시작! (아군+적 속도순 턴)", Battle.round)
    Battle.log2 = string.format("파티 공용 AP: %d / %d", Battle.ap or 0, Battle.maxAp or 5)
    AdvanceTurn()
end

-- ============================================================================
-- 파티원 교체 (전투 중 교체는 턴 1회 소모, 개인 버프 해제)
-- ============================================================================
local function OpenReserveSwapMenu()
    if S.State ~= "BATTLE" or Battle.subState ~= "PLAYER_CHOICE" or S.HelpOpen then return end
    Battle.subState = "SWAP_MENU"
    S.InputLock = 0.16
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetChildVisible(W.Battle, "SwapPanel", true)
    UI.RefreshSwapPanel(GetActiveHero())
    -- 미합류 직업은 교체 목록에서 숨김
    for r = 1, 3 do
        local res = Run.reserve[r]
        local joined = res and S.IsHeroJoined(res) or false
        SetChildVisible(W.Battle, "BtnSwapReserve" .. r, joined)
        if not joined then
            SetChildText(W.Battle, "SwapResName" .. r, string.format("[%d] (미합류)", r))
            SetChildText(W.Battle, "SwapResSkill" .. r, "아직 합류하지 않은 동료")
        end
    end
    SafePlaySound(SOUNDS.step, 0.4, 1.2)
end

function M.CloseReserveSwapMenu()
    if S.State ~= "BATTLE" or Battle.subState ~= "SWAP_MENU" then return end
    Battle.subState = "PLAYER_CHOICE"
    S.InputLock = 0.16
    SetChildVisible(W.Battle, "SwapPanel", false)
    SetChildVisible(W.Battle, "CommandPanel", true)
    SafePlaySound(SOUNDS.step, 0.35, 0.9)
end

function M.ConfirmReserveSwap(reserveIdx)
    if S.State ~= "BATTLE" or Battle.subState ~= "SWAP_MENU" or S.HelpOpen then return end
    local incoming = Run.reserve[reserveIdx]
    if not incoming or not S.IsHeroJoined(incoming) then
        SetBattleBanner("아직 합류하지 않은 동료입니다!", 1.0)
        SafePlaySound(SOUNDS.step, 0.35, 0.7)
        return
    end
    if incoming.hp <= 0 then
        SetBattleBanner(incoming.display .. "는 전투불능 상태라 출전할 수 없습니다!", 1.1)
        SafePlaySound(SOUNDS.step, 0.35, 0.7)
        return
    end

    local slotIdx = Battle.activeSlot
    local outgoing = Run.party[slotIdx]
    outgoing.guarding = false

    Battle.swapSlot = slotIdx
    Battle.swapReserveIdx = reserveIdx
    Battle.swapOutgoing = outgoing
    Battle.swapIncoming = incoming
    Battle.subState = "SWAP_OUT"
    Battle.swapDur = 0.40
    Battle.stateTimer = Battle.swapDur
    S.InputLock = 0.25

    SetChildVisible(W.Battle, "SwapPanel", false)
    SetChildVisible(W.Battle, "CommandPanel", false)

    local heroActor = GetSlotActor(slotIdx)
    if heroActor and heroActor:IsValid() then
        heroActor.Rotation = FRotator(0, (SLOT_YAWS[slotIdx] or 0.0) + 180.0, 0)
        SetBattleAnim(heroActor, "IsGuarding", false)
        SetBattleAnim(heroActor, "IsRunning", true)
    end
    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slotIdx] + FVector(0, 0, 1.0), 1.3)
    SafePlaySound(SOUNDS.step, 0.7, 1.1)
    Battle.log1 = string.format("🔄 [%s] 전장 이탈 중... → 신규 [%s] 투입 준비!", outgoing.display, incoming.display)
    Battle.log2 = "파티원 교체 진행 중 (이번 턴 소모)"
    SetBattleBanner(string.format("🔄 %s 퇴장  →  %s 투입!", outgoing.name, incoming.name), 1.2)
    RefreshBattleUI()
end

-- ============================================================================
-- 데미지 적용 / 승패 / 보스 페이즈2 / 수호령 협동타
-- ============================================================================
local function ApplyDamageToEnemy(enemy, dmg, sourceLabel)
    if not enemy or enemy.hp <= 0 then return 0 end
    local dealt = math.max(1, math.floor(dmg))
    enemy.hp = math.max(0, enemy.hp - dealt)
    Emit("Battle.DamageApplied", {
        side = "ENEMY",
        slotIdx = enemy.idx,
        amount = dealt,
        isHeal = false,
        isCounter = (sourceLabel == "PARRY_COUNTER"),
        isDead = (enemy.hp <= 0),
    })
    if enemy.hp <= 0 then
        SetBattleAnim(GetEnemyActor(enemy), "IsDead", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(enemy) + FVector(0, 0, 1.5), 2.2)
        -- 선택된 적이 쓰러졌으면 살아있는 다음 적으로 자동 타겟 전환
        if Battle.selectedEnemyIdx == enemy.idx then
            GetSelectedEnemy()
        end
    else
        SetBattleAnim(GetEnemyActor(enemy), "DoHit", true)
    end
    return dealt
end

CheckPostDamageFlow = function(allowSummonFollowup)
    if AreAllEnemiesDead() then
        Battle.subState = "VICTORY"
        Battle.stateTimer = 1.75
        for _, e in ipairs(Battle.enemies or {}) do
            SetBattleAnim(GetEnemyActor(e), "IsDead", true)
        end
        for i = 1, 3 do
            if Run.party[i].hp > 0 then SetBattleAnim(GetSlotActor(i), "IsVictory", true) end
        end
        local isBoss = Battle.isBoss
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.6), 2.5)
        StartCameraShake(isBoss and 1.2 or 0.45)
        SafePlaySound(SOUNDS.heavy, 0.8, 1.1)
        Battle.log1 = "모든 적을 물리쳤다!! VICTORY!!"
        Battle.log2 = isBoss and "보스 격파! 원정대 전원 완전 회복!" or "전투 승리! 쓰러진 동료가 HP 1로 복귀합니다."
        SetBattleBanner(Battle.isFinalBoss and "🏆 FINAL BOSS DEFEATED!! 🏆" or "✨ VICTORY!! ✨", 1.7)
        EmitBattleEnded("VICTORY")
        RefreshBattleUI()
        return
    end

    -- 보스 페이즈 2 전환 체크
    for _, e in ipairs(Battle.enemies or {}) do
        if e.usesPrototypePhase and e.hp > 0 and Battle.bossPhase == 1 and e.hp <= math.floor(e.maxHp * 0.5) then
            Battle.bossPhase = 2
            Battle.subState = "BOSS_PHASE2"
            Battle.stateTimer = 1.65
            PositionBattleTurnMarker(true, false)
            SetBattleAnim(GetEnemyActor(e), "DoSkill", true)
            SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(e) + FVector(0, 0, 1.8), 2.8)
            StartCameraShake(1.6)
            StartHitStop(0.16, 0.10)
            StartCameraFade(0.55, 0.0, 0.7, 0.85, 0.05, 0.08, false)
            SafePlaySound(SOUNDS.heavy, 0.95, 0.65)
            AimCamera(Actors.BattleCamera, FVector(-3.8, -36.2, 1.55), GetEnemyPos(e) + FVector(0.0, 0.0, 1.95))
            Battle.log1 = "심연의 군주가 분노로 포효한다! 🔥 BOSS PHASE 2 각성!!"
            Battle.log2 = "공격력 상승 + 전체 공격 메테오 패턴 해금!"
            SetBattleBanner("🔥 BOSS PHASE 2 · 심연 각성!! 🔥", 1.6)
            RefreshBattleUI()
            return
        end
    end

    -- 정환 코치님 수호령 소환 중이면 아군 공격 후 협동 추격타 발동
    if allowSummonFollowup and Battle.summonTurns and Battle.summonTurns > 0 then
        local targetEnemy = GetSelectedEnemy()
        if targetEnemy and targetEnemy.hp > 0 then
            Battle.subState = "SUMMON_FOLLOWUP"
            Battle.stateTimer = 0.72
            Battle.summonApplied = false
            Battle.summonTargetIdx = targetEnemy.idx
            Battle.summonDmg = 16 + (Battle.summonPower or 1) * 9 + math.random(-2, 3)
            SyncSummonActorVisual()
            SetBattleAnim(Actors.BattleSummon, "DoAttack", true)
            AimCamera(Actors.BattleCamera, FVector(-5.2, -38.4, 2.00), GetEnemyPos(targetEnemy) + FVector(0.0, 0.0, 1.25))
            Battle.log1 = string.format("👻 그림자 수호령의 협동 추격!! %s에게 추가 %d 데미지!", targetEnemy.name, Battle.summonDmg)
            Battle.log2 = string.format("수호령 유지 남은 턴: %d턴", Battle.summonTurns)
            SetBattleBanner(string.format("👻 수호령 협동 추격! (-%d)", Battle.summonDmg), 0.95)
            RefreshBattleUI()
            return
        end
    end

    AdvanceTurn()
end

-- ============================================================================
-- 아군 공격 실행 / QTE / 회복 (전투 중 부활 없음)
-- ============================================================================
local function ExecutePlayerDamage(mult, gradeLabel, customBaseDmg, isRangedSpell)
    local active = GetActiveHero()
    local targetEnemy = GetSelectedEnemy()
    if not active or not targetEnemy then
        AdvanceTurn()
        return
    end
    local isSkill = (Battle.pendingAction == "SKILL")
    local effAtk = GetHeroEffectiveAtk(active)
    local baseDmg = customBaseDmg or (isSkill and math.floor(effAtk * active.skillMult) or effAtk)
    local variance = math.random(-2, 3)
    local finalDmg = math.max(1, math.floor((baseDmg + variance) * mult))

    Battle.subState = "PLAYER_ACTION"
    Battle.stateTimer = 0.85
    Battle.actionApplied = false
    Battle.pendingDamage = finalDmg
    Battle.pendingTargetEnemyIdx = targetEnemy.idx
    Battle.pendingGrade = gradeLabel
    Battle.pendingIsSkill = isSkill
    Battle.pendingRanged = isRangedSpell or false
    active.acted = true

    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "QtePanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), isSkill and "DoSkill" or "DoAttack", true)
    AimCamera(Actors.BattleCamera, FVector(-4.6, -38.8, 2.05), GetEnemyPos(targetEnemy) + FVector(0.0, 0.0, 1.35))

    Battle.log1 = string.format("[%s] %s! %s에게 %d 데미지!",
        active.name, isSkill and active.skillName or "공격", targetEnemy.name, finalDmg)
    Battle.log2 = string.format("판정: %s  |  공용 AP: %d/%d", gradeLabel, Battle.ap or 0, Battle.maxAp or 5)
    SetBattleBanner(active.name .. " · " .. gradeLabel .. string.format(" (-%d)", finalDmg), 1.15)
    RefreshBattleUI()
end

local function PickNextQteKey()
    local prevKey = Battle.qteCurrent and Battle.qteCurrent.key or ""
    local choice = PartyData.QTE_KEY_POOL[math.random(1, #PartyData.QTE_KEY_POOL)]
    local tries = 0
    while choice.key == prevKey and tries < 6 do
        choice = PartyData.QTE_KEY_POOL[math.random(1, #PartyData.QTE_KEY_POOL)]
        tries = tries + 1
    end
    Battle.qteCurrent = choice
    SetChildText(W.Battle, "QteKeyText", choice.label)
end

-- 기획서 5.1 / AGENTS.md 4장: 전투 중 부활 없음 — 살아있는 아군만 회복
local function ExecutePartyHealSkill(active, mult, skillTitle)
    active.acted = true
    Run.totalTurns = Run.totalTurns + 1
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
    for i = 1, 3 do
        local m = Run.party[i]
        if m and m.hp > 0 then
            local before = m.hp
            m.hp = math.min(m.maxHp, m.hp + math.floor(m.maxHp * (mult or 0.45)))
            Emit("Battle.DamageApplied", {
                side = "ALLY",
                slotIdx = i,
                amount = m.hp - before,
                isHeal = true,
                isCounter = false,
                isDead = false,
            })
            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.4), 1.6)
        end
    end
    SafePlaySound(SOUNDS.chime, 0.85, 1.35)
    Battle.log1 = string.format("[%s] %s 발동! 생존 아군 전원 회복!", active.name, skillTitle)
    Battle.log2 = string.format("공용 AP: %d/%d · 다음 턴으로 넘어갑니다...", Battle.ap or 0, Battle.maxAp or 5)
    SetBattleBanner(string.format("💚 %s · %s (생존 전원 회복!) 💚", active.name, skillTitle), 1.25)
    RefreshBattleUI()
    Battle.subState = "POST_SUPPORT"
    Battle.stateTimer = 0.85
end

-- 성기사 강화 버프 조회 (6.5)
local function GetPaladinBuffForSlot(slotIdx)
    local b = Battle.paladinBuff
    if b and b.turns and b.turns > 0 and b.slot == slotIdx then
        return b
    end
    return nil
end

-- 성기사 강화(파티클 x1.3, 3D 전체 공격)를 반영한 아군 피해 적용
local function ApplyHeroDamageWithBuffs(slotIdx, primaryEnemy, baseDmg, sourceLabel, forceAoe)
    if not primaryEnemy then return 0 end
    local pBuff = GetPaladinBuffForSlot(slotIdx)
    local pCfg = SKILL_CFG.paladinBuff or {}
    local dmg = math.max(1, math.floor(baseDmg))
    if pBuff and pBuff.hasParticle then
        dmg = math.max(1, math.floor(dmg * (pCfg.particleDmgMult or 1.3) + 0.5))
    end

    local doAoe = forceAoe or (pBuff and pBuff.has3D)
    local totalDealt = 0
    if doAoe then
        local primMult = forceAoe and 1.0 or (pCfg.aoePrimaryMult or 1.0)
        local splashMult = forceAoe and 1.0 or (pCfg.aoeSplashMult or 0.6)
        for _, e in ipairs(Battle.enemies or {}) do
            if e.hp > 0 then
                local m = (e.idx == primaryEnemy.idx) and primMult or splashMult
                local d = math.max(1, math.floor(dmg * m + 0.5))
                totalDealt = totalDealt + ApplyDamageToEnemy(e, d, sourceLabel)
            end
        end
    else
        totalDealt = ApplyDamageToEnemy(primaryEnemy, dmg, sourceLabel)
    end
    return totalDealt
end

-- 성기사 강화(6.5) 대상 확정
local function ConfirmPaladinBuffTarget(targetSlot)
    if S.State ~= "BATTLE" or Battle.subState ~= "PALADIN_TARGET" then return end
    local target = Run.party[targetSlot]
    local active = GetActiveHero()
    if not target or target.hp <= 0 or not active then
        SetBattleBanner("생존한 아군을 선택하세요!", 1.0)
        SafePlaySound(SOUNDS.step, 0.35, 0.7)
        return
    end

    local apCost = active.apCost or 2
    if (Battle.ap or 0) < apCost then
        SetBattleBanner(string.format("공용 AP가 부족합니다! (필요 AP: %d)", apCost), 1.1)
        Battle.subState = "PLAYER_CHOICE"
        SetChildVisible(W.Battle, "CommandPanel", true)
        return
    end
    AddBattleAP(-apCost, "PALADIN_BUFF")

    local pCfg = SKILL_CFG.paladinBuff or {}
    local evo = S.GetEvoStage()
    local has3D       = S.HasEvoFeature("3d")
    local hasAnim     = S.HasEvoFeature("anim")
    local hasLight    = S.HasEvoFeature("light")
    local hasParticle = S.HasEvoFeature("particle")

    Battle.paladinBuff = {
        slot        = targetSlot,
        turns       = pCfg.durationRounds or 2,
        has3D       = has3D,
        hasAnim     = hasAnim,
        hasLight    = hasLight,
        hasParticle = hasParticle,
    }
    if hasLight then
        Battle.enemyBlindTurns = pCfg.blindRounds or 2
    end

    active.acted = true
    Run.totalTurns = Run.totalTurns + 1
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[targetSlot] + FVector(0, 0, 1.5), 2.1)
    SafePlaySound(SOUNDS.chime, 0.85, 1.3)
    StartCameraShake(0.32)

    local effects = {}
    if has3D then table.insert(effects, "전체공격") end
    if hasAnim then table.insert(effects, "기본공격 2회") end
    if hasLight then table.insert(effects, "적 실명(×1.2)") end
    if hasParticle then table.insert(effects, "피해×1.3") end
    local effStr = (#effects > 0) and table.concat(effects, " + ") or "기본 축복"

    Battle.log1 = string.format("⚜ [%s] 강화 → [%s]! (2라운드: %s)", active.name, target.name, effStr)
    Battle.log2 = string.format("현재 진화 단계: %d | 공용 AP %d/%d", evo, Battle.ap or 0, Battle.maxAp or 5)
    SetBattleBanner(string.format("⚜ %s 강화! (%s)", target.name, effStr), 1.3)
    EmitBuffChanged()
    RefreshBattleUI()
    Battle.subState = "POST_SUPPORT"
    Battle.stateTimer = 0.90
end

-- ============================================================================
-- 명령 실행 (공용 AP 소비, 방어/포션 제거, 6장 직업별 기술)
-- ============================================================================
function M.TriggerCommand(cmd)
    if S.State ~= "BATTLE" or Battle.subState ~= "PLAYER_CHOICE" or S.HelpOpen then return end
    local active = GetActiveHero()
    if not active then return end

    -- 기획서 5.1: 방어 명령, 아이템(포션) 없음
    if cmd == "GUARD" or cmd == "POTION" then return end

    if cmd == "SWITCH" then
        OpenReserveSwapMenu()
        return
    end

    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local targetEnemy = GetSelectedEnemy()

    if cmd == "ATTACK" then
        Battle.pendingAction = "ATTACK"
        Battle.subState = "TIMING_INPUT"
        Battle.timingPos = 0.05
        Battle.timingSpeed = ((targetEnemy and targetEnemy.isBoss) and 1.35 or 1.15) * (hasSoftSkill and 0.86 or 1.0)
        S.InputLock = 0.16
        SetChildVisible(W.Battle, "CommandPanel", false)
        SetChildVisible(W.Battle, "TimingPanel", true)
        SetTimingZoneVisual(hasSoftSkill)
        SetChildText(W.Battle, "TimingPrompt",
            string.format("⚡ [%s] 일반 공격 → %s! 황금 구간 [SPACE/클릭] (PERFECT 시 AP +1!)%s",
                active.name, targetEnemy and targetEnemy.name or "적", hasSoftSkill and " (소프트 스킬 완화!)" or ""))
        SetChildText(W.Battle, "TimingResult", "MISS x1.0  |  GOOD x1.2  |  ★ PERFECT x1.5 + AP +1 ★")
        SafePlaySound(SOUNDS.step, 0.4, 1.2)

    elseif cmd == "SKILL2" then
        if not active.skill2Name then return end
        local apCost = active.skill2ApCost or 3
        if (Battle.ap or 0) < apCost then
            SetBattleBanner(string.format("공용 AP가 부족합니다! (필요 AP: %d / 현재 %d)", apCost, Battle.ap or 0), 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        AddBattleAP(-apCost, "SKILL2")
        ExecutePartyHealSkill(active, active.skill2Mult or 0.40, active.skill2Name)

    elseif cmd == "SKILL" then
        local apCost = active.apCost or 2
        if (Battle.ap or 0) < apCost then
            SetBattleBanner(string.format("공용 AP가 부족합니다! (필요 AP: %d / 현재 %d)", apCost, Battle.ap or 0), 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end

        -- [정환 코치님 · 성기사] 6.5 강화: 아군 1명 대상 선택 후 AP 소비
        if active.skillType == "PALADIN_BUFF" then
            Battle.subState = "PALADIN_TARGET"
            S.InputLock = 0.16
            SetChildVisible(W.Battle, "CommandPanel", false)
            local names = {}
            for i = 1, 3 do
                local m = Run.party[i]
                local tag = (m and m.hp > 0) and string.format("[%d]%s", i, m.name) or string.format("[%d]불능", i)
                table.insert(names, tag)
            end
            Battle.log1 = "⚜ [강화] 대상 아군 선택: " .. table.concat(names, "  |  ")
            Battle.log2 = "[1 / 2 / 3] 또는 파티 카드 클릭 (취소: Backspace / Q)"
            SetBattleBanner("⚜ 강화할 아군 선택 [1 / 2 / 3]", 2.5)
            SafePlaySound(SOUNDS.step, 0.4, 1.2)
            RefreshBattleUI()
            return
        end

        AddBattleAP(-apCost, "SKILL")

        -- [성민 · 회피 탱커] 6.1 "L을 가져가~" (도발): 2라운드 어그로 집중
        if active.skillType == "TAUNT" then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            Battle.tauntSlot = Battle.activeSlot
            Battle.tauntTurns = SKILL_CFG.tauntRounds or 2
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(0, 0, 1.5), 2.0)
            SafePlaySound(SOUNDS.heavy, 0.65, 1.25)
            StartCameraShake(0.32)
            Battle.log1 = string.format("🛡 [%s] %s!! 2라운드 동안 모든 적의 공격을 집중!", active.name, active.skillName)
            Battle.log2 = "회피 판정 창 ×1.5 적용! (공용 AP " .. tostring(Battle.ap) .. "/" .. tostring(Battle.maxAp) .. ")"
            SetBattleBanner("🛡 성민 · L을 가져가~!! (2라운드 도발)", 1.25)
            EmitBuffChanged()
            RefreshBattleUI()
            Battle.subState = "POST_SUPPORT"
            Battle.stateTimer = 0.80
            return
        end

        -- [승현 코치님 · 사제] 6.1 소프트 스킬: 2라운드 동안 팀 전체 판정 창 ×1.3
        if active.skillType == "SOFT_SKILL" then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            Battle.softSkillTurns = SKILL_CFG.softSkillRounds or 2
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            for i = 1, 3 do
                if Run.party[i] and Run.party[i].hp > 0 then
                    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.5), 1.7)
                end
            end
            SafePlaySound(SOUNDS.chime, 0.85, 1.45)
            Battle.log1 = string.format("✨ [%s] 소프트 스킬 발동!! 2라운드 동안 팀 전체 판정 창 ×1.3!", active.name)
            Battle.log2 = "공격·회피·쳐내기 타이밍이 크게 완화됩니다!"
            SetBattleBanner("✨ 소프트 스킬 발동! 2라운드 판정 창 ×1.3!! ✨", 1.35)
            EmitBuffChanged()
            RefreshBattleUI()
            Battle.subState = "POST_SUPPORT"
            Battle.stateTimer = 0.85
            return
        end

        -- [종곤 · 활 딜러] 6.3 정밀사격 (Space 홀드 차징 -> 조준 사격)
        if active.skillType == "SNIPE_CHARGE" then
            local sCfg = SKILL_CFG.snipe or {}
            Battle.pendingAction = "SNIPE"
            Battle.subState = "SNIPE_CHARGE"
            Battle.snipeHoldSec = 0.0
            Battle.snipeHolding = false
            Battle.snipeTier = (sCfg.tiers and sCfg.tiers[1]) or { minHoldSec = 0.0, halfMs = 120.0, mult = 2.0, label = "차징 없음 (x2.0)" }
            S.InputLock = 0.14
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetChildVisible(W.Battle, "TimingPanel", true)
            SetChildVisible(W.Battle, "ChargeBar", true)
            SetTimingZoneVisual(false)
            SetChildSlider(W.Battle, "TimingSlider", 0.02)
            SetProgressBarSafe(W.Battle, "ChargeBar", 0.0)
            SetChildText(W.Battle, "TimingPrompt",
                string.format("🏹 [%s] 정밀사격 → %s! [SPACE]를 꾹 눌러 차징, 떼면 조준 시작!",
                    active.name, targetEnemy and targetEnemy.name or "적"))
            SetChildText(W.Battle, "TimingResult", "0s x2.0(±120ms) | 0.5s x2.5(±72ms) | 1.0s x3.5(±42ms) | 1.5s x5.0(±24ms)")
            AimCamera(Actors.BattleCamera, FVector(-5.5, -35.8, 2.05), GetEnemyPos(targetEnemy) + FVector(0, 0, 1.35))
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.55, 1.25)
            return
        end

        -- [석원 · 마법사] 6.4 주문 캐스팅: W/A/S/D 무작위 10개, 제한시간 3초, 키당 ATK ×0.4
        if active.skillType == "MAGE_QTE" then
            local mCfg = SKILL_CFG.mageCast or {}
            local seqLen = mCfg.seqLength or 10
            local pool = PartyData.QTE_KEY_POOL
            local seq = {}
            for i = 1, seqLen do
                table.insert(seq, pool[math.random(1, #pool)])
            end
            Battle.pendingAction = "SKILL"
            Battle.subState = "MAGE_QTE"
            Battle.qteSeq = seq
            Battle.qteIdx = 1
            Battle.qteHits = 0
            Battle.qteDuration = mCfg.durationSec or 3.0
            Battle.qteTimer = Battle.qteDuration
            Battle.qteCurrent = seq[1]
            S.InputLock = 0.10
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetChildVisible(W.Battle, "QtePanel", true)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", true)
            AimCamera(Actors.BattleCamera, FVector(-6.2, -37.5, 2.00), GetEnemyPos(targetEnemy) + FVector(0, 0, 1.35))
            SetChildText(W.Battle, "QteKeyText", "[ " .. seq[1].label .. " ]")
            SetChildText(W.Battle, "QteTitle",
                string.format("[주문 캐스팅] %s → %s! 3초 내 W/A/S/D 10개 순서 입력!",
                    active.name, targetEnemy and targetEnemy.name or "적"))
            -- 순서 미리보기 문자열
            local preview = {}
            for i = 1, seqLen do
                table.insert(preview, (i == 1) and ("▶" .. seq[i].label) or seq[i].label)
            end
            local seqStr = table.concat(preview, " ")
            SetChildText(W.Battle, "QteSeqText", seqStr)
            SetChildText(W.Battle, "QteFeedbackText", seqStr)
            RefreshQteUI()
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.65, 1.25)
            return
        end

        -- [준원 · 바바리안] 6.2 광폭 연타: 첫 타 타이밍 바 -> 0.4초 박자 최대 5회 추가 타격
        if active.skillType == "BERSERK_COMBO" then
            Battle.pendingAction = "BERSERK_COMBO"
            Battle.subState = "TIMING_INPUT"
            Battle.timingPos = 0.05
            Battle.timingSpeed = ((targetEnemy and targetEnemy.isBoss) and 1.35 or 1.15) * (hasSoftSkill and 0.86 or 1.0)
            S.InputLock = 0.16
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetChildVisible(W.Battle, "TimingPanel", true)
            SetTimingZoneVisual(hasSoftSkill)
            SetChildText(W.Battle, "TimingPrompt",
                string.format("🔥 [%s] 광폭 연타 첫 타 → %s! [SPACE/클릭] 후 0.4초 박자 연타!",
                    active.name, targetEnemy and targetEnemy.name or "적"))
            SetChildText(W.Battle, "TimingResult", "첫 타 판정 후 0.4초 박자(±80ms)마다 최대 5회 추가 타격 (x0.6)!")
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.55, 1.25)
            return
        end
    end
end

-- ============================================================================
-- 아군 공격 타이밍 판정 (기본 공격 PERFECT 시 AP +1 / 광폭 연타 첫 타 연결)
-- ============================================================================
local function StartBerserkRhythm(firstHitDmg)
    local bCfg = SKILL_CFG.berserkCombo or {}
    Battle.subState = "BERSERK_RHYTHM"
    Battle.rhythmClock = BattleClock.New()
    Battle.rhythmBeatIdx = 1
    Battle.rhythmExtraHits = 0
    Battle.rhythmTotalDmg = firstHitDmg or 0
    Battle.rhythmMaxHits = bCfg.maxExtraHits or 5
    Battle.rhythmIntervalMs = bCfg.beatIntervalMs or 400.0
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local baseHalf = bCfg.beatHalfMs or 80.0
    Battle.rhythmHalfMs = BattleClock.ClampHalfWindowMs(baseHalf * (hasSoftSkill and (JUDGE_CFG.softSkillMult or 1.3) or 1.0))
    Battle.rhythmLastTickBeat = 0
    S.InputLock = 0.06
    SetChildVisible(W.Battle, "TimingPanel", true)
    SetTimingZoneVisual(hasSoftSkill)
    SetChildText(W.Battle, "TimingPrompt",
        string.format("🔥 광폭 연타 리듬! [1/%d타] 0.4초 박자에 맞춰 [SPACE / 클릭]!", Battle.rhythmMaxHits))
    SetChildText(W.Battle, "TimingResult",
        string.format("누적 피해: %d  |  추가 타격: 0 / %d (놓치면 즉시 종료)", Battle.rhythmTotalDmg, Battle.rhythmMaxHits))
end

-- 바늘은 바를 한 번만 지나간다 (기획서 5.3). 끝에 닿으면 true
local function AdvanceTimingNeedle(dt)
    Battle.timingPos = math.min(0.98, Battle.timingPos + Battle.timingSpeed * dt)
    SetChildSlider(W.Battle, "TimingSlider", Battle.timingPos)
    return Battle.timingPos >= 0.98
end

-- 음수 = 빠름, 양수 = 늦음
local function GetTimingOffsetMs()
    return (Battle.timingPos - 0.5) / math.max(0.2, Battle.timingSpeed or 1.15) * 1000.0
end

-- timedOut: 바늘이 끝까지 갈 때까지 누르지 않음 -> 위치와 상관없이 MISS
local function ConfirmTimingInput(timedOut)
    if S.State ~= "BATTLE" or Battle.subState ~= "TIMING_INPUT" then return end
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local multWin = hasSoftSkill and (JUDGE_CFG.softSkillMult or 1.3) or 1.0
    local offsetMs = GetTimingOffsetMs()

    local grade, mult, baseApGain = Judge.JudgeAttackOffset(timedOut and math.huge or offsetMs, multWin, JUDGE_CFG)
    local isBasicAttack = (Battle.pendingAction == "ATTACK")
    local apGain = 0
    if grade == "PERFECT" then
        Run.perfectHits = Run.perfectHits + 1
        if isBasicAttack or JUDGE_CFG.skillPerfectGrantsAp then
            apGain = AP_CFG.perfectGain or baseApGain or 1
            AddBattleAP(apGain, "ATTACK_PERFECT")
        end
    elseif grade == "GOOD" then
        Run.greatHits = Run.greatHits + 1
    end

    local label
    if grade == "PERFECT" then
        label = apGain > 0 and "★ PERFECT!! (x1.5 · AP +1) ★" or "★ PERFECT!! (x1.5) ★"
    elseif grade == "GOOD" then
        label = "GOOD! (x1.2)"
    else
        label = "MISS (x1.0)"
    end

    Emit("Battle.AttackJudge", {
        slotIdx = Battle.activeSlot,
        enemyIdx = Battle.selectedEnemyIdx,
        action = Battle.pendingAction,
        grade = grade,
        mult = mult,
        apGain = apGain,
        offsetMs = (not timedOut) and offsetMs or nil,
    })

    -- 6.2 광폭 연타: 첫 타 즉시 적중 후 0.4초 박자 리듬 연타로 진입!
    if Battle.pendingAction == "BERSERK_COMBO" then
        local active = GetActiveHero()
        local targetEnemy = GetSelectedEnemy()
        local baseDmg = math.max(1, math.floor(GetHeroEffectiveAtk(active) * mult + 0.5))
        local dealt = ApplyHeroDamageWithBuffs(Battle.activeSlot, targetEnemy, baseDmg, "BERSERK_FIRST", false)
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSkill", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(targetEnemy) + FVector(0, 0, 1.45), 1.7)
        SafePlaySound(SOUNDS.heavy, 0.78, 1.1)
        StartCameraShake(0.45)
        SetBattleBanner(string.format("🔥 광폭 연타 첫 타 %s (-%d)!", grade, dealt), 0.75)
        RefreshBattleUI()

        if AreAllEnemiesDead() or (targetEnemy and targetEnemy.hp <= 0) then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            SetChildVisible(W.Battle, "TimingPanel", false)
            CheckPostDamageFlow(false)
            return
        end
        StartBerserkRhythm(dealt)
        return
    end

    Run.totalTurns = Run.totalTurns + 1
    ExecutePlayerDamage(mult, label)
end

-- 6.3 정밀사격 조준 판정 (칸 맞추면 배율 피해, 벗어나면 0 DMG)
local function ConfirmSnipeAim(timedOut)
    if S.State ~= "BATTLE" or Battle.subState ~= "SNIPE_AIM" then return end
    local active = GetActiveHero()
    local targetEnemy = GetSelectedEnemy()
    local tier = Battle.snipeTier or { halfMs = 120.0, mult = 2.0, label = "차징 없음 (x2.0)" }
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local allowedHalfMs = BattleClock.ClampHalfWindowMs(
        (tier.halfMs or 120.0) * (hasSoftSkill and (JUDGE_CFG.softSkillMult or 1.3) or 1.0)
    )
    local signedMs = GetTimingOffsetMs()
    local offsetMs = math.abs(signedMs)

    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "ChargeBar", false)
    Run.totalTurns = Run.totalTurns + 1

    if (not timedOut) and offsetMs <= allowedHalfMs then
        Run.perfectHits = Run.perfectHits + 1
        local effAtk = GetHeroEffectiveAtk(active)
        local mult = tier.mult or 2.0
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoShoot", true)
        Emit("Battle.AttackJudge", {
            slotIdx = Battle.activeSlot, enemyIdx = Battle.selectedEnemyIdx, action = "SNIPE", grade = "PERFECT",
            mult = mult, apGain = 0, offsetMs = signedMs,
        })
        ExecutePlayerDamage(mult, string.format("🎯 정밀사격 명중!! (x%.1f · 오차 %.0fms)", mult, offsetMs), effAtk, true)
    else
        active.acted = true
        SafePlaySound(SOUNDS.step, 0.55, 0.7)
        Emit("Battle.AttackJudge", {
            slotIdx = Battle.activeSlot, enemyIdx = Battle.selectedEnemyIdx, action = "SNIPE", grade = "MISS",
            mult = 0.0, apGain = 0, offsetMs = (not timedOut) and signedMs or nil,
        })
        Battle.log1 = string.format("🏹 [%s] 정밀사격 빗나감!! (허용 ±%.0fms / 오차 %.0fms → 0 DMG)",
            active.name, allowedHalfMs, offsetMs)
        Battle.log2 = "다음 턴으로 넘어갑니다..."
        SetBattleBanner("🏹 정밀사격 MISS! (0 DMG)", 1.05)
        RefreshBattleUI()
        Battle.subState = "POST_SUPPORT"
        Battle.stateTimer = 0.80
    end
end

-- 6.2 광폭 연타 리듬 입력 판정
local function ConfirmBerserkBeatInput()
    if S.State ~= "BATTLE" or Battle.subState ~= "BERSERK_RHYTHM" then return end
    local active = GetActiveHero()
    local targetEnemy = GetSelectedEnemy()
    local bCfg = SKILL_CFG.berserkCombo or {}
    local nowMs = Battle.rhythmClock:NowMs()
    local targetMs = Battle.rhythmBeatIdx * Battle.rhythmIntervalMs
    local offsetMs = nowMs - targetMs

    if math.abs(offsetMs) <= Battle.rhythmHalfMs then
        Battle.rhythmExtraHits = Battle.rhythmExtraHits + 1
        Run.perfectHits = Run.perfectHits + 1
        local extraDmg = math.max(1, math.floor(GetHeroEffectiveAtk(active) * (bCfg.extraHitMult or 0.60) + 0.5))
        local dealt = ApplyHeroDamageWithBuffs(Battle.activeSlot, targetEnemy, extraDmg, "BERSERK_EXTRA", false)
        Battle.rhythmTotalDmg = Battle.rhythmTotalDmg + dealt

        SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoAttack", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(targetEnemy) + FVector(0, 0, 1.4), 1.5)
        SafePlaySound(SOUNDS.hit, 0.8, math.min(1.6, 1.0 + Battle.rhythmExtraHits * 0.1))
        StartCameraShake(0.32)
        SetBattleBanner(string.format("🔥 광폭 연타 +%d타!! (-%d DMG)", Battle.rhythmExtraHits, dealt), 0.7)
        RefreshBattleUI()

        if AreAllEnemiesDead() or (targetEnemy and targetEnemy.hp <= 0) or Battle.rhythmExtraHits >= Battle.rhythmMaxHits then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            SetChildVisible(W.Battle, "TimingPanel", false)
            SetChildVisible(W.Battle, "RhythmBeatFlash", false)
            Battle.log1 = string.format("🔥 [%s] 광폭 연타 완료!! 추가 %d타 · 총 %d DMG!",
                active.name, Battle.rhythmExtraHits, Battle.rhythmTotalDmg)
            SetBattleBanner(string.format("🔥 광폭 연타 완주! 총 %d DMG!", Battle.rhythmTotalDmg), 1.1)
            CheckPostDamageFlow(false)
            return
        end

        Battle.rhythmBeatIdx = Battle.rhythmBeatIdx + 1
        SetChildText(W.Battle, "TimingPrompt",
            string.format("🔥 광폭 연타 리듬! [%d/%d타] 0.4초 박자에 [SPACE / 클릭]!", Battle.rhythmBeatIdx, Battle.rhythmMaxHits))
        SetChildText(W.Battle, "TimingResult",
            string.format("누적 피해: %d  |  추가 타격: %d / %d", Battle.rhythmTotalDmg, Battle.rhythmExtraHits, Battle.rhythmMaxHits))
    else
        -- 박자 이탈 -> 즉시 종료
        active.acted = true
        Run.totalTurns = Run.totalTurns + 1
        SetChildVisible(W.Battle, "TimingPanel", false)
        SetChildVisible(W.Battle, "RhythmBeatFlash", false)
        SafePlaySound(SOUNDS.step, 0.5, 0.7)
        Battle.log1 = string.format("🔥 [%s] 광폭 연타 종료 (추가 %d타 · 총 %d DMG, 박자 오차 %+dms)",
            active.name, Battle.rhythmExtraHits, Battle.rhythmTotalDmg, math.floor(offsetMs + 0.5))
        SetBattleBanner(string.format("🔥 광폭 연타 종료 (추가 %d타 · %d DMG)", Battle.rhythmExtraHits, Battle.rhythmTotalDmg), 1.0)
        RefreshBattleUI()
        CheckPostDamageFlow(false)
    end
end

-- ============================================================================
-- 실시간 적 턴: jrpg_battle_judge + jrpg_battle_clock 연동 (A/D/W/S 회피, E 쳐내기)
-- ============================================================================
local function GetSafeHintText(preset, allowVertical, hit)
    local elem = hit and hit.element or "none"
    local tag = ""
    if hit and hit.telegraph then
        if HasTelegraph(hit, "flash") then tag = "[눈부심!] "
        elseif HasTelegraph(hit, "feint") then tag = "[페인트 주의!] "
        elseif HasTelegraph(hit, "shadow") then tag = "[공중낙하!] "
        elseif HasTelegraph(hit, "audio") then tag = "[소리큐] "
        elseif HasTelegraph(hit, "weapon") then tag = "[무기예고] "
        elseif HasTelegraph(hit, "pattern") then tag = "[무늬예고] "
        end
    end

    if elem == "fire" then
        if preset == "VERTICAL" then return tag .. "🔥 화염! 좌/우 [A/D] 회피만 가능 (쳐내기 불가!)" end
        if preset == "HORIZONTAL" then return tag .. (allowVertical and "🔥 화염! 상/하 [W/S] 회피만 가능!" or "🔥 화염! 2D 구간 회피 불가!") end
        return tag .. (allowVertical and "🔥 화염! [A/D/W/S] 회피만 가능 (쳐내기 불가!)" or "🔥 화염! [A/D] 회피만 가능!")
    elseif elem == "electric" then
        return tag .. "⚡ 전기! [E] 쳐내기만 가능 (회피 불가!)"
    end

    if preset == "VERTICAL" then
        return tag .. "좌/우 회피 [A / D]  또는  [E] 쳐내기"
    elseif preset == "HORIZONTAL" then
        return tag .. (allowVertical and "상/하 회피 [W / S]  또는  [E] 쳐내기" or "2D 구간: [E] 쳐내기만 가능!")
    elseif preset == "SINGLE" then
        return tag .. (allowVertical and "아무 방향 [A/D/W/S] 회피  또는  [E] 쳐내기" or "좌/우 [A / D] 회피  또는  [E] 쳐내기")
    elseif preset == "ALL_CELLS" then
        return tag .. "전칸 위험! [E] 쳐내기만 가능!!"
    end
    return tag .. "[A/D/W/S] 회피  또는  [E] 쳐내기"
end

local function ApplyDefenseJudgeEvent(payload)
    local enemy = GetActiveEnemy()
    local targetSlots = Battle.rtTargetSlots or { 1 }
    local isAoe = (#targetSlots > 1)
    local primarySlot = targetSlots[1] or 1
    local primaryHero = Run.party[primarySlot]

    if payload.result == "PARRY" then
        Run.parryCount = (Run.parryCount or 0) + 1
        Run.perfectHits = (Run.perfectHits or 0) + 1
        local apGain = AddBattleAP(payload.apGain or AP_CFG.parryGain or 1, "PARRY")
        local counterDmg = math.max(5, payload.counterDmg or (primaryHero and GetHeroEffectiveAtk(primaryHero) or 20))
        if enemy and enemy.hp > 0 then
            ApplyDamageToEnemy(enemy, counterDmg, "PARRY_COUNTER")
        end
        for _, slot in ipairs(targetSlots) do
            if Run.party[slot] and Run.party[slot].hp > 0 then
                SetBattleAnim(GetSlotActor(slot), "DoAttack", true)
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slot] + FVector(0, 0, 1.3), 1.8)
            end
        end
        if enemy then
            SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(enemy) + FVector(0, 0, 1.4), 1.9)
        end
        SafePlaySound(SOUNDS.heavy, 0.85, 1.35)
        StartCameraShake(0.65)
        StartHitStop(0.11, 0.08)

        Battle.rtResultText = string.format("★ PARRY!! 반격 -%d DMG · 공용 AP +%d (오차 %+dms) ★",
            counterDmg, apGain, math.floor((payload.offsetMs or 0) + 0.5))
        SetBattleBanner(string.format("⚔ PARRY!! 반격 -%d · AP +%d", counterDmg, apGain), 0.9)
        Battle.log1 = string.format("⚔ [%d/%d타] 쳐내기 성공! %s에게 %d 반격! (AP %d/%d)",
            payload.hitIdx or 1, payload.hitTotal or #(Battle.rtSeq and Battle.rtSeq.hits or {}),
            enemy and enemy.name or "적", counterDmg, Battle.ap or 0, Battle.maxAp or 5)

        -- 적이 반격으로 쓰러졌으면 남은 연타 중단
        if enemy and enemy.hp <= 0 and Battle.rtSeq then
            Battle.rtSeq:Abort()
        end

    elseif payload.result == "DODGE" then
        Run.dodgeCount = (Run.dodgeCount or 0) + 1
        Run.perfectHits = (Run.perfectHits or 0) + 1
        Battle.rtDodgeVisualTimer = 0.28
        Battle.rtDodgeKey = payload.dir or "A"
        for _, slot in ipairs(targetSlots) do
            if Run.party[slot] and Run.party[slot].hp > 0 then
                SetBattleAnim(GetSlotActor(slot), "DoEvade", true)
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slot] + FVector(0, 0, 1.2), 1.35)
            end
        end
        SafePlaySound(SOUNDS.chime, 0.75, 1.5)
        StartCameraShake(0.20)
        StartHitStop(0.06, 0.15)

        Battle.rtResultText = string.format("✨ DODGE [%s]!! 0 DMG (오차 %+dms)",
            payload.dir or "?", math.floor((payload.offsetMs or 0) + 0.5))
        SetBattleBanner(string.format("✨ DODGE [%s]! (0 DMG)", payload.dir or ""), 0.75)
        Battle.log1 = string.format("✨ [%d/%d타] 완벽 회피! (0 DMG)",
            payload.hitIdx or 1, payload.hitTotal or #(Battle.rtSeq and Battle.rtSeq.hits or {}))

    else -- HIT
        local rawDmg = math.max(1, payload.damage or (enemy and enemy.atk or 14))
        local totalDealt = 0
        local targetStillAlive = false
        for _, slot in ipairs(targetSlots) do
            local m = Run.party[slot]
            if m and m.hp > 0 then
                local dmg = math.max(1, rawDmg + math.random(-1, 2))
                m.hp = math.max(0, m.hp - dmg)
                Run.totalDamageTaken = Run.totalDamageTaken + dmg
                totalDealt = totalDealt + dmg
                if m.hp > 0 then targetStillAlive = true end
                SetBattleAnim(GetSlotActor(slot), m.hp <= 0 and "IsDead" or "DoHit", true)
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slot] + FVector(0, 0, 1.3), 1.5)
                Emit("Battle.DamageApplied", {
                    side = "ALLY",
                    slotIdx = slot,
                    amount = dmg,
                    isHeal = false,
                    isCounter = false,
                    isDead = (m.hp <= 0),
                })
            end
        end
        SafePlaySound(isAoe and SOUNDS.heavy or SOUNDS.hit, 0.78, 0.85)
        StartCameraShake(isAoe and 0.95 or 0.65)
        local targetName = isAoe and "파티 전원" or (primaryHero and primaryHero.name or "아군")
        Battle.rtResultText = string.format("💥 HIT!! %s -%d HP", targetName, totalDealt)
        SetBattleBanner(string.format("💥 피격! %s -%d HP", targetName, totalDealt), 0.85)
        Battle.log1 = string.format("💥 [%d/%d타] %s 피격 -%d HP!",
            payload.hitIdx or 1, payload.hitTotal or #(Battle.rtSeq and Battle.rtSeq.hits or {}), targetName, totalDealt)

        -- 단일 대상이 쓰러지면 남은 연타 중단
        if (not isAoe) and (not targetStillAlive) and Battle.rtSeq then
            Battle.rtSeq:Abort()
        end
    end

    SetChildText(W.Battle, "TimingResult", Battle.rtResultText or "")
    SetChildText(W.Battle, "JudgePopupText", payload.result or "")
    RefreshBattleUI()
end

BeginEnemyTurn = function(enemyIdx)
    local e = Battle.enemies and Battle.enemies[enemyIdx or Battle.activeEnemyIdx or 1]
    if not e or e.hp <= 0 then
        AdvanceTurn()
        return
    end
    Battle.activeEnemyIdx = e.idx
    e.acted = true
    PositionBattleTurnMarker(true, false)

    -- 보스 페이즈 2 짝수 라운드 예고(차지)
    if e.usesPrototypePhase and Battle.bossPhase == 2 and not Battle.enemyCharged and (Battle.round % 2 == 0) then
        Battle.subState = "ENEMY_CHARGE"
        Battle.stateTimer = 1.05
        Battle.enemyCharged = true
        SetBattleAnim(GetEnemyActor(e), "DoSkill", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(e) + FVector(0, 0, 1.8), 2.3)
        StartCameraShake(0.6)
        SafePlaySound(SOUNDS.heavy, 0.7, 0.75)
        Battle.log1 = e.name .. "가 심연의 마력을 응축하고 있다!!"
        Battle.log2 = "다음 행동에서 파티 전체 3연타 메테오 발동! [E] 쳐내기 준비!"
        SetBattleBanner("⚠ 보스 전체 3연타 예고! [E] 쳐내기 준비!", 1.25)
        RefreshBattleUI()
        return
    end

    local alive = GetAliveActiveSlots()
    if #alive == 0 then
        AdvanceTurn()
        return
    end

    -- 패턴 선택
    local pattern
    if e.usesPrototypePhase and Battle.enemyCharged then
        Battle.enemyCharged = false
        pattern = DEFAULT_PATTERNS.boss_aoe
    else
        pattern = PickPattern(e)
    end

    local isAoe = (pattern.targetRule == "all_allies")
    local targetSlots = PickTargetSlots(pattern, alive)

    local primaryHero = Run.party[targetSlots[1]]
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local hasBlind = (Battle.enemyBlindTurns and Battle.enemyBlindTurns > 0)
    local softMult = hasSoftSkill and (JUDGE_CFG.softSkillMult or 1.3) or 1.0
    local blindMult = hasBlind and (JUDGE_CFG.blindMult or 1.2) or 1.0
    local dodgeMult = ((not isAoe) and primaryHero and (primaryHero.dodgeMult or 1.0) or 1.0) * softMult * blindMult
    local parryMult = softMult * blindMult
    local allowVertical = S.HasEvoFeature("3d")

    local atkVal = e.atk
    if e.usesPrototypePhase and Battle.bossPhase == 2 then
        atkVal = math.floor(atkVal * 1.20)
    end

    Battle.rtTargetSlots = targetSlots
    Battle.rtDodgeVisualTimer = 0.0
    Battle.rtDodgeKey = nil
    Battle.rtCuePlayed = {}
    Battle.rtFlashPlayed = {}
    Battle.rtResultText = "중앙(노랑=쳐내기 [E] · 하늘=회피 [A/D/W/S])에 맞춰 입력!"

    Battle.rtSeq = Judge.NewSequence({
        pattern       = pattern,
        enemyAtk      = atkVal,
        targetSlots   = targetSlots,
        allowVertical = allowVertical,
        dodgeMult     = dodgeMult,
        parryMult     = parryMult,
        counterAtk    = primaryHero and GetHeroEffectiveAtk(primaryHero) or 20,
        config        = JUDGE_CFG,
        emit          = function(evName, payload)
            Emit(evName, payload)
            if evName == "Battle.DodgeWarn" then
                local hit = Battle.rtSeq and Battle.rtSeq.hits[payload.hitIdx]
                SetDodgeGridVisual(hit and hit.cells or nil, true)
                SetBattleAnim(GetEnemyActor(e), isAoe and "DoSkill" or "DoAttack", true)
            elseif evName == "Battle.DefenseJudge" then
                ApplyDefenseJudgeEvent(payload)
            elseif evName == "Battle.InputBlocked2D" then
                SafePlaySound(SOUNDS.step, 0.4, 0.6)
                Battle.rtResultText = string.format("⚠ 2D 구간(진화 %d): [%s] 상/하 회피 잠김! A/D 또는 [E] 쳐내기!",
                    S.GetEvoStage(), payload.key or "W/S")
                SetChildText(W.Battle, "TimingResult", Battle.rtResultText)
            elseif evName == "Battle.InputLocked" then
                SafePlaySound(SOUNDS.step, 0.45, 0.65)
                Battle.rtResultText = string.format("⚠ 오입력 [%s]! 300ms 입력 잠금 (%s)",
                    payload.key or "?", payload.reason or "out_of_window")
                SetChildText(W.Battle, "TimingResult", Battle.rtResultText)
            end
        end,
    })

    Battle.subState = "ENEMY_REALTIME"
    S.InputLock = 0.08
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetChildVisible(W.Battle, "TimingPanel", true)
    SetTimingZoneVisual(dodgeMult > 1.05 or hasSoftSkill)

    local targetName = isAoe and "파티 전원" or (primaryHero and primaryHero.name or "아군")
    local firstHit = Battle.rtSeq.hits[1]
    SetChildText(W.Battle, "TimingPrompt",
        string.format("⚔ %s [%s] → %s | %s",
            e.name, pattern.name or "연타", targetName,
            GetSafeHintText(firstHit and firstHit.cellPreset or "SINGLE", allowVertical, firstHit)))
    SetChildText(W.Battle, "TimingResult", Battle.rtResultText)

    AimCamera(Actors.BattleCamera, FVector(-6.9, -37.1, 2.30), GetEnemyPos(e) + FVector(0, 0, 1.25))
    Battle.log1 = string.format("⚔ %s의 [%s] (%d연타) → %s!", e.name, pattern.name or "공격", #Battle.rtSeq.hits, targetName)
    Battle.log2 = allowVertical and "회피: A/D/W/S  |  쳐내기: E (AP +1 + 반격!)" or "2D 단계: A/D 회피 (W/S 잠김)  |  E 쳐내기!"
    RefreshBattleUI()
end

-- ============================================================================
-- 전멸 시 대기 파티원 긴급 출전 / 승리 복귀
-- ============================================================================
local function EmergencyTagInReservesIfWiped()
    if #GetAliveActiveSlots() > 0 then return false end
    local subbedNames = {}
    local slotIdx = 1
    for r = 1, #Run.reserve do
        if slotIdx <= 3 and Run.reserve[r] and Run.reserve[r].hp > 0 and S.IsHeroJoined(Run.reserve[r]) then
            local outgoing = Run.party[slotIdx]
            Run.party[slotIdx] = Run.reserve[r]
            Run.reserve[r] = outgoing
            Run.party[slotIdx].acted = false
            SyncBattleSlotActorScale(slotIdx)
            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slotIdx] + FVector(0, 0, 1.5), 2.0)
            table.insert(subbedNames, Run.party[slotIdx].display)
            slotIdx = slotIdx + 1
        end
    end
    if #subbedNames > 0 then
        SafePlaySound(SOUNDS.chime, 0.85, 1.3)
        Battle.log1 = "⚡ 전열 붕괴! 대기 파티원 긴급 출전: " .. table.concat(subbedNames, ", ")
        Battle.log2 = "새로 투입된 동료들이 전선을 이어받습니다!"
        SetBattleBanner("⚡ 대기 파티원 긴급 출전!! ⚡", 1.4)
        return true
    end
    return false
end

-- 기획서 5.1 / AGENTS.md 4장: 레벨업·골드 없음. 쓰러진 아군 HP=1 복귀, 보스 격파 시 전원 완전 회복
local function FinishBattleVictory()
    local encounterId = Battle.encounterId or "goblin"
    local primary = Battle.enemies and Battle.enemies[1]
    local isBoss = Battle.isBoss
    local tmpl = EnemyData.ENEMY_DB[encounterId] or primary

    Battle.summonTurns = 0
    SyncSummonActorVisual()

    if encounterId == "tutorial" then
        Run.tutorialDone = true
    else
        Run.enemiesDefeated = Run.enemiesDefeated + 1
        Run.defeated[encounterId] = true
        if tmpl and tmpl.actorName and Actors[tmpl.actorName] and Actors[tmpl.actorName]:IsValid() then
            local g = Actors[tmpl.actorName]:GetAnimGraph()
            if g then g:SetBool("IsDefeated", true) end
            Actors[tmpl.actorName].Location = FVector(0, 0, -50.0)
        end
    end

    if isBoss then
        ForEachAllHeroes(function(m)
            m.hp = m.maxHp
        end)
    end
    if Battle.isFinalBoss then
        M.Flow.EnterEndingCutscene()
    else
        ForEachAllHeroes(function(m)
            if m.hp <= 0 then
                m.hp = 1
            end
        end)
        M.Flow.EnterField(false)
        if encounterId == "tutorial" then
            ShowToast("튜토리얼 승리! 동쪽 안개의 초원으로 나아가세요!", 4.0)
        else
            ShowToast(string.format("%s 격파! (쓰러진 동료는 HP 1로 복귀)", primary and primary.name or "적"), 3.8)
        end
        Run.encounterCooldown = 1.5
    end
end

function M.OnPartySlotClicked(slotIdx)
    if Battle.subState == "PALADIN_TARGET" then
        ConfirmPaladinBuffTarget(slotIdx)
        return
    end
    if Battle.activeSlot == slotIdx then OpenReserveSwapMenu() end
end

-- 디버그: 전투 즉시 승리 ([F8])
function M.DebugForceWin()
    if S.State ~= "BATTLE" or not Battle.enemies then return end
    if Battle.subState == "VICTORY" or Battle.subState == "DEFEAT" then return end
    if Battle.rtSeq then
        Battle.rtSeq:Abort()
        Battle.rtSeq = nil
    end
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "QtePanel", false)
    SetChildVisible(W.Battle, "SwapPanel", false)
    SetDodgeGridVisual(nil, false)
    for _, e in ipairs(Battle.enemies) do
        if e.hp > 0 then
            ApplyDamageToEnemy(e, e.hp, "DEBUG_WIN")
        end
    end
    SetBattleBanner("[DEBUG] 전투 즉시 승리!", 1.2)
    CheckPostDamageFlow(false)
end

-- 디버그: 판정 창(±ms) 표시 토글 ([F10])
function M.ToggleDebugJudgeWindow()
    Run.debugJudgeWindow = not (Run.debugJudgeWindow or false)
    ShowToast("[디버그 판정 창] " .. (Run.debugJudgeWindow and "ON (±ms 수치 표시)" or "OFF"), 2.0)
    return Run.debugJudgeWindow
end

-- ============================================================================
-- 전투 시작
-- ============================================================================
function M.Start(enemyId)
    local encounterId = enemyId or "goblin"
    local encounter = EnemyData.ENCOUNTER_DB and EnemyData.ENCOUNTER_DB[encounterId]
    local template = encounter or EnemyData.ENEMY_DB[encounterId] or EnemyData.ENEMY_DB.goblin
    S.State = "BATTLE"
    S.InputLock = 0.25
    Run.lastBattleId = encounterId

    if Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        S.LockedPlayerPos = Actors.Player.Location
    end

    for i = 1, 3 do
        local m = Run.party[i]
        m.acted = false
        m.guarding = false
        local a = GetSlotActor(i)
        if a and a:IsValid() then
            a.Location = SLOT_POSITIONS[i]
            a.Rotation = FRotator(0, SLOT_YAWS[i] or 0.0, 0)
            SetBattleAnim(a, "IsVictory", false)
            SetBattleAnim(a, "IsGuarding", false)
            SetBattleAnim(a, "IsRunning", false)
            SetBattleAnim(a, "IsCasting", false)
        end
        SyncBattleSlotActorScale(i)
    end

    local enemies = BuildEncounterEnemies(encounterId)
    local isBoss = (encounter and encounter.isBoss) or false
    local isFinalBoss = false
    local unlockEvo = nil
    for _, e in ipairs(enemies) do
        isFinalBoss = isFinalBoss or e.isFinalBoss
        isBoss = isBoss or e.isBoss
        unlockEvo = unlockEvo or e.unlockFeature
    end

    Battle = {
        encounterId      = encounterId,
        isBoss           = isBoss,
        isFinalBoss      = isFinalBoss,
        unlockEvo        = unlockEvo,
        statBase         = {
            parry       = Run.parryCount or 0,
            dodge       = Run.dodgeCount or 0,
            damageTaken = Run.totalDamageTaken or 0,
        },
        enemies          = enemies,
        selectedEnemyIdx = 1,
        activeEnemyIdx   = nil,
        enemy            = enemies[1],
        enemyHp          = enemies[1] and enemies[1].hp or 0,
        ap               = AP_CFG.start or 1,
        maxAp            = AP_CFG.max or 5,
        bossPhase        = 1,
        enemyCharged     = false,
        round            = 1,
        activeSlot       = 1,
        turnQueue        = {},
        turnCursor       = 0,
        subState         = "INTRO",
        introDuration    = 1.55,
        stateTimer       = 1.55,
        bannerTimer      = 0.0,
        timingPos        = 0.5,
        timingSpeed      = 1.2,
        softSkillTurns   = 0,
        tauntSlot        = nil,
        tauntTurns       = 0,
        summonTurns      = 0,
        summonPower      = 0,
        rtSeq            = nil,
        rtTargetSlots    = nil,
        rtDodgeVisualTimer = 0.0,
        log1             = template.introMsg or "전투가 시작되었다!",
        log2             = string.format("적 %d체 출현! 공용 AP %d/%d · [←/→] 대상 전환 · [A/D/W/S] 회피 · [E] 쳐내기",
            #enemies, AP_CFG.start or 1, AP_CFG.max or 5),
    }

    BuildRoundTurnQueue()
    SyncEnemyActorsVisual()
    SyncSummonActorVisual()

    ShowOnlyScreen(W.Battle, 12)
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "QtePanel", false)
    SetChildVisible(W.Battle, "SwapPanel", false)
    SetChildVisible(W.Battle, "BannerPanel", false)
    SetDodgeGridVisual(nil, false)
    PositionBattleTurnMarker(false, true)
    RefreshBattleUI()

    Emit("Battle.Started", {
        encounterId = encounterId,
        isBoss = isBoss,
        enemyCount = #enemies,
    })

    AimCamera(Actors.BattleCamera, BattleCamIntroStartPos, BattleCamIntroStartTarget)
    SetViewTargetWithBlend(Actors.BattleCamera, 0.50, "EaseInOut", 2.0)
    StartCameraFade(0.85, 0.0, 0.50, 0.0, 0.0, 0.0, false)
    StartCameraShake(isBoss and 0.45 or 0.18)
    SafePlaySound(isBoss and SOUNDS.heavy or SOUNDS.hit, 0.7, isBoss and 0.85 or 1.0)
end

-- ============================================================================
-- 매 프레임 Tick
-- ============================================================================
function M.Tick(dt, pressed)
    if Battle.bannerTimer and Battle.bannerTimer > 0 then
        Battle.bannerTimer = Battle.bannerTimer - dt
        if Battle.bannerTimer <= 0 then
            SetChildVisible(W.Battle, "BannerPanel", false)
        end
    end

    if Battle.subState == "INTRO" then
        Battle.stateTimer = Battle.stateTimer - dt
        local dur = Battle.introDuration or 1.55
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / dur))
        local t = 1.0 - (1.0 - rawT) * (1.0 - rawT) * (1.0 - rawT)
        local cPos = FVector(
            BattleCamIntroStartPos.x + (BattleCamDefaultPos.x - BattleCamIntroStartPos.x) * t,
            BattleCamIntroStartPos.y + (BattleCamDefaultPos.y - BattleCamIntroStartPos.y) * t,
            BattleCamIntroStartPos.z + (BattleCamDefaultPos.z - BattleCamIntroStartPos.z) * t
        )
        local cTgt = FVector(
            BattleCamIntroStartTarget.x + (BattleCamDefaultTarget.x - BattleCamIntroStartTarget.x) * t,
            BattleCamIntroStartTarget.y + (BattleCamDefaultTarget.y - BattleCamIntroStartTarget.y) * t,
            BattleCamIntroStartTarget.z + (BattleCamDefaultTarget.z - BattleCamIntroStartTarget.z) * t
        )
        AimCamera(Actors.BattleCamera, cPos, cTgt)
        if Battle.stateTimer <= 0 then
            AdvanceTurn()
        end

    elseif Battle.subState == "PLAYER_CHOICE" then
        if S.InputLock <= 0 then
            if pressed["1"] then M.TriggerCommand("ATTACK")
            elseif pressed["2"] then M.TriggerCommand("SKILL")
            elseif pressed["3"] or pressed["E"] then M.TriggerCommand("SKILL2")
            elseif pressed["5"] or pressed["Q"] then M.TriggerCommand("SWITCH")
            elseif pressed["Left"] or pressed["A"] then M.CycleTarget(-1)
            elseif pressed["Right"] or pressed["D"] or pressed["Tab"] then M.CycleTarget(1)
            end
        end

    elseif Battle.subState == "PALADIN_TARGET" then
        if S.InputLock <= 0 then
            if pressed["1"] then ConfirmPaladinBuffTarget(1)
            elseif pressed["2"] then ConfirmPaladinBuffTarget(2)
            elseif pressed["3"] then ConfirmPaladinBuffTarget(3)
            elseif pressed["Backspace"] or pressed["Q"] then
                Battle.subState = "PLAYER_CHOICE"
                S.InputLock = 0.14
                SetChildVisible(W.Battle, "CommandPanel", true)
                SetBattleBanner("", 0)
                SafePlaySound(SOUNDS.step, 0.35, 0.9)
            end
        end

    elseif Battle.subState == "SWAP_MENU" then
        if S.InputLock <= 0 then
            if pressed["1"] then M.ConfirmReserveSwap(1)
            elseif pressed["2"] then M.ConfirmReserveSwap(2)
            elseif pressed["3"] then M.ConfirmReserveSwap(3)
            elseif pressed["Backspace"] or pressed["Q"] then M.CloseReserveSwapMenu()
            end
        end

    elseif Battle.subState == "SWAP_OUT" then
        Battle.stateTimer = Battle.stateTimer - dt
        local slotIdx = Battle.swapSlot or Battle.activeSlot
        local base = SLOT_POSITIONS[slotIdx]
        local dir = Dir2DToEnemy(base)
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / math.max(0.05, Battle.swapDur or 0.40)))
        local easeIn = rawT * rawT
        local backDist = 0.55 - easeIn * 7.2
        local heroActor = GetSlotActor(slotIdx)
        if heroActor and heroActor:IsValid() then
            heroActor.Location = base + FVector(dir.x * backDist, dir.y * backDist, 0.0)
            heroActor.Rotation = FRotator(0, (SLOT_YAWS[slotIdx] or 0.0) + 180.0, 0)
        end

        if Battle.stateTimer <= 0 then
            local outgoing = Battle.swapOutgoing
            local incoming = Battle.swapIncoming
            local resIdx = Battle.swapReserveIdx
            local buffCleared = false
            if Battle.tauntSlot == slotIdx then
                Battle.tauntSlot = nil
                Battle.tauntTurns = 0
                buffCleared = true
            end
            if Battle.paladinBuff and Battle.paladinBuff.slot == slotIdx then
                Battle.paladinBuff = nil
                buffCleared = true
            end
            if buffCleared then EmitBuffChanged() end
            Run.party[slotIdx] = incoming
            Run.reserve[resIdx] = outgoing
            -- 기획서 5.4: 전투 중 교체는 해당 턴을 소모
            incoming.acted = true
            incoming.guarding = false

            SyncBattleSlotActorScale(slotIdx)
            if heroActor and heroActor:IsValid() then
                heroActor.Location = base - FVector(dir.x * 6.8, dir.y * 6.8, 0.0)
                heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
                SetBattleAnim(heroActor, "IsRunning", true)
            end
            SafePlaySound(SOUNDS.step, 0.75, 1.35)
            Battle.subState = "SWAP_IN"
            Battle.swapDur = 0.44
            Battle.stateTimer = Battle.swapDur
            RefreshBattleUI()
        end

    elseif Battle.subState == "SWAP_IN" then
        Battle.stateTimer = Battle.stateTimer - dt
        local slotIdx = Battle.swapSlot or Battle.activeSlot
        local base = SLOT_POSITIONS[slotIdx]
        local dir = Dir2DToEnemy(base)
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / math.max(0.05, Battle.swapDur or 0.44)))
        local easeOut = 1.0 - (1.0 - rawT) * (1.0 - rawT) * (1.0 - rawT)
        local posDist = -6.8 + easeOut * (6.8 + 0.55)
        local hopZ = math.sin(rawT * math.pi) * 0.45
        local heroActor = GetSlotActor(slotIdx)
        if heroActor and heroActor:IsValid() then
            heroActor.Location = base + FVector(dir.x * posDist, dir.y * posDist, hopZ)
            heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
        end

        if Battle.stateTimer <= 0 then
            local incoming = Battle.swapIncoming
            local outgoing = Battle.swapOutgoing
            if heroActor and heroActor:IsValid() then
                heroActor.Location = base + FVector(dir.x * 0.55, dir.y * 0.55, 0.0)
                heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
                SetBattleAnim(heroActor, "IsRunning", false)
                SetBattleAnim(heroActor, "DoLand", true)
            end
            SafePlayVFX(Actors.BattleVFX_Hero, base + FVector(dir.x * 0.55, dir.y * 0.55, 1.2), 2.1)
            SafePlaySound(SOUNDS.chime, 0.85, 1.35)
            StartCameraShake(0.30)

            Run.totalTurns = Run.totalTurns + 1
            Battle.log1 = string.format("🔄 교체 완료! [%s] → [%s] 투입! (턴 소모)", outgoing.display, incoming.display)
            Battle.log2 = "다음 순서로 넘어갑니다..."
            SetBattleBanner("🔄 전장 투입 :  " .. incoming.display .. "!!", 1.1)
            S.InputLock = 0.16
            AdvanceTurn()
        end

    elseif Battle.subState == "TIMING_INPUT" then
        local reachedEnd = AdvanceTimingNeedle(dt)
        if Run.debugJudgeWindow then
            local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
            local multWin = hasSoftSkill and (JUDGE_CFG.softSkillMult or 1.3) or 1.0
            local offMs = GetTimingOffsetMs()
            local pHalf = BattleClock.ClampHalfWindowMs((JUDGE_CFG.attackPerfectMs or 50.0) * multWin)
            local gHalf = BattleClock.ClampHalfWindowMs((JUDGE_CFG.attackGoodMs or 120.0) * multWin)
            SetChildText(W.Battle, "TimingResult",
                string.format("[DBG] 오차 %+.0fms | PERFECT ±%.0fms | GOOD ±%.0fms", offMs, pHalf, gHalf))
        end

        if S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmTimingInput(false)
        elseif reachedEnd then
            ConfirmTimingInput(true)
        end

    -- 6.2 바바리안 광폭 연타: 0.4초 박자(±80ms) 최대 5회 추가 타격
    elseif Battle.subState == "BERSERK_RHYTHM" then
        local realDt = dt
        local okReal, rdt = pcall(function() return GetDeltaTime() end)
        if okReal and type(rdt) == "number" and rdt > 0 then realDt = math.min(rdt, 0.05) end
        Battle.rhythmClock:Update(realDt)

        local nowMs = Battle.rhythmClock:NowMs()
        local beatMs = Battle.rhythmBeatIdx * Battle.rhythmIntervalMs
        local signedMs = nowMs - beatMs
        local sliderVal = 0.5 + (signedMs / (Battle.rhythmIntervalMs))
        SetChildSlider(W.Battle, "TimingSlider", math.max(0.02, math.min(0.98, sliderVal)))

        -- 시각 박자 깜빡임 (RhythmBeatFlash) + 3단계 오디오 해금 시 박자음
        local nearBeat = (math.abs(signedMs) <= Battle.rhythmHalfMs)
        SetChildVisible(W.Battle, "RhythmBeatFlash", nearBeat)
        if HasBattleFeature("audio") and signedMs >= -10.0 and Battle.rhythmLastTickBeat < Battle.rhythmBeatIdx then
            Battle.rhythmLastTickBeat = Battle.rhythmBeatIdx
            SafePlaySound(SOUNDS.step, 0.55, 1.5)
        end

        if S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmBerserkBeatInput()
        elseif signedMs > Battle.rhythmHalfMs then
            -- 박자를 놓침 -> 즉시 종료
            local active = GetActiveHero()
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            SetChildVisible(W.Battle, "TimingPanel", false)
            SetChildVisible(W.Battle, "RhythmBeatFlash", false)
            SafePlaySound(SOUNDS.step, 0.5, 0.7)
            Battle.log1 = string.format("🔥 [%s] 광폭 연타 종료 (박자 놓침 · 추가 %d타 · 총 %d DMG)",
                active.name, Battle.rhythmExtraHits or 0, Battle.rhythmTotalDmg or 0)
            SetBattleBanner(string.format("🔥 광폭 연타 종료 (총 %d DMG)", Battle.rhythmTotalDmg or 0), 1.0)
            RefreshBattleUI()
            CheckPostDamageFlow(false)
        end

    -- 6.3 활 딜러 정밀사격: Space 홀드 차징 -> 떼면 조준 시작
    elseif Battle.subState == "SNIPE_CHARGE" then
        local realDt = dt
        local okReal, rdt = pcall(function() return GetDeltaTime() end)
        if okReal and type(rdt) == "number" and rdt > 0 then realDt = math.min(rdt, 0.05) end

        local sCfg = SKILL_CFG.snipe or {}
        local spaceDown = false
        pcall(function() spaceDown = IsInputKeyDown("Space") end)
        if S.InputLock <= 0 and (spaceDown or pressed["Space"]) then
            Battle.snipeHolding = true
            Battle.snipeHoldSec = math.min(sCfg.maxHoldSec or 1.8, (Battle.snipeHoldSec or 0.0) + realDt)
            local tiers = sCfg.tiers or {}
            local curTier = tiers[1] or Battle.snipeTier
            for _, t in ipairs(tiers) do
                if Battle.snipeHoldSec >= (t.minHoldSec or 0.0) then
                    curTier = t
                end
            end
            Battle.snipeTier = curTier
            local ratio = math.min(1.0, Battle.snipeHoldSec / 1.5)
            SetProgressBarSafe(W.Battle, "ChargeBar", ratio)
            SetChildSlider(W.Battle, "TimingSlider", math.max(0.02, math.min(0.98, ratio)))
            SetChildText(W.Battle, "TimingResult",
                string.format("차징 %.2fs → %s (Space 떼면 조준 시작!)", Battle.snipeHoldSec, curTier.label or ""))
        elseif Battle.snipeHolding and not spaceDown then
            -- 손을 뗌 -> 조준 바늘 시작!
            Battle.subState = "SNIPE_AIM"
            Battle.timingPos = 0.04
            Battle.timingSpeed = sCfg.sweepSpeed or 1.15
            S.InputLock = 0.12
            local tier = Battle.snipeTier or { halfMs = 120.0, mult = 2.0, label = "차징 없음 (x2.0)" }
            SetChildText(W.Battle, "TimingPrompt",
                string.format("🎯 정밀사격 조준! %s — 중앙에서 [SPACE / 클릭]!", tier.label or ""))
            SetChildText(W.Battle, "TimingResult",
                string.format("허용 오차: ±%.0fms  |  명중 시 x%.1f  |  이탈 시 0 DMG!", tier.halfMs or 120.0, tier.mult or 2.0))
            SafePlaySound(SOUNDS.step, 0.5, 1.35)
        end

    -- 6.3 활 딜러 정밀사격: 조준 바늘
    elseif Battle.subState == "SNIPE_AIM" then
        local reachedEnd = AdvanceTimingNeedle(dt)
        if Run.debugJudgeWindow then
            local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
            local multWin = hasSoftSkill and (JUDGE_CFG.softSkillMult or 1.3) or 1.0
            local offMs = GetTimingOffsetMs()
            local pHalf = BattleClock.ClampHalfWindowMs((JUDGE_CFG.attackPerfectMs or 50.0) * multWin)
            local gHalf = BattleClock.ClampHalfWindowMs((JUDGE_CFG.attackGoodMs or 120.0) * multWin)
            SetChildText(W.Battle, "TimingResult",
                string.format("[DBG] 오차 %+.0fms | PERFECT ±%.0fms | GOOD ±%.0fms", offMs, pHalf, gHalf))
        end

        if S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmSnipeAim(false)
        elseif reachedEnd then
            ConfirmSnipeAim(true)
        end

    -- 6.4 마법사 주문 캐스팅: 3초 내 W/A/S/D 10개 순서 입력 (키당 ATK ×0.4, 오입력 시 진행 안 됨)
    elseif Battle.subState == "MAGE_QTE" then
        local realDt = dt
        local okReal, rdt = pcall(function() return GetDeltaTime() end)
        if okReal and type(rdt) == "number" and rdt > 0 then realDt = math.min(rdt, 0.05) end
        Battle.qteTimer = Battle.qteTimer - realDt
        RefreshQteUI()

        local seq = Battle.qteSeq or {}
        local idx = Battle.qteIdx or 1
        local curItem = seq[idx]
        if S.InputLock <= 0 and curItem then
            if pressed[curItem.key] then
                Battle.qteHits = (Battle.qteHits or 0) + 1
                Battle.qteIdx = idx + 1
                Run.perfectHits = Run.perfectHits + 1
                SafePlaySound(SOUNDS.chime, 0.72, math.min(1.9, 1.0 + Battle.qteHits * 0.09))
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(0, 0, 1.5), 1.0 + math.min(1.2, Battle.qteHits * 0.12))

                local nextItem = seq[Battle.qteIdx]
                Battle.qteCurrent = nextItem
                if nextItem then
                    SetChildText(W.Battle, "QteKeyText", "[ " .. nextItem.label .. " ]")
                    local preview = {}
                    for i = Battle.qteIdx, #seq do
                        table.insert(preview, (i == Battle.qteIdx) and ("▶" .. seq[i].label) or seq[i].label)
                    end
                    local seqStr = table.concat(preview, " ")
                    SetChildText(W.Battle, "QteSeqText", seqStr)
                    SetChildText(W.Battle, "QteFeedbackText",
                        string.format("⚡ %d/%d 성공! %s", Battle.qteHits, #seq, seqStr))
                end
                RefreshQteUI()
            else
                for _, item in ipairs(PartyData.QTE_KEY_POOL) do
                    if item.key ~= curItem.key and pressed[item.key] then
                        SafePlaySound(SOUNDS.step, 0.45, 0.65)
                        SetChildText(W.Battle, "QteFeedbackText",
                            string.format("⚠ 오입력! [%s] 를 누르세요! (%d/%d)", curItem.label, Battle.qteHits or 0, #seq))
                        break
                    end
                end
            end
        end

        if Battle.qteTimer <= 0 or (Battle.qteIdx or 1) > #seq then
            local mCfg = SKILL_CFG.mageCast or {}
            local hits = Battle.qteHits or 0
            local mult = hits * (mCfg.perKeyMult or 0.40)
            local active = GetActiveHero()
            Run.totalTurns = Run.totalTurns + 1
            if hits <= 0 then
                active.acted = true
                SetChildVisible(W.Battle, "QtePanel", false)
                SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", false)
                Battle.log1 = string.format("✨ [%s] 주문 캐스팅 실패 (0/%d 입력 → 0 DMG)", active.name, #seq)
                SetBattleBanner("✨ 주문 캐스팅 실패 (0 DMG)", 1.0)
                RefreshBattleUI()
                Battle.subState = "POST_SUPPORT"
                Battle.stateTimer = 0.75
            else
                Battle.pendingForceAoe = mCfg.isAoe or false
                ExecutePlayerDamage(mult, string.format("✨ 주문 캐스팅 %d/%d (x%.1f) ✨", hits, #seq, mult), GetHeroEffectiveAtk(active), true)
            end
        end

    elseif Battle.subState == "PLAYER_ACTION" then
        Battle.stateTimer = Battle.stateTimer - dt
        local targetEnemy = Battle.enemies and Battle.enemies[Battle.pendingTargetEnemyIdx or Battle.selectedEnemyIdx or 1]
        local heroActor = GetSlotActor(Battle.activeSlot)
        if heroActor and heroActor:IsValid() and not Battle.pendingRanged then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 0.85)
            local lunge = 0.55 + math.sin(progress * math.pi) * 2.4
            local dir = Dir2DToEnemy(SLOT_POSITIONS[Battle.activeSlot], targetEnemy)
            heroActor.Location = SLOT_POSITIONS[Battle.activeSlot] + FVector(dir.x * lunge, dir.y * lunge, 0.0)
        end

        if not Battle.actionApplied and Battle.stateTimer <= 0.48 then
            Battle.actionApplied = true
            if targetEnemy then
                ApplyHeroDamageWithBuffs(
                    Battle.activeSlot,
                    targetEnemy,
                    Battle.pendingDamage,
                    Battle.pendingIsSkill and "SKILL" or "ATTACK",
                    Battle.pendingForceAoe or false
                )
            end
            Battle.pendingForceAoe = false
            local isBig = (string.find(Battle.pendingGrade or "", "PERFECT") ~= nil)
                or (string.find(Battle.pendingGrade or "", "캐스팅") ~= nil)
                or (string.find(Battle.pendingGrade or "", "정밀사격") ~= nil)
            local vfxScale = isBig and 2.3 or (Battle.pendingIsSkill and 1.85 or 1.25)
            SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(targetEnemy) + FVector(0, 0, 1.5), vfxScale)
            SafePlaySound(isBig and SOUNDS.heavy or SOUNDS.hit, isBig and 0.85 or 0.7, isBig and 1.15 or 1.0)
            StartCameraShake(isBig and 0.95 or (Battle.pendingIsSkill and 0.6 or 0.35))
            if isBig or Battle.pendingIsSkill then
                StartHitStop(isBig and 0.10 or 0.06, 0.12)
            end
            RefreshBattleUI()
        end

        if Battle.stateTimer <= 0 then
            -- 6.5 성기사 강화(스켈레탈+애니메이션 해금): 기본 공격 시 같은 턴에 1회 추가 기본 공격!
            local pBuff = GetPaladinBuffForSlot(Battle.activeSlot)
            if pBuff and pBuff.hasAnim and Battle.pendingAction == "ATTACK"
               and not Battle.usedPaladinExtraAttack and not AreAllEnemiesDead() then
                Battle.usedPaladinExtraAttack = true
                local active = GetActiveHero()
                if active then active.acted = false end
                Battle.subState = "PLAYER_CHOICE"
                SetBattleBanner("⚜ 성기사 강화! 기본 공격 1회 추가 발동!!", 0.95)
                M.TriggerCommand("ATTACK")
                return
            end
            CheckPostDamageFlow(true)
        end

    elseif Battle.subState == "SUMMON_FOLLOWUP" then
        Battle.stateTimer = Battle.stateTimer - dt
        local targetEnemy = Battle.enemies and Battle.enemies[Battle.summonTargetIdx or Battle.selectedEnemyIdx or 1]
        local sActor = Actors.BattleSummon
        if sActor and sActor:IsValid() then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 0.72)
            local lunge = math.sin(progress * math.pi) * 2.2
            local dir = Dir2DToEnemy(SUMMON_POS, targetEnemy)
            sActor.Location = SUMMON_POS + FVector(dir.x * lunge, dir.y * lunge, math.sin(progress * math.pi) * 0.35)
        end
        if not Battle.summonApplied and Battle.stateTimer <= 0.36 then
            Battle.summonApplied = true
            if targetEnemy and targetEnemy.hp > 0 then
                ApplyDamageToEnemy(targetEnemy, Battle.summonDmg or 24, "SUMMON")
                SafePlayVFX(Actors.BattleVFX_Enemy, GetEnemyPos(targetEnemy) + FVector(0, 0, 1.4), 1.8)
            end
            SafePlaySound(SOUNDS.hit, 0.8, 1.3)
            StartCameraShake(0.45)
            RefreshBattleUI()
        end
        if Battle.stateTimer <= 0 then
            SyncSummonActorVisual()
            CheckPostDamageFlow(false)
        end

    elseif Battle.subState == "POST_SUPPORT" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            AdvanceTurn()
        end

    elseif Battle.subState == "BOSS_PHASE2" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            AdvanceTurn()
        end

    elseif Battle.subState == "PRE_ENEMY" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            BeginEnemyTurn(Battle.activeEnemyIdx)
        end

    elseif Battle.subState == "ENEMY_CHARGE" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            AdvanceTurn()
        end

    -- Step 5 핵심: 실시간 연타 판정 (GetDeltaTime() 실제 시간 + BattleClock)
    elseif Battle.subState == "ENEMY_REALTIME" then
        local seq = Battle.rtSeq
        if not seq then
            AdvanceTurn()
            return
        end

        local realDt = dt
        local okReal, rdt = pcall(function() return GetDeltaTime() end)
        if okReal and type(rdt) == "number" and rdt > 0 then
            realDt = math.min(rdt, 0.05)
        end

        local inputMap = (S.InputLock <= 0) and {
            A = pressed["A"],
            D = pressed["D"],
            W = pressed["W"],
            S = pressed["S"],
            E = pressed["E"],
        } or {}

        local finished = seq:Update(realDt, inputMap)

        -- 슬라이더 및 3D 적 예비동작/돌진을 다음 미판정 타격의 timeMs에 직접 동기화
        local nowMs = seq.clock:NowMs()
        local nextHit = nil
        for _, h in ipairs(seq.hits) do
            if not h.resolved then
                nextHit = h
                break
            end
        end
        local enemy = GetActiveEnemy()
        local enemyActor = GetEnemyActor(enemy)
        local eBasePos = GetEnemyPos(enemy)
        local allowVertical = S.HasEvoFeature("3d")

        if nextHit then
            local signedMs = nowMs - nextHit.timeMs
            local sliderVal = 0.5 + (signedMs / (REALTIME_TRACK_HALF_MS * 2.0))
            SetChildSlider(W.Battle, "TimingSlider", math.max(0.02, math.min(0.98, sliderVal)))

            local lockRemainMs = math.max(0.0, (seq.inputLockUntil or 0.0) - nowMs)
            local lockTag = (lockRemainMs > 0) and string.format(" [잠금 %.0fms]", lockRemainMs) or ""
            SetChildText(W.Battle, "TimingPrompt",
                string.format("[%d/%d타] %s%s",
                    nextHit.index, #seq.hits,
                    GetSafeHintText(nextHit.cellPreset or "SINGLE", allowVertical, nextHit),
                    lockTag))
            if Run.debugJudgeWindow then
                SetChildText(W.Battle, "TimingResult",
                    string.format("[DBG] 시계 %.0fms | 오차 %+.0fms | 회피 ±%.0fms | 쳐내기 ±%.0fms | 잠금 %.0fms",
                        nowMs, signedMs, nextHit.dodgeHalfMs or 150, nextHit.parryHalfMs or 70, lockRemainMs))
            end

            -- 3단계 오디오 사운드 큐 예고 (타격 220ms 전)
            if HasTelegraph(nextHit, "audio") and HasBattleFeature("audio")
               and signedMs >= -220.0 and not (Battle.rtCuePlayed and Battle.rtCuePlayed[nextHit.index]) then
                Battle.rtCuePlayed = Battle.rtCuePlayed or {}
                Battle.rtCuePlayed[nextHit.index] = true
                SafePlaySound(SOUNDS.chime, 0.85, 1.85)
            end

            -- 6단계 빛 눈부심 공격 (타격 280ms 전 백색 번쩍임)
            if HasTelegraph(nextHit, "flash") and HasBattleFeature("light")
               and signedMs >= -280.0 and not (Battle.rtFlashPlayed and Battle.rtFlashPlayed[nextHit.index]) then
                Battle.rtFlashPlayed = Battle.rtFlashPlayed or {}
                Battle.rtFlashPlayed[nextHit.index] = true
                StartCameraFade(0.82, 0.0, 0.28, 1.0, 1.0, 0.94, false)
            end

            -- 3D 적 돌진 / 5단계 페인트(가짜 동작) / 7단계 그림자 공중 낙하 텔레그래프
            if enemyActor and enemyActor:IsValid() then
                local primarySlot = (Battle.rtTargetSlots and Battle.rtTargetSlots[1]) or 1
                local dirToHero = Dir2DToPos(eBasePos, SLOT_POSITIONS[primarySlot])
                local offset = 0.0
                local zLift = 0.0
                local useFeint = HasTelegraph(nextHit, "feint") and HasBattleFeature("anim")
                local useShadowDrop = HasTelegraph(nextHit, "shadow") and HasBattleFeature("shadow")

                if useShadowDrop then
                    -- 공중 도약 후 0ms에 급강하
                    if signedMs >= -550.0 and signedMs <= 0.0 then
                        local t = (signedMs + 550.0) / 550.0
                        zLift = math.sin(t * math.pi) * 4.2
                        offset = t * 1.9
                    elseif signedMs > 0.0 and signedMs <= 160.0 then
                        local t = 1.0 - (signedMs / 160.0)
                        offset = t * 1.9
                    end
                else
                    if useFeint and signedMs >= -540.0 and signedMs < -340.0 then
                        -- 가짜 예비 돌진 (페인트)
                        local t = (signedMs + 540.0) / 200.0
                        offset = math.sin(t * math.pi) * 1.15
                    elseif signedMs >= -340.0 and signedMs < -120.0 then
                        local t = (signedMs + 340.0) / 220.0
                        offset = -0.65 * math.sin(t * math.pi * 0.5)
                    elseif signedMs >= -120.0 and signedMs <= 140.0 then
                        local t = (signedMs + 120.0) / 260.0
                        offset = -0.65 + 2.55 * math.sin(t * math.pi)
                    end
                end
                enemyActor.Location = eBasePos + FVector(dirToHero.x * offset, dirToHero.y * offset, zLift)
            end
        else
            SetChildSlider(W.Battle, "TimingSlider", 0.5)
            if enemyActor and enemyActor:IsValid() then
                enemyActor.Location = eBasePos
            end
        end

        -- 아군 회피 스텝 연출
        if Battle.rtDodgeVisualTimer and Battle.rtDodgeVisualTimer > 0 then
            Battle.rtDodgeVisualTimer = Battle.rtDodgeVisualTimer - realDt
            local t = math.max(0.0, Battle.rtDodgeVisualTimer / 0.28)
            local amt = math.sin(t * math.pi) * 0.85
            local dk = Battle.rtDodgeKey or "A"
            local offVec = (dk == "A") and FVector(0, -amt, 0)
                or (dk == "D") and FVector(0, amt, 0)
                or (dk == "W") and FVector(0, 0, amt * 0.8)
                or FVector(-amt * 0.7, 0, 0)
            for _, slot in ipairs(Battle.rtTargetSlots or {}) do
                local ha = GetSlotActor(slot)
                if ha and ha:IsValid() then
                    ha.Location = SLOT_POSITIONS[slot] + offVec
                end
            end
        end

        if finished or seq.finished then
            if enemyActor and enemyActor:IsValid() then
                enemyActor.Location = eBasePos
            end
            for _, slot in ipairs(Battle.rtTargetSlots or {}) do
                local ha = GetSlotActor(slot)
                if ha and ha:IsValid() then
                    ha.Location = SLOT_POSITIONS[slot]
                end
            end
            Battle.rtSeq = nil
            SetChildVisible(W.Battle, "TimingPanel", false)
            SetDodgeGridVisual(nil, false)

            if AreAllEnemiesDead() then
                CheckPostDamageFlow(false)
            elseif #GetAliveActiveSlots() == 0 then
                if HasAnyAliveReserve() and EmergencyTagInReservesIfWiped() then
                    BuildRoundTurnQueue()
                    AdvanceTurn()
                else
                    Battle.subState = "DEFEAT"
                    Battle.stateTimer = 1.35
                    StartCameraFade(0.0, 0.75, 1.1, 0.35, 0.02, 0.04, true)
                    Battle.log1 = "출전·대기 원정대원 전원이 쓰러지고 말았다..."
                    Battle.log2 = "체크포인트에서 다시 도전할 수 있습니다."
                    SetBattleBanner("DEFEAT...", 1.3)
                    EmitBattleEnded("DEFEAT")
                    RefreshBattleUI()
                end
            else
                CheckPostDamageFlow(false)
            end
        end

    elseif Battle.subState == "VICTORY" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            FinishBattleVictory()
        end

    elseif Battle.subState == "DEFEAT" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            M.Flow.EnterGameOver()
        end
    end
end

return M
