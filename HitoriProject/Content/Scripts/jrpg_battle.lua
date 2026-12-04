-- 전투 (소유: A): 턴 진행, 명령, 타이밍 판정, 적 행동, 파티 교체, 승패 처리

local S         = require("jrpg_session")
local Util      = require("jrpg_util")
local UI        = require("jrpg_ui")
local PartyData = require("jrpg_data_party")
local EnemyData = require("jrpg_data_enemy")

local M = {}

-- 다른 모듈로 넘어가는 함수. jrpg_main.lua가 채운다.
--   EnterField(showWelcomeToast), EnterEndingCutscene(), EnterGameOver()
M.Flow = {}

local Actors, Run, W, SOUNDS = S.Actors, S.Run, UI.W, Util.SOUNDS
local SafePlaySound = Util.SafePlaySound
local SafePlayVFX = Util.SafePlayVFX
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

-- Fixed 3D Battle Arena Slot Positions, Facings & Actor Names (Slots 1..3)
-- Rear-angle over-the-shoulder Expedition 33 crescent formation facing the enemy ahead
local SLOT_ACTORS = { "BattleHero_1", "BattleHero_2", "BattleHero_3" }
local SLOT_POSITIONS = {
    FVector(-3.10, -36.85, 0.0),  -- Slot 1: Center-left foreground
    FVector(-2.00, -39.20, 0.0),  -- Slot 2: Left flank midground
    FVector(-1.50, -33.75, 0.0),  -- Slot 3: Right flank midground (above bottom-right HUD)
}
local SLOT_YAWS = { 19.0, 50.0, -31.0 }
local SUMMON_POS = FVector(-0.55, -37.25, 0.0)
local SUMMON_YAW = 32.0

local BattleEnemyBasePos = FVector(1.20, -35.35, 0.0)
local BattleEnemyBaseYaw = 195.0

-- Rear-angle behind-party battle cameras looking past the heroes toward the looming enemy
local BattleCamIntroStartPos    = FVector(-9.80, -36.90, 2.60)
local BattleCamIntroStartTarget = FVector(1.20,  -35.35, 0.85)
local BattleCamDefaultPos       = FVector(-8.50, -36.55, 2.30)
local BattleCamDefaultTarget    = FVector(1.20,  -35.35, 0.72)

local BattleSlotCamOffsets = {
    FVector(0.35, -0.15, -0.05),
    FVector(0.25, -0.65, -0.05),
    FVector(0.25,  0.55, -0.05),
}

local function GetBattleChoiceCam(slotIdx)
    local off = BattleSlotCamOffsets[slotIdx or 1] or FVector(0, 0, 0)
    return BattleCamDefaultPos + off, BattleCamDefaultTarget
end

local function Dir2DToEnemy(fromPos)
    local dx = BattleEnemyBasePos.x - fromPos.x
    local dy = BattleEnemyBasePos.y - fromPos.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return FVector(1, 0, 0) end
    return FVector(dx / len, dy / len, 0.0)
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
        g:SetBool("IsGuarding", m.guarding)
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
        if m.hp > 0 then return true end
    end
    return false
end

-- Speed-sorted turn order (준원 바바리안은 체력이 낮을수록 SPD가 급상승해 턴 순서가 앞당겨짐!)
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

local function FindNextUnactedAliveSlot()
    local order = GetSortedTurnSlots()
    for _, i in ipairs(order) do
        local m = Run.party[i]
        if m and m.hp > 0 and not m.acted then
            return i
        end
    end
    return nil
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
        targetPos = BattleEnemyBasePos + FVector(0, 0, (Battle.enemy and Battle.enemy.isBoss) and 3.8 or 2.8)
    else
        local slot = Battle.activeSlot or 1
        local base = SLOT_POSITIONS[slot]
        local dir = Dir2DToEnemy(base)
        targetPos = base + FVector(dir.x * 0.55, dir.y * 0.55, 2.75)
    end

    if marker and marker:IsValid() then marker.Location = targetPos end
    if light and light:IsValid() then light.Location = targetPos + FVector(0, 0, 0.5) end
end

local function RefreshBattleUI()
    UI.RefreshBattle(Battle, GetActiveHero(), GetSortedTurnSlots())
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

local function BeginPlayerChoice(showCutIn)
    Battle.subState = "PLAYER_CHOICE"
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
    PositionBattleTurnMarker(false, false)
    local camPos, camTgt = GetBattleChoiceCam(Battle.activeSlot)
    AimCamera(Actors.BattleCamera, camPos, camTgt)
    if showCutIn and active then
        SetBattleBanner(active.display .. "의 턴", 0.85)
    end
    RefreshBattleUI()
end

local function OpenReserveSwapMenu()
    if S.State ~= "BATTLE" or Battle.subState ~= "PLAYER_CHOICE" or S.HelpOpen then return end
    Battle.subState = "SWAP_MENU"
    S.InputLock = 0.16
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetChildVisible(W.Battle, "SwapPanel", true)
    UI.RefreshSwapPanel(GetActiveHero())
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

-- Party Substitution WITH Exit (SWAP_OUT) & Entry (SWAP_IN) 3D Motions!
function M.ConfirmReserveSwap(reserveIdx)
    if S.State ~= "BATTLE" or Battle.subState ~= "SWAP_MENU" or S.HelpOpen then return end
    local incoming = Run.reserve[reserveIdx]
    if not incoming then return end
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
    Battle.swapDur = 0.42
    Battle.stateTimer = Battle.swapDur
    S.InputLock = 0.25

    SetChildVisible(W.Battle, "SwapPanel", false)
    SetChildVisible(W.Battle, "CommandPanel", false)

    -- Outgoing hero turns back and sprints off the battlefield!
    local heroActor = GetSlotActor(slotIdx)
    if heroActor and heroActor:IsValid() then
        heroActor.Rotation = FRotator(0, (SLOT_YAWS[slotIdx] or 0.0) + 180.0, 0)
        SetBattleAnim(heroActor, "IsGuarding", false)
        SetBattleAnim(heroActor, "IsRunning", true)
    end
    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slotIdx] + FVector(0, 0, 1.0), 1.3)
    SafePlaySound(SOUNDS.step, 0.7, 1.1)
    Battle.log1 = string.format("🔄 [%s] 전장 이탈 중... → 신규 [%s] 투입 준비!", outgoing.display, incoming.display)
    Battle.log2 = "파티원 교체 진행 중!"
    SetBattleBanner(string.format("🔄 %s 퇴장  →  %s 투입!", outgoing.name, incoming.name), 1.2)
    RefreshBattleUI()
end

-- Helper: Check Victory / Boss Phase 2 / Summon Follow-Up / Next Turn
local AdvanceAfterHeroAction, CheckPostDamageFlow

