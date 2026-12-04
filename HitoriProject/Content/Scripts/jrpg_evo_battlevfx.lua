-- ============================================================================
-- jrpg_evo_battlevfx.lua — 전투 이벤트 → 파티클 연결 (담당: B, EVO-04)
-- ============================================================================
-- 전투 코드(A, jrpg_battle)는 고치지 않고 이벤트 버스(Battle.Subscribe)만 듣는다. 파티클은 jrpg_evo_vfx가 틀고,
-- 진화 8단계(Particle) 전에는 jrpg_evo_vfx가 알아서 숨긴다.
--   기본 공격·광폭 연타 적중   → 직업색 검기 리본 (근접·사제)            Battle.DamageApplied (적, 반격 제외)
--   궁수 공격·정밀사격 판정    → 화살 궤적 리본 (판정 순간 발사)         Battle.AttackJudge
--   마법사 공격·주문 캐스팅 적중 → 대상 적에 불 마법 폭발                Battle.DamageApplied (적)
--   사제 회복                  → 회복받은 아군마다 힐                     Battle.DamageApplied (아군, isHeal)
--   사제 소프트 스킬·성기사 강화 → 버프 받은 아군에 힐(축복) 연출         Battle.BuffChanged (새로 생긴 버프)
--   쳐내기·회피 판정           → 방어한 아군에 쳐내기 파동 / 회피 잔상   Battle.DefenseJudge
-- 광폭 연타 애니: 추가 타격이 맞을 때마다 그 아군 그래프의 ComboHit(몇 번째 타)을 넣는다 → jrpg_evo_animset의 Combo<N> 상태.
--   턴이 바뀌거나 전투가 시작·끝나면 0으로 되돌린다
--
--   BattleVFX.Tick(dt)  매 프레임 (디렉터가 부른다). jrpg_battle이 로드되면 한 번 구독한다
-- 직업 판단은 heroId로: Hero.Ranged / Hero.Mage 표만 바꾸면 된다.
-- ============================================================================

local VFX = require("jrpg_evo_vfx")

local BattleVFX = {}

BattleVFX.ArcherIds = { jonggon = true }   -- 화살 궤적
BattleVFX.MageIds   = { seokwon = true }   -- 불 마법 폭발
BattleVFX.ArrowHeight = 1.35

local Session
local function Sess()
    if Session == nil then
        local ok, S = pcall(require, "jrpg_session")
        Session = (ok and type(S) == "table") and S or false
    end
    return Session or nil
end

local BattleModule
local function State()
    return BattleModule and BattleModule.GetBattleState and BattleModule.GetBattleState() or nil
end

local function HeroActor(slot)
    if not slot then return nil end
    local S = Sess()
    local a = S and S.Actors and S.Actors["BattleHero_" .. slot]
    if not (a and a:IsValid()) then a = GetActorByName("BattleHero_" .. slot) end
    return (a and a:IsValid()) and a or nil
end

local function HeroId(slot)
    local S = Sess()
    local m = S and S.Run and S.Run.party and S.Run.party[slot]
    return m and m.id or nil
end

local function EnemyActor(enemyIdx)
    local B = State()
    local e = B and B.enemies and B.enemies[enemyIdx or 1]
    local a = e and e.actor
    if not (a and a:IsValid()) then
        local S = Sess()
        a = S and S.Actors and S.Actors.BattleEnemy
    end
    return (a and a:IsValid()) and a or nil
end

local function Dist2D(a, b)
    local d = b.Location - a.Location
    return math.sqrt(d.x * d.x + d.y * d.y)
end

-- ── 이벤트별 연출 ──
local Handlers = {}

-- 궁수는 판정 순간 화살이 날아간다 (MISS여도 쏜다)
Handlers["Battle.AttackJudge"] = function(p)
    local heroId = HeroId(p.slotIdx)
    if not BattleVFX.ArcherIds[heroId] then return end
    local hero, enemy = HeroActor(p.slotIdx), EnemyActor(p.enemyIdx)
    if not hero then return end
    local dist = enemy and math.max(1.0, Dist2D(hero, enemy) - 0.6) or 6.5
    VFX.PlayArrowTrail(hero, heroId, { distance = dist, height = BattleVFX.ArrowHeight })
