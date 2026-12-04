-- 게임 전체가 함께 쓰는 상태와 파티 (소유: A)
-- 모든 jrpg_* 모듈이 같은 테이블을 본다. Actors와 Run은 다른 테이블로 바꾸지 말고 안의 값만 바꾼다.

local PartyData = require("jrpg_data_party")

local M = {
    State = "BOOT_SPLASH",
    HelpOpen = false,
    InputLock = 0.0,             -- 0보다 크면 입력을 받지 않는다 (초)
    Actors = {},                 -- 이름 -> 액터. 메인의 BeginPlay가 채운다
    SavedEnemyPositions = {},
    LockedPlayerPos = FVector(-18.0, 0.0, 1.2),
    PlayerStartPos = FVector(-18.0, 0.0, 1.2),
    BossGateCheckpointPos = FVector(15.2, -1.0, 1.2),
    Run = {},                    -- 이번 판의 기록과 파티. ResetRunState가 채운다
}
local S, Actors, Run = M, M.Actors, M.Run

local function CloneHero(tpl)
    return {
        id = tpl.id,
        name = tpl.name,
        job = tpl.job,
        display = tpl.display,
        hp = tpl.maxHp,
        maxHp = tpl.maxHp,
        mp = tpl.maxMp,
        maxMp = tpl.maxMp,
        atk = tpl.atk,
        spd = tpl.spd or 10,
        scale = tpl.scale,
        passive = tpl.passive,
        evadeBonus = tpl.evadeBonus or 0.0,
        skillName = tpl.skillName,
        skillDesc = tpl.skillDesc,
        skillCost = tpl.skillCost,
        skillType = tpl.skillType,
        skillMult = tpl.skillMult,
        skill2Name = tpl.skill2Name,
        skill2Desc = tpl.skill2Desc,
        skill2Cost = tpl.skill2Cost,
        skill2Type = tpl.skill2Type,
        skill2Mult = tpl.skill2Mult,
        guarding = false,
        acted = false,
    }
end

-- Dynamic effective ATK & SPD (준원 바바리안: 체력이 낮을수록 공격력 & 스피드 UP!)
function M.GetHeroEffectiveAtk(m)
    if not m then return 10 end
    if m.passive == "BERSERK" and m.maxHp > 0 then
        local missing = math.max(0.0, 1.0 - (m.hp / m.maxHp))
        return math.floor(m.atk * (1.0 + missing * 0.85) + 0.5)
    end
    return m.atk
end

function M.GetHeroEffectiveSpd(m)
    if not m then return 10 end
    local base = m.spd or 10
    if m.passive == "BERSERK" and m.maxHp > 0 then
        local missing = math.max(0.0, 1.0 - (m.hp / m.maxHp))
        return math.floor(base * (1.0 + missing * 1.10) + 0.5)
    end
    return base
end

function M.ForEachAllHeroes(fn)
    if not Run.party then return end
    for _, m in ipairs(Run.party) do fn(m) end
    for _, m in ipairs(Run.reserve) do fn(m) end
end

function M.ApplyFieldLeaderVisual()
    if not Actors.Player or not Actors.Player:IsValid() then return end
    local leader = Run.party and Run.party[Run.leaderIndex]
    if not leader then return end
    local s = 0.01 * leader.scale
    pcall(function()
        Actors.Player:SetComponentRelativeScale("SkeletalMeshComponent", FVector(s, s, s))
    end)
end

function M.ResetRunState()
    local activeParty = {
        CloneHero(PartyData.ROSTER_TEMPLATE[1]),
        CloneHero(PartyData.ROSTER_TEMPLATE[2]),
        CloneHero(PartyData.ROSTER_TEMPLATE[3]),
    }
    local reserveParty = {
        CloneHero(PartyData.ROSTER_TEMPLATE[4]),
        CloneHero(PartyData.ROSTER_TEMPLATE[5]),
        CloneHero(PartyData.ROSTER_TEMPLATE[6]),
    }

    local fresh = {
        level = 1,
        leaderIndex = 1,
        party = activeParty,      -- 3 Active Playable Slots
        reserve = reserveParty,   -- 3 Reserve Bench Members (for Substitution!)
        potions = 3,
        gold = 0,
        elapsedTime = 0.0,
        totalTurns = 0,
        totalDamageTaken = 0,
        perfectHits = 0,
        greatHits = 0,
        enemiesDefeated = 0,
        tutorialDone = false,
        chestOpened = false,
        saveActivated = false,
        checkpointName = "정글 마을",
        checkpointPos = FVector(-18.0, 0.0, 1.2),
        defeated = {},
        lastBattleId = "tutorial",
        encounterCooldown = 0.0,
    }
    for k in pairs(Run) do Run[k] = nil end
    for k, v in pairs(fresh) do Run[k] = v end

    for _, key in ipairs({ "Enemy_Goblin", "Enemy_Knight", "Enemy_Boss" }) do
        local a = Actors[key]
        if a and a:IsValid() and S.SavedEnemyPositions[key] then
            a.Location = S.SavedEnemyPositions[key]
            local g = a:GetAnimGraph()
            if g then g:SetBool("IsDefeated", false) end
        end
    end

    if Actors.Prop_ChestBeacon and Actors.Prop_ChestBeacon:IsValid() then
        Actors.Prop_ChestBeacon.Location = FVector(4.5, 6.5, 1.45)
    end

    if Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        Actors.Player.Location = S.PlayerStartPos
        S.LockedPlayerPos = S.PlayerStartPos
    end
    M.ApplyFieldLeaderVisual()
end

function M.ComputeScoreBreakdown()
    local timeScore = math.max(0, 2000 - math.floor(Run.elapsedTime * 5))
    local turnScore = math.max(0, 1800 - Run.totalTurns * 30)
    local dmgPenalty = math.floor(Run.totalDamageTaken * 1.5)
    local perfectBonus = Run.perfectHits * 180
    local goldBonus = Run.gold
    local total = math.max(100, timeScore + turnScore - dmgPenalty + perfectBonus + goldBonus)

    local rank, rankTitle = "B", "용감한 정글 도전자"
    if total >= 3400 then
        rank, rankTitle = "S", "전설의 제4원정대"
    elseif total >= 2400 then
        rank, rankTitle = "A", "정예 정글 원정대"
    end
    return {
        timeScore = timeScore,
        turnScore = turnScore,
        dmgPenalty = dmgPenalty,
        perfectBonus = perfectBonus,
        goldBonus = goldBonus,
        total = total,
        rank = rank,
        rankTitle = rankTitle,
    }
end

return M