CheckPostDamageFlow = function(allowSummonFollowup)
    if Battle.enemyHp <= 0 then
        Battle.subState = "VICTORY"
        Battle.stateTimer = 1.75
        SetBattleAnim(Actors.BattleEnemy, "IsDead", true)
        for i = 1, 3 do
            if Run.party[i].hp > 0 then SetBattleAnim(GetSlotActor(i), "IsVictory", true) end
        end
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.6), 2.5)
        StartCameraShake(Battle.enemy.isBoss and 1.2 or 0.45)
        SafePlaySound(SOUNDS.heavy, 0.8, 1.1)
        Battle.log1 = Battle.enemy.name .. "를 물리쳤다!! VICTORY!!"
        Battle.log2 = string.format("파티 보상 획득: +%d Gold!", Battle.enemy.gold)
        SetBattleBanner(Battle.enemy.isBoss and "🏆 FINAL BOSS DEFEATED!! 🏆" or "✨ VICTORY!! ✨", 1.7)
        RefreshBattleUI()
        return
    end

    if Battle.enemy.isBoss and Battle.bossPhase == 1 and Battle.enemyHp <= math.floor(Battle.enemy.maxHp * 0.5) then
        Battle.bossPhase = 2
        Battle.subState = "BOSS_PHASE2"
        Battle.stateTimer = 1.75
        PositionBattleTurnMarker(true, false)
        SetBattleAnim(Actors.BattleEnemy, "DoSkill", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.8), 2.8)
        StartCameraShake(1.6)
        StartHitStop(0.16, 0.10)
        StartCameraFade(0.55, 0.0, 0.7, 0.85, 0.05, 0.08, false)
        SafePlaySound(SOUNDS.heavy, 0.95, 0.65)
        AimCamera(Actors.BattleCamera, FVector(-3.8, -36.2, 1.55), BattleEnemyBasePos + FVector(0.0, 0.0, 1.95))
        Battle.log1 = "심연의 군주가 분노로 포효한다! 🔥 BOSS PHASE 2 각성!!"
        Battle.log2 = "공격력 상승 + 전체 공격 메테오 패턴 해금!"
        SetBattleBanner("🔥 BOSS PHASE 2 · 심연 각성!! 🔥", 1.7)
        RefreshBattleUI()
        return
    end

    -- 정환 코치님 수호령 소환 중이면 매 공격 후 협동 추격타 발동!
    if allowSummonFollowup and Battle.summonTurns and Battle.summonTurns > 0 then
        Battle.subState = "SUMMON_FOLLOWUP"
        Battle.stateTimer = 0.72
        Battle.summonApplied = false
        Battle.summonDmg = 16 + (Battle.summonPower or 1) * 9 + math.random(-2, 3)
        SyncSummonActorVisual()
        SetBattleAnim(Actors.BattleSummon, "DoAttack", true)
        AimCamera(Actors.BattleCamera, FVector(-5.2, -38.4, 2.00), BattleEnemyBasePos + FVector(0.0, 0.0, 1.25))
        Battle.log1 = string.format("👻 그림자 수호령의 협동 추격!! %s에게 추가 %d 데미지!", Battle.enemy.name, Battle.summonDmg)
        Battle.log2 = string.format("수호령 유지 남은 턴: %d턴", Battle.summonTurns)
        SetBattleBanner(string.format("👻 수호령 협동 추격! (-%d)", Battle.summonDmg), 0.95)
        RefreshBattleUI()
        return
    end

    AdvanceAfterHeroAction()
end

AdvanceAfterHeroAction = function()
    local nextSlot = FindNextUnactedAliveSlot()
    if nextSlot then
        Battle.activeSlot = nextSlot
        local m = Run.party[nextSlot]
        Battle.log1 = string.format("다음 턴: %s! 명령을 선택하거나 [5/Q]로 대기 파티원 교체!", m.display)
        Battle.log2 = string.format("고유 스킬: %s (%s · MP %d)", m.skillName, m.skillDesc, m.skillCost)
        BeginPlayerChoice(true)
    else
        Battle.subState = "PRE_ENEMY"
        Battle.stateTimer = 0.65
        PositionBattleTurnMarker(true, false)
        SetBattleBanner("⚔ 적의 턴 :  " .. Battle.enemy.name .. " ⚔", 0.85)
        RefreshBattleUI()
    end
end

local function ExecutePlayerDamage(mult, gradeLabel, customBaseDmg, isRangedSpell)
    local active = GetActiveHero()
    local isSkill = (Battle.pendingAction == "SKILL")
    local effAtk = GetHeroEffectiveAtk(active)
    local baseDmg = customBaseDmg or (isSkill and math.floor(effAtk * active.skillMult) or effAtk)
    local variance = math.random(-2, 3)
    local finalDmg = math.max(1, math.floor((baseDmg + variance) * mult))

    Battle.subState = "PLAYER_ACTION"
    Battle.stateTimer = 0.90
    Battle.actionApplied = false
    Battle.pendingDamage = finalDmg
    Battle.pendingGrade = gradeLabel
    Battle.pendingIsSkill = isSkill
    Battle.pendingRanged = isRangedSpell or false
    active.acted = true

    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "QtePanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), isSkill and "DoSkill" or "DoAttack", true)
    AimCamera(Actors.BattleCamera, FVector(-4.6, -38.8, 2.05), BattleEnemyBasePos + FVector(0.0, 0.0, 1.35))

    Battle.log1 = string.format("[%s] %s! %s에게 %d 데미지!",
        active.name, isSkill and active.skillName or "공격", Battle.enemy.name, finalDmg)
    Battle.log2 = string.format("판정: %s", gradeLabel)
    SetBattleBanner(active.name .. " · " .. gradeLabel .. string.format(" (-%d)", finalDmg), 1.15)
    RefreshBattleUI()
end

-- Mage QTE Helper: Pick next distinct key from QTE_KEY_POOL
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

local function ExecutePartyHealSkill(active, mult, skillTitle)
    active.acted = true
    Run.totalTurns = Run.totalTurns + 1
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
    local revivedAny = false
    for i = 1, 3 do
        local m = Run.party[i]
        if m.hp <= 0 then
            m.hp = math.floor(m.maxHp * 0.40)
            SetBattleAnim(GetSlotActor(i), "IsDead", false)
            revivedAny = true
        else
            m.hp = math.min(m.maxHp, m.hp + math.floor(m.maxHp * (mult or 0.45)))
        end
        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.4), 1.6)
    end
    SafePlaySound(SOUNDS.chime, 0.85, 1.35)
    Battle.log1 = string.format("[%s] %s 발동! 파티 전원 회복! %s",
        active.name, skillTitle, revivedAny and "(쓰러진 동료 부활!)" or "")
    Battle.log2 = "다음 캐릭터의 턴으로 넘어갑니다..."
    SetBattleBanner(string.format("💚 %s · %s (전체 회복!) 💚", active.name, skillTitle), 1.25)
    RefreshBattleUI()
    Battle.subState = "POST_SUPPORT"
    Battle.stateTimer = 0.90
end