end

-- 광폭 연타: 전투 코드가 DoAttack을 켜기 직전에 불린다 (피해를 먼저 넣고 애니 bool을 켠다)
local function SetComboHit(slot, n)
    local hero = HeroActor(slot)
    local graph = hero and hero:GetAnimGraph()
    if graph then graph:SetFloat("ComboHit", n) end
end

local function ResetCombo()
    for i = 1, 3 do SetComboHit(i, 0) end
end

Handlers["Battle.DamageApplied"] = function(p)
    if p.side == "ENEMY" and not p.isCounter then
        local B = State()
        if B and B.subState == "BERSERK_RHYTHM" then SetComboHit(B.activeSlot, B.rhythmExtraHits or 0) end
    end
    if p.side == "ALLY" then
        if p.isHeal and (p.amount or 0) > 0 then
            local hero = HeroActor(p.slotIdx)
            if hero then VFX.PlayHeal(hero) end
        end
        return
    end
    -- 적이 맞음. 쳐내기 반격은 DefenseJudge에서 이미 연출했다
    if p.isCounter then return end
    local B = State()
    local slot = B and B.activeSlot
    local heroId = HeroId(slot)
    if not heroId or BattleVFX.ArcherIds[heroId] then return end
    if BattleVFX.MageIds[heroId] then
        local enemy = EnemyActor(p.slotIdx)
        if enemy then VFX.PlayFireMagic(enemy) end
        return
    end
    local hero = HeroActor(slot)
    if hero then VFX.PlayWeaponSlash(hero, heroId) end
end

Handlers["Battle.DefenseJudge"] = function(p)
    local fn = (p.result == "PARRY" and VFX.PlayParry) or (p.result == "DODGE" and VFX.PlayDodge) or nil
    if not fn then return end
    for _, slot in ipairs(p.targetSlots or {}) do
        local hero = HeroActor(slot)
        if hero then fn(hero) end
    end
end

-- 새로 생긴 버프만 연출한다 (턴이 줄어드는 갱신은 무시)
local PrevBuffs = {}
Handlers["Battle.BuffChanged"] = function(p)
    local now = {}
    for _, b in ipairs(p.buffs or {}) do
        local key = b.id .. "/" .. tostring(b.slotIdx)
        now[key] = true
        if not PrevBuffs[key] then
            if b.id == "soft_skill" then
                local S = Sess()
                for i = 1, 3 do
                    local m = S and S.Run and S.Run.party and S.Run.party[i]
                    local hero = HeroActor(i)
                    if hero and m and m.hp > 0 then VFX.PlayHeal(hero) end
                end
            elseif b.id == "paladin" then
                local hero = HeroActor(b.slotIdx)
                if hero then VFX.PlayHeal(hero) end
            end
        end
    end
    PrevBuffs = now
end

Handlers["Battle.Started"] = function() PrevBuffs = {}; ResetCombo() end
Handlers["Battle.TurnStarted"] = function() ResetCombo() end
Handlers["Battle.Ended"] = function() ResetCombo() end

local function OnEvent(name, payload)
    local fn = Handlers[name]
    if fn and type(payload) == "table" then fn(payload) end
end

-- jrpg_battle은 게임 디렉터(jrpg_main)가 불러온다. 먼저 require하지 않고, 불러온 뒤에 한 번만 구독한다
local Subscribed = false
function BattleVFX.Tick()
    if Subscribed then return end
    local B = package.loaded["jrpg_battle"]
    if type(B) ~= "table" or type(B.Subscribe) ~= "function" then return end
    BattleModule = B
    B.Subscribe(OnEvent)
    Subscribed = true
end

return BattleVFX
