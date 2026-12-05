-- ============================================================================
-- jrpg_evo_battlevfx.lua — 전투 이벤트 → 파티클 연결 (담당: B, EVO-04)
-- ============================================================================
-- 전투 코드(A, jrpg_battle)는 고치지 않고 이벤트 버스(Battle.Subscribe)만 듣는다. 파티클은 jrpg_evo_vfx가 틀고,
-- 진화 8단계(Particle) 전에는 jrpg_evo_vfx가 알아서 숨긴다.
--   기본 공격·광폭 연타 적중   → 직업색 검기 리본 (근접) + 적에 타격 임팩트  Battle.DamageApplied (적)
--   사제 공격 판정             → 사제가 성광탄을 쏘고 적에 신성 폭발 (판정 순간 발사)   Battle.AttackJudge
--     준원(바바리안) 적중       → 적 발밑에 묵직한 충격 먼지 추가
--   궁수 공격·정밀사격 판정    → 화살 궤적 리본 (판정 순간 발사), 적중하면 적에 타격 임팩트
--   마법사 공격·주문 캐스팅 적중 → 마법사 앞에 보라 마법 리본 + 대상 적에 불 마법 폭발   Battle.DamageApplied (적)
--   쳐내기 반격 적중           → 적에 타격 임팩트                         Battle.DamageApplied (적, isCounter)
--   적 처치                    → 쓰러진 적에 소멸 연출                   Battle.DamageApplied (적, isDead)
--   사제 회복                  → 시전자 앞에 직업색 리본 + 회복받은 아군마다 힐   Battle.DamageApplied (아군, isHeal)
--   사제 소프트 스킬           → 살아있는 아군 전원 힐(축복)             Battle.BuffChanged (새로 생긴 버프)
--   성기사 강화                → 대상 아군에 성기사 강화 스킬 (+ 빛 기능 뒤에는 빛 버프 오라)   Battle.BuffChanged (paladin)
--   성민 도발                  → 시전자 붉은 기운 + 살아있는 적마다 분노 마크   Battle.BuffChanged (taunt)
--   진화 단계가 오를 때          → 아군(전투 3명 + 필드 플레이어)에 진화 빛기둥   Evo.OnChanged (기능 획득 연출·디버그 키 모두)
--     진화 연출은 세계가 바뀌는 순간이라 파티클 기능 전에도 보인다 (force)
--   6단계 빛: 적 눈부심         → 살아있는 적마다 눈부심 섬광             Battle.BuffChanged (enemy_blind)
--   적 공격 판정               → 쳐내기 파동 / 회피 잔상+발밑 먼지 / 피격 타격 임팩트   Battle.DefenseJudge
--     속성 공격(8단계)         → 전기 = 번개, 불 = 불 마법 폭발 (판정과 상관없이 공격 자체 연출)
-- 광폭 연타 애니: 추가 타격이 맞을 때마다 그 아군 그래프의 ComboHit(몇 번째 타)을 넣는다 → jrpg_evo_animset의 Combo<N> 상태.
--   턴이 바뀌거나 전투가 시작·끝나면 0으로 되돌린다
--
--   BattleVFX.Tick(dt)  매 프레임 (디렉터가 부른다). jrpg_battle이 로드되면 한 번 구독한다
-- 직업 판단은 heroId로: Hero.Ranged / Hero.Mage 표만 바꾸면 된다.
-- ============================================================================

local VFX = require("jrpg_evo_vfx")
local Evo = require("jrpg_evolution")

local BattleVFX = {}

BattleVFX.ArcherIds = { jonggon = true }   -- 화살 궤적
BattleVFX.MageIds   = { seokwon = true }   -- 불 마법 폭발
BattleVFX.PriestIds = { seunghyun = true } -- 성광탄
BattleVFX.HeavyIds  = { junwon = true }    -- 강타 충격 먼지
BattleVFX.CasterCooldown = 0.4             -- 한 번의 주문·광역 회복이 여러 번 이벤트를 내도 시전자 리본은 한 번만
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

local Clock = 0
local CasterAt = {}   -- 자리 → 마지막으로 시전자 리본을 튼 시각

-- 시전자(마법사·사제) 앞에 직업색 리본을 한 번 튼다 (광역 회복·광역 주문은 대상마다 이벤트가 와서 막아 둔다)
local function PlayCaster(slot)
    if not slot or (CasterAt[slot] and Clock - CasterAt[slot] < BattleVFX.CasterCooldown) then return end
    local hero, heroId = HeroActor(slot), HeroId(slot)
    if not (hero and heroId) then return end
    CasterAt[slot] = Clock
    VFX.PlayWeaponSlash(hero, heroId)
end

-- 궁수는 판정 순간 화살이 날아간다 (MISS여도 쏜다)
local function AliveEnemies()
    local B = State()
    local list = {}
    for _, e in ipairs(B and B.enemies or {}) do
        if e.hp and e.hp > 0 and e.actor and e.actor:IsValid() then table.insert(list, e.actor) end
    end
    return list
end