function M.TriggerCommand(cmd)
    if S.State ~= "BATTLE" or Battle.subState ~= "PLAYER_CHOICE" or S.HelpOpen then return end
    local active = GetActiveHero()
    if not active then return end

    if cmd == "SWITCH" then
        OpenReserveSwapMenu()
        return
    end

    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)

    if cmd == "ATTACK" then
        Battle.pendingAction = "ATTACK"
        Battle.subState = "TIMING_INPUT"
        Battle.timingPos = 0.05
        Battle.timingDir = 1
        Battle.timingSpeed = (Battle.enemy.isBoss and 1.35 or 1.15) * (hasSoftSkill and 0.86 or 1.0)
        Battle.timingElapsed = 0.0
        S.InputLock = 0.16
        SetChildVisible(W.Battle, "CommandPanel", false)
        SetChildVisible(W.Battle, "TimingPanel", true)
        SetTimingZoneVisual(hasSoftSkill)
        SetChildText(W.Battle, "TimingPrompt",
            string.format("⚡ [%s] 일반 공격 타이밍! 황금 구간에서 [SPACE / ENTER / 클릭]!%s",
                active.name, hasSoftSkill and " (소프트 스킬 완화!)" or ""))
        SetChildText(W.Battle, "TimingResult", "GOOD x1.0  |  GREAT x1.25  |  ★ PERFECT x1.5 ★")
        SafePlaySound(SOUNDS.step, 0.4, 1.2)

    elseif cmd == "SKILL2" then
        if not active.skill2Name then return end
        local cost = active.skill2Cost or 16
        if active.mp < cost then
            SetBattleBanner(string.format("%s의 MP가 부족합니다! (필요 MP: %d)", active.name, cost), 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        active.mp = active.mp - cost
        ExecutePartyHealSkill(active, active.skill2Mult or 0.48, active.skill2Name)

    elseif cmd == "SKILL" then
        if active.mp < active.skillCost then
            SetBattleBanner(string.format("%s의 MP가 부족합니다! (필요 MP: %d)", active.name, active.skillCost), 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        active.mp = active.mp - active.skillCost

        -- [성민 · 회피 탱커] 도발: 2턴 어그로 집중 + 회피·방어 태세
        if active.skillType == "TAUNT" then
            active.acted = true
            active.guarding = true
            Run.totalTurns = Run.totalTurns + 1
            Battle.tauntSlot = Battle.activeSlot
            Battle.tauntTurns = 2
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", true)
            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(0, 0, 1.5), 2.0)
            SafePlaySound(SOUNDS.heavy, 0.65, 1.25)
            StartCameraShake(0.32)
            Battle.log1 = string.format("🛡 [%s] 도발 발동!! 2턴 동안 적의 단일 공격을 자신에게 집중!", active.name)
            Battle.log2 = "회피 타이밍 대폭 유리 + 방어 태세 활성화!"
            SetBattleBanner("🛡 성민 · 도발!! (2턴 어그로 집중 + 회피 태세)", 1.25)
            RefreshBattleUI()
            Battle.subState = "POST_SUPPORT"
            Battle.stateTimer = 0.85
            return
        end

        -- [승현 코치님 · 소프트 스킬 서포터] 소프트 스킬: 2턴 동안 팀 전체 타이밍 판정 대폭 완화!
        if active.skillType == "SOFT_SKILL" then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            Battle.softSkillTurns = 2
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            for i = 1, 3 do
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.5), 1.7)
            end
            SafePlaySound(SOUNDS.chime, 0.85, 1.45)
            Battle.log1 = string.format("✨ [%s] 소프트 스킬 발동!! 팀원의 사기가 크게 올랐습니다!", active.name)
            Battle.log2 = "2턴 동안 모든 공격·속사·회피 타이밍 판정 칸이 훨씬 널널해집니다!"
            SetBattleBanner("✨ 소프트 스킬 발동! 2턴 간 타이밍 판정 대폭 완화!! ✨", 1.4)
            RefreshBattleUI()
            Battle.subState = "POST_SUPPORT"
            Battle.stateTimer = 0.95
            return
        end

        -- [정환 코치님 · 소환사] 수호령 소환: 3턴 간 전장 소환 + 즉시 협동 일격!
        if active.skillType == "SUMMON" then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            local wasActive = (Battle.summonTurns and Battle.summonTurns > 0)
            Battle.summonTurns = 3
            Battle.summonPower = math.min(3, (Battle.summonPower or 0) + 1)
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            SyncSummonActorVisual()
            SafePlayVFX(Actors.BattleVFX_Hero, SUMMON_POS + FVector(0, 0, 1.3), 2.4)
            SafePlaySound(SOUNDS.chime, 0.85, 0.9)
            StartCameraShake(0.40)

            -- Summon immediately launches an opening strike!
            Battle.subState = "SUMMON_FOLLOWUP"
            Battle.stateTimer = 0.85
            Battle.summonApplied = false
            Battle.summonDmg = math.floor(GetHeroEffectiveAtk(active) * active.skillMult) + Battle.summonPower * 8
            SetBattleAnim(Actors.BattleSummon, "DoAttack", true)
            AimCamera(Actors.BattleCamera, FVector(-5.2, -38.4, 2.05), BattleEnemyBasePos + FVector(0, 0, 1.3))
            Battle.log1 = string.format("👻 [%s] %s! (Lv.%d · 3턴 유지 + 매 공격 후 추가 협동타!)",
                active.name, wasActive and "수호령 각성 강화" or "그림자 수호령 소환", Battle.summonPower)
            Battle.log2 = string.format("소환 즉시 적에게 %d 데미지 돌격!", Battle.summonDmg)
            SetBattleBanner(string.format("👻 수호령 소환 Lv.%d!! (-%d)", Battle.summonPower, Battle.summonDmg), 1.3)
            RefreshBattleUI()
            return
        end

        -- [종곤 · 활 딜러] 속사: 타이밍 맞추면 실패할 때까지 무한 연속 사격!
        if active.skillType == "RAPID_FIRE" then
            Battle.pendingAction = "SKILL"
            Battle.subState = "RAPID_FIRE_INPUT"
            Battle.rapidHits = 0
            Battle.rapidTotalDmg = 0
            Battle.timingPos = 0.06
            Battle.timingDir = 1
            Battle.timingSpeed = hasSoftSkill and 1.05 or 1.22
            Battle.timingElapsed = 0.0
            S.InputLock = 0.16
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetChildVisible(W.Battle, "TimingPanel", true)
            SetTimingZoneVisual(hasSoftSkill)
            SetChildText(W.Battle, "TimingPrompt",
                string.format("🏹 [%s] 속사! 구간을 맞추면 실패할 때까지 계속 발사! [SPACE / 클릭]", active.name))
            SetChildText(W.Battle, "TimingResult", "연속 사격 : 0연타  |  누적 데미지 : 0  (실패 시 즉시 종료!)")
            AimCamera(Actors.BattleCamera, FVector(-5.5, -35.8, 2.05), BattleEnemyBasePos + FVector(0, 0, 1.35))
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.55, 1.3)
            return
        end

        -- [석원 · 마법사 딜러] 주문: 제한시간 내 연속 QTE! 입력할 때마다 새 QTE 등장!
        if active.skillType == "MAGE_QTE" then
            Battle.pendingAction = "SKILL"
            Battle.subState = "MAGE_QTE"
            Battle.qteDuration = hasSoftSkill and 5.5 or 4.5
            Battle.qteTimer = Battle.qteDuration
            Battle.qteHits = 0
            Battle.qteCurrent = nil
            S.InputLock = 0.15
            SetChildVisible(W.Battle, "CommandPanel", false)
            SetChildVisible(W.Battle, "QtePanel", true)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", true)
            AimCamera(Actors.BattleCamera, FVector(-6.2, -37.5, 2.00), BattleEnemyBasePos + FVector(0, 0, 1.35))
            PickNextQteKey()
            SetChildText(W.Battle, "QteTitle",
                string.format("[QTE] [%s] 주문 영창! 제한시간 내 키를 연속 입력!", active.name))
            SetChildText(W.Battle, "QteFeedbackText",
                "표시된 키를 입력하면 즉시 새 QTE 등장! 많이 누를수록 데미지 폭증!")
            RefreshQteUI()
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.65, 1.25)
            return
        end

        -- [준원 · 바바리안] 광폭 일격 및 일반 공격형 스킬
        Battle.pendingAction = "SKILL"
        Battle.subState = "TIMING_INPUT"
        Battle.timingPos = 0.05
        Battle.timingDir = 1
        Battle.timingSpeed = (Battle.enemy.isBoss and 1.45 or 1.25) * (hasSoftSkill and 0.86 or 1.0)
        Battle.timingElapsed = 0.0
        S.InputLock = 0.16
        SetChildVisible(W.Battle, "CommandPanel", false)
        SetChildVisible(W.Battle, "TimingPanel", true)
        SetTimingZoneVisual(hasSoftSkill)
        SetChildText(W.Battle, "TimingPrompt",
            string.format("🔥 [%s] %s! 황금 구간에서 [SPACE / ENTER / 클릭]!%s",
                active.name, active.skillName, hasSoftSkill and " (소프트 스킬 완화!)" or ""))
        SetChildText(W.Battle, "TimingResult",
            string.format("%s (현재 ATK %d · %.2f배 × 타이밍!)", active.skillDesc, GetHeroEffectiveAtk(active), active.skillMult))
        RefreshBattleUI()
        SafePlaySound(SOUNDS.chime, 0.5, 1.25)

    elseif cmd == "GUARD" then
        active.guarding = true
        active.acted = true
        active.mp = math.min(active.maxMp, active.mp + 10)
        Run.totalTurns = Run.totalTurns + 1
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", true)
        SetChildVisible(W.Battle, "CommandPanel", false)
        local guardDir = Dir2DToEnemy(SLOT_POSITIONS[Battle.activeSlot])
        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(guardDir.x * 0.55, guardDir.y * 0.55, 1.3), 1.0)
        SafePlaySound(SOUNDS.chime, 0.5, 0.95)
        Battle.log1 = string.format("[%s] 방어 태세! (받는 피해 55%% 감소, MP +10)", active.name)
        Battle.log2 = "다음 턴으로 넘어갑니다..."
        SetBattleBanner("🛡 " .. active.name .. " 방어 태세! (MP +10)", 0.95)
        RefreshBattleUI()
        Battle.subState = "POST_SUPPORT"
        Battle.stateTimer = 0.70

    elseif cmd == "POTION" then
        if Run.potions <= 0 then
            SetBattleBanner("남은 포션이 없습니다!", 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        Run.potions = Run.potions - 1
        active.acted = true
        Run.totalTurns = Run.totalTurns + 1
        local targetSlot = Battle.activeSlot
        local target = active
        for i = 1, 3 do
            local m = Run.party[i]
            if m.hp > 0 and (m.hp / m.maxHp) < (target.hp / target.maxHp) then
                target = m
                targetSlot = i
            end
        end
        local heal = math.floor(target.maxHp * 0.60)
        target.hp = math.min(target.maxHp, target.hp + heal)
        SetChildVisible(W.Battle, "CommandPanel", false)
        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[targetSlot] + FVector(0, 0, 1.3), 1.5)
        SafePlaySound(SOUNDS.chime, 0.65, 1.4)
        Battle.log1 = string.format("[%s] 포션 사용! %s의 HP +%d 회복!", active.name, target.name, heal)
        Battle.log2 = "다음 턴으로 넘어갑니다..."
        SetBattleBanner(string.format("💚 %s HP +%d 회복!", target.name, heal), 1.0)
        RefreshBattleUI()
        Battle.subState = "POST_SUPPORT"
        Battle.stateTimer = 0.75
    end
end

local function ConfirmTimingInput()
    if S.State ~= "BATTLE" or Battle.subState ~= "TIMING_INPUT" then return end
    local dist = math.abs(Battle.timingPos - 0.5)
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local perfHalf = hasSoftSkill and 0.165 or 0.085
    local greatHalf = hasSoftSkill and 0.280 or 0.185

    local mult, label
    if dist <= perfHalf then
        mult = 1.5
        label = "★ PERFECT!! (x1.5) ★"
        Run.perfectHits = Run.perfectHits + 1
    elseif dist <= greatHalf then
        mult = 1.25
        label = "GREAT! (x1.25)"
        Run.greatHits = Run.greatHits + 1
    else
        mult = 1.0
        label = "GOOD (x1.0)"
    end
    Run.totalTurns = Run.totalTurns + 1
    ExecutePlayerDamage(mult, label)
end

-- [종곤 · 활 딜러] 속사 연속 타이밍 판정: 성공 시 즉시 발사 & 계속 연사, 실패 시 종료!
local function ConfirmRapidFireShot(timedOut)
    if S.State ~= "BATTLE" or Battle.subState ~= "RAPID_FIRE_INPUT" then return end
    local active = GetActiveHero()
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local hitHalf = hasSoftSkill and 0.245 or 0.165
    local perfHalf = hasSoftSkill and 0.125 or 0.070
    local dist = math.abs(Battle.timingPos - 0.5)

    if (not timedOut) and dist <= hitHalf then
        Battle.rapidHits = (Battle.rapidHits or 0) + 1
        local isPerf = dist <= perfHalf
        if isPerf then Run.perfectHits = Run.perfectHits + 1 else Run.greatHits = Run.greatHits + 1 end
        local shotDmg = math.max(5, math.floor(GetHeroEffectiveAtk(active) * (active.skillMult or 0.68) * (isPerf and 1.35 or 1.05)) + math.random(-1, 2))
        Battle.rapidTotalDmg = (Battle.rapidTotalDmg or 0) + shotDmg
        Battle.enemyHp = math.max(0, Battle.enemyHp - shotDmg)

        SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoShoot", true)
        SetBattleAnim(Actors.BattleEnemy, "DoHit", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.45), isPerf and 1.7 or 1.2)
        SafePlaySound(isPerf and SOUNDS.heavy or SOUNDS.hit, 0.72, math.min(1.8, 1.0 + Battle.rapidHits * 0.08))
        StartCameraShake(isPerf and 0.45 or 0.25)

        SetBattleBanner(string.format("🏹 속사 %d연타!! (-%d DMG%s)",
            Battle.rapidHits, shotDmg, isPerf and " ★CRITICAL!" or ""), 0.85)
        Battle.log1 = string.format("[%s] 속사 %d연타 명중! (누적 %d DMG)", active.name, Battle.rapidHits, Battle.rapidTotalDmg)
        Battle.log2 = "계속 타이밍을 맞추면 멈추지 않고 연사합니다!"
        RefreshBattleUI()

        if Battle.enemyHp <= 0 then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            SetChildVisible(W.Battle, "TimingPanel", false)
            CheckPostDamageFlow(false)
            return
        end

        -- Speed up slightly each hit and bounce back for next shot!
        Battle.timingSpeed = math.min(2.65, Battle.timingSpeed * 1.13)
        Battle.timingDir = -Battle.timingDir
        Battle.timingPos = (Battle.timingDir > 0) and 0.04 or 0.96
        Battle.timingElapsed = 0.0
        S.InputLock = 0.12
        SetChildText(W.Battle, "TimingResult",
            string.format("🔥 연속 사격 : %d연타  |  누적 데미지 : %d  (속도 UP! MISS 시 종료)",
                Battle.rapidHits, Battle.rapidTotalDmg))
    else
        -- MISS -> Rapid Fire ends immediately!
        active.acted = true
        Run.totalTurns = Run.totalTurns + 1
        SetChildVisible(W.Battle, "TimingPanel", false)
        SafePlaySound(SOUNDS.step, 0.55, 0.75)
        if (Battle.rapidHits or 0) > 0 then
            Battle.log1 = string.format("[%s] 속사 종료! 총 %d연타 · 합계 %d 데미지!",
                active.name, Battle.rapidHits, Battle.rapidTotalDmg)
            Battle.log2 = "타이밍 미스로 연사가 종료되었습니다."
            SetBattleBanner(string.format("🏹 속사 완료! 총 %d연타 (-%d DMG)", Battle.rapidHits, Battle.rapidTotalDmg), 1.15)
        else
            Battle.log1 = string.format("[%s] 속사 첫 발 타이밍 미스! 공격 종료!", active.name)
            Battle.log2 = "다음 턴에는 중앙 구간에 맞춰 연사를 이어가세요."
            SetBattleBanner("🏹 속사 MISS... 공격 종료!", 1.0)
        end
        RefreshBattleUI()
        CheckPostDamageFlow((Battle.rapidHits or 0) > 0)
    end