Handlers["Battle.AttackJudge"] = function(p)
    local heroId = HeroId(p.slotIdx)
    local hero, enemy = HeroActor(p.slotIdx), EnemyActor(p.enemyIdx)
    if not hero then return end
    -- 사제는 판정 순간 성광탄을 쏜다. 날아가서 대상에 신성 폭발 (MISS여도 쏜다)
    if BattleVFX.PriestIds[heroId] then
        VFX.PlayPriestAttack(hero, enemy)
        return
    end
    if BattleVFX.ArcherIds[heroId] then
        local dist = enemy and math.max(1.0, Dist2D(hero, enemy) - 0.6) or 6.5
        VFX.PlayArrowTrail(hero, heroId, { distance = dist, height = BattleVFX.ArrowHeight })
        return
    end
    -- 근접 무기(바바리안·탱커·성기사)는 판정 직후 스윙 시작 시점부터 무기 끝 리본을 켠다
    if not BattleVFX.MageIds[heroId] then
        VFX.PlayWeaponSlash(hero, heroId, { duration = 0.50 })
    end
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
            local B = State()
            PlayCaster(B and B.activeSlot)
        end
        return
    end
    -- 적이 맞음
    local enemy = EnemyActor(p.slotIdx)
    if enemy and p.isDead then VFX.PlayEnemyDeath(enemy) end
    -- 쳐내기 반격: 파동은 DefenseJudge에서 이미 틀었고, 맞는 순간 임팩트만
    if p.isCounter then
        if enemy then VFX.PlayHitImpact(enemy) end
        return
    end
    local B = State()
    local slot = B and B.activeSlot
    local heroId = HeroId(slot)
    if not heroId then return end
    if BattleVFX.MageIds[heroId] then
        PlayCaster(slot)
        if enemy then
            if p.source == "LIGHTNING_STRIKE" then
                VFX.PlayLightningMagic(enemy, { scale = 1.25 })
            elseif p.source == "SKILL" then
                VFX.PlayFireMagic(enemy)
                VFX.PlayLightningMagic(enemy, { scale = 0.95 })
            else
                VFX.PlayFireMagic(enemy)
            end
        end
        return
    end
    -- 사제 공격은 판정 때 쏜 성광탄이 명중 폭발까지 맡는다
    if BattleVFX.PriestIds[heroId] then return end
    if enemy then
        VFX.PlayHitImpact(enemy)
        if BattleVFX.HeavyIds[heroId] then VFX.PlayHeavyImpactDust(enemy) end
    end
    -- 궁수는 화살 궤적을 판정 때 이미 쐈다
    if BattleVFX.ArcherIds[heroId] then return end
    local hero = HeroActor(slot)
    if hero then VFX.PlayWeaponSlash(hero, heroId) end
end

Handlers["Battle.DefenseJudge"] = function(p)
    for _, slot in ipairs(p.targetSlots or {}) do
        local hero = HeroActor(slot)
        if hero then
            -- 속성 공격은 판정과 상관없이 공격 자체를 보여 준다 (전기 = 쳐내기만, 불 = 회피만 가능)
            if p.element == "electric" then VFX.PlayElectricMagic(hero)
            elseif p.element == "fire" then VFX.PlayFireMagic(hero) end
            if p.result == "PARRY" then
                VFX.PlayParry(hero)
            elseif p.result == "DODGE" then
                VFX.PlayDodge(hero)
                VFX.PlayDustPuff(hero)
            elseif (p.damage or 0) > 0 and (p.element == nil or p.element == "none") then
                VFX.PlayHitImpact(hero)
            end
        end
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
                if hero then
                    VFX.PlayPaladinSkill(hero)
                    if Evo.HasFor(hero, "Light") then VFX.PlayPaladinBuff(hero) end   -- 6단계 빛: 빛 버프 오라를 겹친다
                end
            elseif b.id == "taunt" then
                local hero = HeroActor(b.slotIdx)
                if hero then VFX.PlayTaunt(hero, AliveEnemies()) end
                if HeroId(b.slotIdx) == "seongmin" and type(PlaySound2D) == "function" then
                    pcall(PlaySound2D, "Content/Sounds/SFX/SFX_TankerTaunt_TakeL.mp3", 0.90, 1.0)
                end
            elseif b.id == "enemy_blind" then
                for _, enemy in ipairs(AliveEnemies()) do VFX.PlayDazzleFlash(enemy) end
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

-- 진화 단계가 오르면 아군에게 진화 빛기둥 (내려갈 때는 없음)
BattleVFX.EvolutionTargets = { "BattleHero_1", "BattleHero_2", "BattleHero_3", "Player" }
local function OnEvoChanged(new, old)
    if not (new and old) or new <= old then return end
    for _, name in ipairs(BattleVFX.EvolutionTargets) do
        local a = GetActorByName(name)
        if a and a:IsValid() then VFX.PlayEvolution(a, { force = true }) end
    end
end

-- jrpg_battle은 게임 디렉터(jrpg_main)가 불러온다. 먼저 require하지 않고, 불러온 뒤에 한 번만 구독한다
local Subscribed = false
local EvoHooked = false   -- 모듈은 씬이 바뀌어도 남으므로 한 번만 등록한다
function BattleVFX.Tick(dt)
    Clock = Clock + (dt or 0)
    if not EvoHooked then
        EvoHooked = true
        Evo.OnChanged(OnEvoChanged)
    end
    if Subscribed then return end
    local ok, B = pcall(require, "jrpg_battle")
    if not ok or type(B) ~= "table" or type(B.Subscribe) ~= "function" then return end
    BattleModule = B
    B.Subscribe(OnEvent)
    Subscribed = true
end

return BattleVFX