end

-- [적 턴 실시간 회피 판정] 성민(회피 탱커)은 회피 구간이 훨씬 널널함!
local function LaunchEnemyStrike(evaded)
    local e = Battle.enemy
    local targetSlot = Battle.pendingEnemyTargetSlot or 1
    Battle.enemyEvaded = evaded
    Battle.subState = "ENEMY_ACTION"
    Battle.stateTimer = 1.10
    Battle.enemyApplied = false
    SetChildVisible(W.Battle, "TimingPanel", false)
    SetBattleAnim(Actors.BattleEnemy, Battle.pendingEnemyAoe and "DoSkill" or "DoAttack", true)
    AimCamera(Actors.BattleCamera, FVector(-6.8, -37.2, 2.25), SLOT_POSITIONS[targetSlot] + FVector(0.8, 0.2, 1.15))
    if evaded then
        SafePlaySound(SOUNDS.chime, 0.8, 1.55)
        Run.perfectHits = Run.perfectHits + 1
    end
    RefreshBattleUI()
end

local function ConfirmEvadeInput(timedOut)
    if S.State ~= "BATTLE" or Battle.subState ~= "ENEMY_EVADE_INPUT" then return end
    local dist = math.abs(Battle.timingPos - 0.5)
    local half = Battle.evadeWindowHalf or 0.11
    local success = (not timedOut) and (dist <= half)
    LaunchEnemyStrike(success)
end

function M.HandleTimingClick()
    if S.State ~= "BATTLE" or S.InputLock > 0 then return end
    if Battle.subState == "TIMING_INPUT" then
        ConfirmTimingInput()
    elseif Battle.subState == "RAPID_FIRE_INPUT" then
        ConfirmRapidFireShot(false)
    elseif Battle.subState == "ENEMY_EVADE_INPUT" then
        ConfirmEvadeInput(false)
    end
end

function M.Start(enemyId)
    local template = EnemyData.ENEMY_DB[enemyId] or EnemyData.ENEMY_DB.goblin
    S.State = "BATTLE"
    S.InputLock = 0.25
    Run.lastBattleId = enemyId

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

    local firstSlot = FindNextUnactedAliveSlot() or 1

    Battle = {
        enemy = template,
        enemyHp = template.maxHp,
        bossPhase = 1,
        enemyCharged = false,
        round = 1,
        activeSlot = firstSlot,
        subState = "INTRO",
        introDuration = 1.65,
        stateTimer = 1.65,
        bannerTimer = 0.0,
        timingPos = 0.5,
        timingDir = 1,
        timingSpeed = 1.2,
        timingElapsed = 0.0,
        softSkillTurns = 0,
        tauntSlot = nil,
        tauntTurns = 0,
        summonTurns = 0,
        summonPower = 0,
        enemyEvaded = false,
        log1 = template.introMsg,
        log2 = "[5/Q]로 대기 멤버(석원·승현 코치님·정환 코치님) 교체 출전 가능!",
    }

    if Actors.BattleEnemy and Actors.BattleEnemy:IsValid() then
        Actors.BattleEnemy.Location = BattleEnemyBasePos
        Actors.BattleEnemy.Rotation = FRotator(0, BattleEnemyBaseYaw, 0)
        local s = 0.01 * template.scale
        Actors.BattleEnemy:SetComponentRelativeScale("USkeletalMeshComponent", FVector(s, s, s))
        SetBattleAnim(Actors.BattleEnemy, "IsDead", false)
        SetBattleAnim(Actors.BattleEnemy, "IsVictory", false)
        SetBattleAnim(Actors.BattleEnemy, "IsGuarding", false)
    end
    SyncSummonActorVisual()

    ShowOnlyScreen(W.Battle, 12)
    SetChildVisible(W.Battle, "CommandPanel", false)
    SetChildVisible(W.Battle, "TimingPanel", false)
    SetChildVisible(W.Battle, "QtePanel", false)
    SetChildVisible(W.Battle, "SwapPanel", false)
    SetChildVisible(W.Battle, "BannerPanel", false)
    PositionBattleTurnMarker(false, true)
    RefreshBattleUI()

    AimCamera(Actors.BattleCamera, BattleCamIntroStartPos, BattleCamIntroStartTarget)
    SetViewTargetWithBlend(Actors.BattleCamera, 0.50, "EaseInOut", 2.0)
    StartCameraFade(0.85, 0.0, 0.50, 0.0, 0.0, 0.0, false)
    StartCameraShake(template.isBoss and 0.45 or 0.18)
    SafePlaySound(template.isBoss and SOUNDS.heavy or SOUNDS.hit, 0.7, template.isBoss and 0.85 or 1.0)
end

local function BeginEnemyTurn()
    local e = Battle.enemy
    PositionBattleTurnMarker(true, false)

    if e.isBoss and Battle.bossPhase == 2 and not Battle.enemyCharged and (Battle.round % 2 == 0) then
        Battle.subState = "ENEMY_ACTION"
        Battle.stateTimer = 1.15
        Battle.enemyApplied = false
        Battle.enemyCharged = true
        Battle.enemyWillChargeOnly = true
        SetBattleAnim(Actors.BattleEnemy, "DoSkill", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.8), 2.3)
        StartCameraShake(0.6)
        SafePlaySound(SOUNDS.heavy, 0.7, 0.75)
        Battle.log1 = e.name .. "가 심연의 마력을 응축하고 있다!!"
        Battle.log2 = "다음 라운드 파티 전체 강공격 예고! 회피 타이밍 또는 방어를 준비하세요!"
        SetBattleBanner("⚠ 보스 전체 강공격 예고! 회피/방어 준비!", 1.35)
        RefreshBattleUI()
        return
    end

    Battle.enemyWillChargeOnly = false
    local alive = GetAliveActiveSlots()
    local isAoe = Battle.enemyCharged
    Battle.enemyCharged = false

    -- 성민의 도발이 활성화되어 있으면 단일 공격은 무조건 성민에게 집중!
    local targetSlot = alive[math.random(1, #alive)] or 1
    if (not isAoe) and Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot then
        local tm = Run.party[Battle.tauntSlot]
        if tm and tm.hp > 0 then
            targetSlot = Battle.tauntSlot
        end
    end

    Battle.pendingEnemyAoe = isAoe
    Battle.pendingEnemyTargetSlot = targetSlot

    local rawAtk = e.atk
    if e.isBoss and Battle.bossPhase == 2 then rawAtk = math.floor(rawAtk * 1.25) end
    if isAoe then rawAtk = math.floor(rawAtk * 1.35) end
    Battle.pendingEnemyRawDmg = rawAtk

    -- Compute Evade Timing Window (성민 회피 탱커는 회피 구간 대폭 확장 + 승현 코치님 소프트 스킬 중첩!)
    local targetHero = Run.party[targetSlot]
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local isEvadeTank = (not isAoe) and targetHero and (targetHero.evadeBonus or 0) >= 0.08
    local evadeHalf = 0.105 + ((not isAoe and targetHero) and (targetHero.evadeBonus or 0.0) or 0.0)
    if hasSoftSkill then evadeHalf = evadeHalf + 0.075 end
    Battle.evadeWindowHalf = math.min(0.32, evadeHalf)

    Battle.subState = "ENEMY_EVADE_INPUT"
    Battle.timingPos = 0.04
    Battle.timingDir = 1
    Battle.timingSpeed = (isEvadeTank and 0.98 or 1.18) * (hasSoftSkill and 0.86 or 1.0)
    Battle.timingElapsed = 0.0
    S.InputLock = 0.14

    SetChildVisible(W.Battle, "TimingPanel", true)
    SetTimingZoneVisual(isEvadeTank or hasSoftSkill)
    local targetName = isAoe and "파티 전원" or (targetHero and targetHero.name or "아군")
    local bonusNote = isEvadeTank and " [회피 탱커: 판정 대폭 완화!]" or (hasSoftSkill and " [소프트 스킬 완화!]" or "")
    SetChildText(W.Battle, "TimingPrompt",
        string.format("⚡ %s의 공격 → [%s]! 구간에서 [SPACE / 클릭]으로 회피!%s", e.name, targetName, bonusNote))
    SetChildText(W.Battle, "TimingResult", "성공 시 완벽 회피 (0 DMG + 구르기!)  |  실패 시 피격")

    AimCamera(Actors.BattleCamera, FVector(-6.9, -37.1, 2.30), BattleEnemyBasePos + FVector(0, 0, 1.3))
    Battle.log1 = string.format("%s가 %s에게 공격을 준비한다! 타이밍에 맞춰 회피하세요!", e.name, targetName)
    Battle.log2 = bonusNote ~= "" and bonusNote or "황금 구간에 맞춰 [SPACE / ENTER / 클릭]!"
    RefreshBattleUI()
end

local function EmergencyTagInReservesIfWiped()
    if #GetAliveActiveSlots() > 0 then return false end
    local subbedNames = {}
    local slotIdx = 1
    for r = 1, #Run.reserve do
        if slotIdx <= 3 and Run.reserve[r] and Run.reserve[r].hp > 0 then
            local outgoing = Run.party[slotIdx]
            Run.party[slotIdx] = Run.reserve[r]
            Run.reserve[r] = outgoing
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

local function StartNewRound()
    Battle.round = Battle.round + 1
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

    for i = 1, 3 do
        local m = Run.party[i]
        m.acted = false
        m.guarding = false
        SetBattleAnim(GetSlotActor(i), "IsGuarding", false)
    end
    local nextSlot = FindNextUnactedAliveSlot() or 1
    Battle.activeSlot = nextSlot
    Battle.log1 = string.format("ROUND %d 시작! 속도 순 첫 턴: %s", Battle.round, Run.party[nextSlot].display)
    Battle.log2 = "명령을 선택하거나 [5 / Q]로 대기 파티원 교체 투입!"
    BeginPlayerChoice(true)
end

local function FinishBattleVictory()
    local e = Battle.enemy
    Battle.summonTurns = 0
    SyncSummonActorVisual()
    Run.gold = Run.gold + e.gold
    if e.id == "tutorial" then
        Run.tutorialDone = true
        Run.potions = Run.potions + 1
    else
        Run.enemiesDefeated = Run.enemiesDefeated + 1
        Run.defeated[e.id] = true
        if e.actorName and Actors[e.actorName] and Actors[e.actorName]:IsValid() then
            local g = Actors[e.actorName]:GetAnimGraph()
            if g then g:SetBool("IsDefeated", true) end
            Actors[e.actorName].Location = FVector(0, 0, -50.0)
        end
    end

    if not e.isBoss and Run.level < 4 then
        Run.level = Run.level + 1
        ForEachAllHeroes(function(m)
            m.maxHp = m.maxHp + 18
            m.maxMp = m.maxMp + 8
            m.atk = m.atk + 4
            if m.hp <= 0 then
                m.hp = math.floor(m.maxHp * 0.45)
            else
                m.hp = math.min(m.maxHp, m.hp + 25)
            end
            m.mp = math.min(m.maxMp, m.mp + 15)
        end)
    end

    if e.isBoss then
        M.Flow.EnterEndingCutscene()
    else
        M.Flow.EnterField(false)
        if e.id == "tutorial" then
            ShowToast("튜토리얼 승리! 6인 전원 Lv UP + 포션 획득! 동쪽 안개의 초원으로!", 4.5)
        else
            ShowToast(string.format("%s 격파! +%d G, 원정대 전원 Lv.%d 달성!", e.name, e.gold, Run.level), 4.0)
        end
        Run.encounterCooldown = 1.5
    end
end

-- 출전 카드를 클릭: 지금 턴인 슬롯이면 교체 메뉴를 연다
function M.OnPartySlotClicked(slotIdx)
    if Battle.activeSlot == slotIdx then OpenReserveSwapMenu() end
end

function M.Tick(dt, pressed)
    if Battle.bannerTimer and Battle.bannerTimer > 0 then
        Battle.bannerTimer = Battle.bannerTimer - dt
        if Battle.bannerTimer <= 0 then
            SetChildVisible(W.Battle, "BannerPanel", false)
        end
    end

    if Battle.subState == "INTRO" then
        Battle.stateTimer = Battle.stateTimer - dt
        local dur = Battle.introDuration or 1.65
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
            BeginPlayerChoice(false)
        end

    elseif Battle.subState == "PLAYER_CHOICE" then
        if S.InputLock <= 0 then
            if pressed["1"] then M.TriggerCommand("ATTACK")
            elseif pressed["2"] then M.TriggerCommand("SKILL")
            elseif pressed["E"] then M.TriggerCommand("SKILL2")
            elseif pressed["3"] then M.TriggerCommand("GUARD")
            elseif pressed["4"] then M.TriggerCommand("POTION")
            elseif pressed["5"] or pressed["Q"] then M.TriggerCommand("SWITCH")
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

    -- Party Swap Phase 1: Outgoing hero sprints backward off-camera!
    elseif Battle.subState == "SWAP_OUT" then
        Battle.stateTimer = Battle.stateTimer - dt
        local slotIdx = Battle.swapSlot or Battle.activeSlot
        local base = SLOT_POSITIONS[slotIdx]
        local dir = Dir2DToEnemy(base)
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / math.max(0.05, Battle.swapDur or 0.42)))
        local easeIn = rawT * rawT
        local backDist = 0.55 - easeIn * 7.2
        local heroActor = GetSlotActor(slotIdx)
        if heroActor and heroActor:IsValid() then
            heroActor.Location = base + FVector(dir.x * backDist, dir.y * backDist, 0.0)
            heroActor.Rotation = FRotator(0, (SLOT_YAWS[slotIdx] or 0.0) + 180.0, 0)
        end

        if Battle.stateTimer <= 0 then
            -- Perform actual roster swap at the off-screen transition!
            local outgoing = Battle.swapOutgoing
            local incoming = Battle.swapIncoming
            local resIdx = Battle.swapReserveIdx
            if Battle.tauntSlot == slotIdx then
                Battle.tauntSlot = nil
                Battle.tauntTurns = 0
            end
            Run.party[slotIdx] = incoming
            Run.reserve[resIdx] = outgoing
            incoming.acted = false
            incoming.guarding = false

            SyncBattleSlotActorScale(slotIdx)
            if heroActor and heroActor:IsValid() then
                heroActor.Location = base - FVector(dir.x * 6.8, dir.y * 6.8, 0.0)
                heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
                SetBattleAnim(heroActor, "IsRunning", true)
            end
            SafePlaySound(SOUNDS.step, 0.75, 1.35)
            Battle.subState = "SWAP_IN"
            Battle.swapDur = 0.48
            Battle.stateTimer = Battle.swapDur
            RefreshBattleUI()
        end

    -- Party Swap Phase 2: Incoming hero dashes IN from behind with landing pose!
    elseif Battle.subState == "SWAP_IN" then
        Battle.stateTimer = Battle.stateTimer - dt
        local slotIdx = Battle.swapSlot or Battle.activeSlot
        local base = SLOT_POSITIONS[slotIdx]
        local dir = Dir2DToEnemy(base)
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / math.max(0.05, Battle.swapDur or 0.48)))
        local easeOut = 1.0 - (1.0 - rawT) * (1.0 - rawT) * (1.0 - rawT)
        local posDist = -6.8 + easeOut * (6.8 + 0.55)
        -- Subtle heroic hop arc on entry!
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

            Battle.log1 = string.format("🔄 교체 완료! [%s] 퇴장  /  신규 [%s] 전장 투입!!", outgoing.display, incoming.display)
            Battle.log2 = string.format("%s의 턴! 고유 스킬: %s (%s)", incoming.display, incoming.skillName, incoming.skillDesc)
            SetBattleBanner("🔄 전장 투입 :  " .. incoming.display .. "!!", 1.25)
            S.InputLock = 0.16
            BeginPlayerChoice(false)
        end

    elseif Battle.subState == "TIMING_INPUT" then
        Battle.timingElapsed = Battle.timingElapsed + dt
        Battle.timingPos = Battle.timingPos + Battle.timingDir * Battle.timingSpeed * dt
        if Battle.timingPos >= 0.98 then
            Battle.timingPos = 0.98
            Battle.timingDir = -1
        elseif Battle.timingPos <= 0.02 then
            Battle.timingPos = 0.02
            Battle.timingDir = 1
        end
        SetChildSlider(W.Battle, "TimingSlider", Battle.timingPos)

        if S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmTimingInput()
        elseif Battle.timingElapsed >= 2.8 then
            ConfirmTimingInput()
        end

    -- [종곤 · 활 딜러] 속사 연속 타이밍 입력
    elseif Battle.subState == "RAPID_FIRE_INPUT" then
        Battle.timingElapsed = Battle.timingElapsed + dt
        Battle.timingPos = Battle.timingPos + Battle.timingDir * Battle.timingSpeed * dt
        if Battle.timingPos >= 0.98 then
            Battle.timingPos = 0.98
            Battle.timingDir = -1
        elseif Battle.timingPos <= 0.02 then
            Battle.timingPos = 0.02
            Battle.timingDir = 1
        end
        SetChildSlider(W.Battle, "TimingSlider", Battle.timingPos)

        if S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmRapidFireShot(false)
        elseif Battle.timingElapsed >= 2.3 then
            ConfirmRapidFireShot(true)
        end

    -- [석원 · 마법사 딜러] 제한시간 연속 QTE 마법 캐스팅!
    elseif Battle.subState == "MAGE_QTE" then
        Battle.qteTimer = Battle.qteTimer - dt
        RefreshQteUI()

        if S.InputLock <= 0 and Battle.qteCurrent then
            local targetKey = Battle.qteCurrent.key
            if pressed[targetKey] then
                Battle.qteHits = (Battle.qteHits or 0) + 1
                Run.perfectHits = Run.perfectHits + 1
                SafePlaySound(SOUNDS.chime, 0.72, math.min(1.9, 1.0 + Battle.qteHits * 0.09))
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(0, 0, 1.5), 1.0 + math.min(1.2, Battle.qteHits * 0.12))
                SetChildText(W.Battle, "QteFeedbackText",
                    string.format("⚡ 영창 성공 +%d! 계속 다음 키를 빠르게 입력하세요!", Battle.qteHits))
                PickNextQteKey()
                RefreshQteUI()
            else
                -- Check if a wrong QTE key was pressed
                for _, item in ipairs(PartyData.QTE_KEY_POOL) do
                    if item.key ~= targetKey and pressed[item.key] then
                        SafePlaySound(SOUNDS.step, 0.45, 0.65)
                        SetChildText(W.Battle, "QteFeedbackText",
                            string.format("⚠ 오입력! 표시된 키 %s 를 누르세요!", Battle.qteCurrent.label))
                        break
                    end
                end
            end
        end

        if Battle.qteTimer <= 0 then
            local hits = Battle.qteHits or 0
            local mult = 1.0 + hits * 0.28
            local active = GetActiveHero()
            Run.totalTurns = Run.totalTurns + 1
            ExecutePlayerDamage(mult, string.format("✨ 주문 QTE %d연타 (x%.2f) ✨", hits, mult), GetHeroEffectiveAtk(active), true)
        end

    elseif Battle.subState == "PLAYER_ACTION" then
        Battle.stateTimer = Battle.stateTimer - dt
        local heroActor = GetSlotActor(Battle.activeSlot)
        if heroActor and heroActor:IsValid() and not Battle.pendingRanged then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 0.90)
            local lunge = 0.55 + math.sin(progress * math.pi) * 2.4
            local dir = Dir2DToEnemy(SLOT_POSITIONS[Battle.activeSlot])
            heroActor.Location = SLOT_POSITIONS[Battle.activeSlot] + FVector(dir.x * lunge, dir.y * lunge, 0.0)
        end

        if not Battle.actionApplied and Battle.stateTimer <= 0.52 then
            Battle.actionApplied = true
            Battle.enemyHp = math.max(0, Battle.enemyHp - Battle.pendingDamage)
            SetBattleAnim(Actors.BattleEnemy, "DoHit", true)

            local isBig = (string.find(Battle.pendingGrade or "", "PERFECT") ~= nil) or (string.find(Battle.pendingGrade or "", "QTE") ~= nil)
            local vfxScale = isBig and 2.3 or (Battle.pendingIsSkill and 1.85 or 1.25)
            SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.5), vfxScale)
            SafePlaySound(isBig and SOUNDS.heavy or SOUNDS.hit, isBig and 0.85 or 0.7, isBig and 1.15 or 1.0)
            StartCameraShake(isBig and 0.95 or (Battle.pendingIsSkill and 0.6 or 0.35))
            if isBig or Battle.pendingIsSkill then
                StartHitStop(isBig and 0.10 or 0.06, 0.12)
            end
            RefreshBattleUI()
        end

        if Battle.stateTimer <= 0 then
            local active = GetActiveHero()
            if active and active.guarding then
                SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", true)
            end
            CheckPostDamageFlow(true)
        end

    -- [정환 코치님 · 소환사] 그림자 수호령 3D 협동 추격!
    elseif Battle.subState == "SUMMON_FOLLOWUP" then
        Battle.stateTimer = Battle.stateTimer - dt
        local sActor = Actors.BattleSummon
        if sActor and sActor:IsValid() then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 0.72)
            local lunge = math.sin(progress * math.pi) * 2.2
            local dir = Dir2DToEnemy(SUMMON_POS)
            sActor.Location = SUMMON_POS + FVector(dir.x * lunge, dir.y * lunge, math.sin(progress * math.pi) * 0.35)
        end
        if not Battle.summonApplied and Battle.stateTimer <= 0.36 then
            Battle.summonApplied = true
            local dmg = Battle.summonDmg or 24
            Battle.enemyHp = math.max(0, Battle.enemyHp - dmg)
            SetBattleAnim(Actors.BattleEnemy, "DoHit", true)
            SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.4), 1.8)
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
            AdvanceAfterHeroAction()
        end

    elseif Battle.subState == "BOSS_PHASE2" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            AdvanceAfterHeroAction()
        end

    elseif Battle.subState == "PRE_ENEMY" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            BeginEnemyTurn()
        end

    -- 적 공격 직전 실시간 회피(EVADE) 타이밍!
    elseif Battle.subState == "ENEMY_EVADE_INPUT" then
        Battle.timingElapsed = Battle.timingElapsed + dt
        Battle.timingPos = Battle.timingPos + Battle.timingDir * Battle.timingSpeed * dt
        SetChildSlider(W.Battle, "TimingSlider", math.min(0.98, Battle.timingPos))

        if S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmEvadeInput(false)
        elseif Battle.timingPos >= 0.98 or Battle.timingElapsed >= 1.65 then
            ConfirmEvadeInput(true)
        end

    elseif Battle.subState == "ENEMY_ACTION" then
        Battle.stateTimer = Battle.stateTimer - dt
        if not Battle.enemyWillChargeOnly and Actors.BattleEnemy and Actors.BattleEnemy:IsValid() then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 1.10)
            local lunge = math.sin(progress * math.pi) * 2.3
            local tgtPos = SLOT_POSITIONS[Battle.pendingEnemyTargetSlot or 1] or SLOT_POSITIONS[1]
            local dir = Dir2DToEnemy(tgtPos)
            Actors.BattleEnemy.Location = BattleEnemyBasePos + FVector(-dir.x * lunge, -dir.y * lunge, 0.0)
        end

        if not Battle.enemyApplied and not Battle.enemyWillChargeOnly and Battle.stateTimer <= 0.60 then
            Battle.enemyApplied = true
            local raw = Battle.pendingEnemyRawDmg or 14

            if Battle.enemyEvaded then
                -- Perfect Evade! Dodge Roll animation + 0 damage!
                if Battle.pendingEnemyAoe then
                    for i = 1, 3 do
                        if Run.party[i].hp > 0 then
                            SetBattleAnim(GetSlotActor(i), "DoEvade", true)
                            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.2), 1.3)
                        end
                    end
                    Battle.log1 = "✨ 파티 전원 완벽 회피!! 메테오 데미지 0!!"
                    SetBattleBanner("✨ PERFECT EVADE!! 파티 전원 회피! (0 DMG) ✨", 1.2)
                else
                    local idx = Battle.pendingEnemyTargetSlot or 1
                    local target = Run.party[idx]
                    SetBattleAnim(GetSlotActor(idx), "DoEvade", true)
                    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[idx] + FVector(0, 0, 1.2), 1.5)
                    Battle.log1 = string.format("✨ [%s] 화려한 회피 성공!! 적의 공격을 완벽히 흘려냈습니다! (0 DMG)", target.name)
                    SetBattleBanner(string.format("✨ EVADE!! %s 완벽 회피! (0 DMG) ✨", target.name), 1.15)
                end
                Battle.log2 = "반격의 기회가 열렸습니다!"
                StartCameraShake(0.22)
            elseif Battle.pendingEnemyAoe then
                local totalDealt = 0
                for i = 1, 3 do
                    local m = Run.party[i]
                    if m.hp > 0 then
                        local dmg = math.max(2, raw + math.random(-2, 3))
                        if m.guarding then dmg = math.max(1, math.floor(dmg * 0.45)) end
                        m.hp = math.max(0, m.hp - dmg)
                        Run.totalDamageTaken = Run.totalDamageTaken + dmg
                        totalDealt = totalDealt + dmg
                        SetBattleAnim(GetSlotActor(i), m.hp <= 0 and "IsDead" or "DoHit", true)
                        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.3), 1.7)
                    end
                end
                SafePlaySound(SOUNDS.heavy, 0.85, 0.85)
                StartCameraShake(1.1)
                SetBattleBanner(string.format("☄ 심연 메테오! 파티 합계 -%d HP!", totalDealt), 1.1)
            else
                local idx = Battle.pendingEnemyTargetSlot or 1
                local target = Run.party[idx]
                local dmg = math.max(2, raw + math.random(-2, 3))
                if target.guarding then dmg = math.max(1, math.floor(dmg * 0.45)) end
                target.hp = math.max(0, target.hp - dmg)
                Run.totalDamageTaken = Run.totalDamageTaken + dmg
                SetBattleAnim(GetSlotActor(idx), target.hp <= 0 and "IsDead" or "DoHit", true)
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[idx] + FVector(0, 0, 1.3), target.guarding and 0.9 or 1.5)
                SafePlaySound(SOUNDS.hit, 0.75, 0.85)
                StartCameraShake(target.guarding and 0.25 or 0.75)
                local berserkMsg = (target.passive == "BERSERK" and target.hp > 0) and " · 🔥 광기 ATK/SPD UP!!" or ""
                SetBattleBanner(
                    string.format("%s %s -%d HP%s", target.guarding and "🛡 방어!" or "💥 피격!", target.name, dmg, berserkMsg),
                    1.1
                )
            end
            RefreshBattleUI()
        end

        if Battle.stateTimer <= 0 then
            if Actors.BattleEnemy and Actors.BattleEnemy:IsValid() then
                Actors.BattleEnemy.Location = BattleEnemyBasePos
            end
            if #GetAliveActiveSlots() == 0 then
                if HasAnyAliveReserve() and EmergencyTagInReservesIfWiped() then
                    StartNewRound()
                else
                    Battle.subState = "DEFEAT"
                    Battle.stateTimer = 1.35
                    StartCameraFade(0.0, 0.75, 1.1, 0.35, 0.02, 0.04, true)
                    Battle.log1 = "출전·대기 원정대원 전원이 쓰러지고 말았다..."
                    Battle.log2 = "체크포인트에서 다시 도전할 수 있습니다."
                    SetBattleBanner("DEFEAT...", 1.3)
                    RefreshBattleUI()
                end
            else
                StartNewRound()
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
