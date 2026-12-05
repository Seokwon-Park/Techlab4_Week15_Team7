-- ============================================================================
-- jrpg_evo_enemy.lua — 적 겉모습: 도형 ↔ 메시 (담당: B, EVO-04)
-- ============================================================================
-- 스태틱 메시 기능(보스 4 처치) 전에는 적이 기본 도형을 조합한 모양으로 보이고, 이후에는 적 모델(Enemy.Models)이 보인다.
--   보스 N은 기능 N에 맞춘 모델, 잡몹은 적 종류마다 잡몹 모델 중 하나를 무작위로 (한 판 동안 유지).
--   리깅된 모델은 적 스켈레탈 메시를 바꾸고 적 전용 애니 그래프를 만든다. 리깅 없는 모델은 스태틱 메시를 붙인다.
-- 보스 4는 "실제 모델을 가진 적"이라 보스 예외(Evo.SetAlwaysOn)로 처음부터 메시가 보인다.
--   일반 몹   : 회색 막대 두 개를 엇갈린 X자 + 가운데 검은 상자
--               2D(탑뷰)에서는 바닥에 눕힌 X, 3D부터는 아군 쪽을 보고 선 X (어느 카메라에서든 X로 읽히게)
--   보스      : 검은 구 + 사방 가시 4개 + 위로 솟은 뿔 3개 (가시 박힌 기뢰 같은 모양)
--   최종 보스 : 보스 모양에 가시가 8개, 몸은 짙은 보라 (빨강은 위험 칸 전용이라 쓰지 않는다)
-- 색은 기획 3.3 규칙대로 회색·검정 톤. 피격 깜빡임·쓰러짐 회색은 jrpg_evo_look이 도형에도 칠한다.
--
-- 씬은 고치지 않는다. 실행 중에 적 액터에 "EvoEnemy_<n>" 스태틱 메시 컴포넌트를 붙인다.
--   전투  BattleEnemy / BattleEnemy_2 / BattleEnemy_3  ← jrpg_battle의 Battle.enemies[1~3] (읽기만)
--   필드  ENCOUNTER_DB[].actorName 액터 (Enemy_Goblin 등) ← jrpg_data_enemy (읽기만, 모습은 조우의 대표 적)
--
--   Enemy.InitScene()            씬 시작 때 한 번 (디렉터가 부른다)
--   Enemy.Tick(dt)               매 프레임 (디렉터가 부른다). 자리의 적이 바뀌거나 2D↔3D가 바뀌면 다시 입힌다
--   Enemy.Apply(actor, kind, scale, model)   이 액터를 이 모양·모델로 (kind = "mob" | "boss" | "final", model = Enemy.Models 키, 테스트용)
--   Enemy.Models / BossModels / MobModels   모델 표 (크기·방향·텍스처·애니)
--   Enemy.Layouts                모양 표 (크기 m, 적 scale이 곱해진다)
-- ============================================================================

local Evo = require("jrpg_evolution")
local Look = require("jrpg_evo_look")

local Enemy = {}

Enemy.PartPrefix = "EvoEnemy_"

-- 기본 도형 메시의 원래 크기 (jrpg_evo_hero와 같다). Cone은 바닥 가운데가 원점이고 +Z로 솟는다
local MeshInfo = {
    Cube     = { W = 1, H = 1 },
    Sphere   = { W = 2, H = 2 },
    Cylinder = { W = 2, H = 1 },
    Cone     = { W = 2, H = 1 },
    Capsule  = { W = 1, H = 2 },
}

local Gray  = { 0.40, 0.40, 0.42 }
local Black = { 0.06, 0.06, 0.07 }
local Spike = { 0.55, 0.55, 0.58 }
local Pale  = { 0.80, 0.80, 0.84 }
local Violet = { 0.26, 0.12, 0.38 }

-- 부품: Mesh, Size = { X, Y, Z } m, Z = 부품 원점 높이(발바닥 기준), Rot = { pitch, yaw, roll }, Color
-- 모든 부품의 원점이 몸 가운데 축(X=Y=0)에 있어서 액터와 같이 돌 때 위치는 그대로 둬도 된다.
-- 가시(Cone)는 바닥을 몸 가운데에 두고 마주 보는 쌍으로만 놓는다 → 회전 부호가 어느 쪽이든 같은 모양이 된다
local function Spikes(count, startYaw, size, z, color)
    local list = {}
    for i = 0, count - 1 do
        table.insert(list, { Mesh = "Cone", Size = size, Z = z, Rot = { 90, startYaw + i * 360 / count, 0 }, Color = color })
    end
    return list
end

local function Join(...)
    local out = {}
    for _, list in ipairs({ ... }) do for _, p in ipairs(list) do table.insert(out, p) end end
    return out
end

local BossCoreZ = 1.15
local Boss01Tex = "Content/Evo/Enemies/Boss01/T_Boss01_Pattern.png"
local White = { 1.0, 1.0, 1.0 }
local ToneDark = { 0.22, 0.23, 0.27 }
local ToneMid  = { 0.52, 0.55, 0.62 }
local ToneLit  = { 0.86, 0.90, 0.96 }

local function BossLayout(coreColor, spikeCount, spikeColor, baseTex)
    local parts = Join(
        { { Mesh = "Sphere", Size = { 1.4, 1.4, 1.4 }, Z = BossCoreZ, Rot = { 0, 0, 0 }, Color = coreColor, BaseTex = baseTex } },
        Spikes(spikeCount, 45, { 0.5, 0.5, 1.75 }, BossCoreZ, spikeColor),
        {
            { Mesh = "Cone", Size = { 0.55, 0.55, 1.65 }, Z = BossCoreZ, Rot = { 0, 0, 0 },    Color = Pale, BaseTex = baseTex },   -- 정수리 뿔
            { Mesh = "Cone", Size = { 0.38, 0.38, 1.45 }, Z = BossCoreZ, Rot = { 35, 90, 0 },  Color = Pale, BaseTex = baseTex },   -- 양옆 뿔 (좌우 쌍)
            { Mesh = "Cone", Size = { 0.38, 0.38, 1.45 }, Z = BossCoreZ, Rot = { -35, 90, 0 }, Color = Pale, BaseTex = baseTex },
        })
    if baseTex then
        for _, p in ipairs(parts) do p.BaseTex = baseTex end
    end
    return parts
end

-- 보스 2(3D 보스) 및 보스 3(1+2 결합)용 입체 다면체 도형:
-- 2D 직교 탑뷰에서도 3면의 밝기 차이와 대각선 기울기(Pitch/Roll 35도)로 확연한 3D 입체감이 드러난다.
local function Boss3DLayout(baseTex)
    local c1 = baseTex and { 0.65, 0.68, 0.75 } or ToneDark
    local c2 = baseTex and { 0.90, 0.92, 0.96 } or ToneMid
    local c3 = baseTex and White or ToneLit
    return {
        -- 하단 어두운 받침 (비스듬히 눕힌 다각형 베이스)
        { Mesh = "Cube", Size = { 1.55, 1.55, 0.42 }, Z = 0.42, Rot = { 12, 22, 12 },  Color = c1, BaseTex = baseTex },
        -- 중단 입체 다이아몬드 큐브 (3축 대각선 기울기 → 2D 탑뷰에서도 3면이 동시에 보임)
        { Mesh = "Cube", Size = { 1.25, 1.25, 1.25 }, Z = 1.20, Rot = { 35, 45, 35 },  Color = c2, BaseTex = baseTex, Spin = 26 },
        -- 중단 교차 큐브 (반대 각도로 겹쳐 복합 팔면체 실루엣)
        { Mesh = "Cube", Size = { 1.05, 1.05, 1.05 }, Z = 1.20, Rot = { -35, 0, 35 },  Color = c1, BaseTex = baseTex, Spin = -20 },
        -- 상단 밝은 코어 결정체 (명암 대비로 높이감 강조)
        { Mesh = "Cube", Size = { 0.68, 0.68, 0.68 }, Z = 1.98, Rot = { 45, 45, 45 },  Color = c3, BaseTex = baseTex, Spin = 42 },
        -- 사방 입체 모서리 돌기 (원뿔 4개)
        { Mesh = "Cone", Size = { 0.42, 0.42, 1.55 }, Z = 1.20, Rot = { 65, 45, 0 },   Color = c3, BaseTex = baseTex, Spin = 26 },
        { Mesh = "Cone", Size = { 0.42, 0.42, 1.55 }, Z = 1.20, Rot = { 65, 135, 0 },  Color = c3, BaseTex = baseTex, Spin = 26 },
        { Mesh = "Cone", Size = { 0.42, 0.42, 1.55 }, Z = 1.20, Rot = { 65, 225, 0 },  Color = c3, BaseTex = baseTex, Spin = 26 },
        { Mesh = "Cone", Size = { 0.42, 0.42, 1.55 }, Z = 1.20, Rot = { 65, 315, 0 },  Color = c3, BaseTex = baseTex, Spin = 26 },
    }
end

-- Flat = 2D 탑뷰 (위에서 보이는 모양), Stand = 3D (아군 쪽에서 보이는 모양)
Enemy.Layouts = {
    mob = {
        Flat = {
            { Mesh = "Cube", Size = { 1.7, 0.34, 0.5 },   Z = 0.25, Rot = { 0, 45, 0 },  Color = Gray },
            { Mesh = "Cube", Size = { 1.7, 0.34, 0.5 },   Z = 0.25, Rot = { 0, -45, 0 }, Color = Gray },
            { Mesh = "Cube", Size = { 0.46, 0.46, 0.62 }, Z = 0.31, Rot = { 0, 45, 0 },  Color = Black },
        },
        Stand = {
            { Mesh = "Cube", Size = { 0.34, 0.34, 1.7 },  Z = 0.95, Rot = { 0, 0, 45 },  Color = Gray },
            { Mesh = "Cube", Size = { 0.34, 0.34, 1.7 },  Z = 0.95, Rot = { 0, 0, -45 }, Color = Gray },
            { Mesh = "Cube", Size = { 0.48, 0.48, 0.48 }, Z = 0.95, Rot = { 0, 0, 45 },  Color = Black },
        },
    },
    boss       = { Flat = BossLayout(Black, 4, Spike), Stand = BossLayout(Black, 4, Spike) },
    boss_tex   = { Flat = BossLayout(White, 4, White, Boss01Tex), Stand = BossLayout(White, 4, White, Boss01Tex) },
    boss_3d    = { Flat = Boss3DLayout(nil), Stand = Boss3DLayout(nil) },
    boss_audio = { Flat = Boss3DLayout(Boss01Tex), Stand = Boss3DLayout(Boss01Tex) },
    final      = { Flat = BossLayout(Violet, 8, Pale), Stand = BossLayout(Violet, 8, Pale) },
}

-- 적 데이터 → 모양 (보스 1=텍스처, 보스 2=3D 입체 도형, 보스 3=1+2 결합)
local function BossKindFor(t)
    local key = t and (t.bossException or t.unlockFeature)
    if key == "texture" then return "boss_tex" end
    if key == "3d"      then return "boss_3d" end
    if key == "audio"   then return "boss_audio" end
    return "boss"
end

local function KindOf(t)
    if not t then return "mob" end
    if t.isFinalBoss ~= nil then                       -- 전투 인스턴스: 전투 코드가 이미 정해 둔 값
        return t.isFinalBoss and "final" or (t.isBoss and BossKindFor(t) or "mob")
    end
    if t.kind == "final_boss" then return "final" end   -- 적 데이터 템플릿
    if t.kind == "boss" then return BossKindFor(t) end
    if t.isBoss then return "final" end
    return "mob"
end


-- ── 적 모델 (스태틱 메시 기능부터) ──
-- Skeletal = 적 액터의 스켈레탈 메시를 이 메시로 바꾼다 / Static = 스태틱 메시 컴포넌트를 붙이고 스켈레탈은 숨긴다
-- Size     = 모델의 가장 긴 변을 이 길이(m)로 맞춘다 (모델마다 단위가 달라 실행 중에 크기를 재서 맞춘다)
-- Yaw      = 모델 정면을 액터 정면(+X)에 맞추는 각도. 임포트한 모델이 옆이나 뒤를 보면 여기만 고친다
-- Color    = 텍스처에 곱할 색 (보스 7 거미는 어둡게)
-- Textures = 임포트 때 빠진 텍스처 채우기. Slot = 머티리얼 슬롯 이름(없으면 모든 빈 슬롯), Base/Normal = 텍스처
-- Clips    = 애니 (5단계 애니메이션 기능부터 재생). 없으면 기본 자세로 서 있고, 이동·피격은 대체 연출이 맡는다
local F = "Content/FBX/"
local PhobosClip = "FBX/Boss_Phobos/Boss_Phobos_zbs_phobos_qc_skeleton_"
local SpiderTextures = {
    { Slot = "M_spider",      Base = F .. "Mob_Spider/Textures/T_spider_A.png",      Normal = F .. "Mob_Spider/Textures/T_spider_N.png" },
    { Slot = "M_spiderBrain", Base = F .. "Mob_Spider/Textures/T_spiderBrain_A.png", Normal = F .. "Mob_Spider/Textures/T_spiderBrain_N.png" },
}
local SpiderClips = { Idle = "FBX/Mob_Spider/Mob_Spider_Walk.anim.bin", IdleRate = 0.35, Attack = "FBX/Mob_Spider/Mob_Spider_Attack.anim.bin" }

Enemy.Models = {
    -- 보스
    Boss_Orc     = { Static = "FBX/Boss_Orc/Boss_Orc_Static.fbx.bin", Size = 2.8 },
    Boss_Phobos  = { Skeletal = "FBX/Boss_Phobos/Boss_Phobos.fbx.bin", Size = 3.0,
                     Textures = { { Slot = "boss_b01", Base = F .. "Boss_Phobos/Textures/boss_b01.png" },
                                  { Slot = "boss_b02", Base = F .. "Boss_Phobos/Textures/boss_b02.png" },
                                  { Slot = "boss_b03", Base = F .. "Boss_Phobos/Textures/boss_b03.png" } },
                     Clips = { Idle = PhobosClip .. "zbs_idle1.anim.bin", Attack = PhobosClip .. "zbs_attack_justiceSwing.anim.bin",
                               Skill = PhobosClip .. "zbs_attack_shockwave.anim.bin", Hit = PhobosClip .. "gutshot.anim.bin" } },
    Boss_Slasher = { Skeletal = "FBX/Boss_Slasher/Boss_Slasher.fbx.bin", Size = 2.8,
                     Textures = { { Base = F .. "Boss_Slasher/Textures/Slasher_D.png", Normal = F .. "Boss_Slasher/Textures/Slasher_N.png" } } },
    Boss_Spider  = { Skeletal = "FBX/Mob_Spider/Mob_Spider.fbx.bin", Size = 3.4, Color = { 0.16, 0.15, 0.18 },
                     Textures = SpiderTextures, Clips = SpiderClips },
    Boss_Lion    = { Skeletal = "FBX/Boss_Lion/Boss_Lion.fbx.bin", Size = 3.0,
                     Aura = "Evo/Effects/BossAura/PS_BossParticleAura.particle" },
    Boss_Dragon  = { Static = "FBX/Boss_Dragon/Boss_Dragon_Static.fbx.bin", Size = 4.4 },
    Boss_Final   = { Static = "FBX/Boss_Final/Boss_Final_Static.fbx.bin", Size = 3.4 },
    -- 잡몹
    Mob_Rat      = { Skeletal = "FBX/Mob_Rat/Mob_Rat.fbx.bin", Size = 4.2,
                     Textures = { { Base = F .. "Mob_Rat/Textures/T_rat_A.png", Normal = F .. "Mob_Rat/Textures/T_rat_N.png" } } },
    Mob_Spider   = { Skeletal = "FBX/Mob_Spider/Mob_Spider.fbx.bin", Size = 1.6, Textures = SpiderTextures, Clips = SpiderClips },
    Mob_Enemy01  = { Static = "FBX/Mob_Enemy01/Mob_Enemy01_Static.fbx.bin", Size = 1.7 },
}

-- 보스 N = 기능 N (적 데이터의 bossException / unlockFeature 키). 보스 7 그림자 덩어리는 거미를 키워 어둡게
Enemy.BossModels = {
    static_mesh = "Boss_Orc",      -- 보스 4 실제 모델 (애니 기능 전이라 정지 모델)
    anim        = "Boss_Phobos",   -- 보스 5 애니메이션
    light       = "Boss_Slasher",  -- 보스 6 빛·노멀 맵
    shadow      = "Boss_Spider",   -- 보스 7 그림자 덩어리
    particle    = "Boss_Lion",     -- 보스 8 이펙트 휘감기
    terrain     = "Boss_Dragon",   -- 보스 9 지형
}
Enemy.BossFallback = { "Boss_Orc", "Boss_Phobos", "Boss_Slasher", "Boss_Lion", "Boss_Dragon" }
Enemy.FinalModel = "Boss_Final"
Enemy.MobModels = { "Mob_Rat", "Mob_Spider", "Mob_Enemy01" }   -- 잡몹은 적 종류마다 이 중 하나를 무작위로 (한 판 동안 유지)
Enemy.MobSizeJitter = 0.12                                      -- 같은 모델끼리도 덜 똑같아 보이게 크기 ±12%
Enemy.ModelCompName = "EvoEnemyModel"

local function StringHash(s)
    local h = 0
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 2147483647 end
    return h
end

local MobPick = {}    -- 적 id → 모델 이름 (한 판 동안 같은 종류는 같은 모습)
local function ModelFor(t, kind)
    if kind == "final" then return Enemy.FinalModel end
    local id = tostring(t and t.id or "?")
    if kind == "boss" or kind == "boss_tex" or kind == "boss_3d" or kind == "boss_audio" then
        local key = t and (t.bossException or t.unlockFeature)
        if key and Enemy.BossModels[key] then return Enemy.BossModels[key] end
        return Enemy.BossFallback[StringHash(id) % #Enemy.BossFallback + 1]
    end
    if not MobPick[id] then MobPick[id] = Enemy.MobModels[math.random(1, #Enemy.MobModels)] end
    return MobPick[id]
end

local function FindSkeletal(actor)
    for _, name in ipairs(actor:GetComponentNames()) do
        local comp = actor:GetComponent(name)
        if comp and comp:IsSkeletal() then return comp end
    end
end

-- 액터 UUID → { Actor, Skeletal, Parts, Kind, Scale, Mode, LockedYaw, Model, ModelComp, Fit, ScaleFix, Jitter }
local Dressed = {}

local function ModeFor(actor)
    return Evo.HasFor(actor, "3D") and "Stand" or "Flat"
end

-- 2D에서는 도형 방향을 화면 축에 고정한다 (jrpg_evo_hero와 같다). 3D부터는 액터와 같이 돈다
local function WantYaw(actor)
    if Evo.HasFor(actor, "3D") then return 0 end
    return (GetTopDownYaw() - actor.Rotation.yaw) % 360
end

local function PlaceParts(entry, spinAngle)
    local layout = Enemy.Layouts[entry.Kind][entry.Mode]
    local yaw = WantYaw(entry.Actor)
    local s = entry.Scale
    local feet = entry.FeetPos or FVector(0, 0, 0)
    local spin = spinAngle or 0
    for i, comp in ipairs(entry.Parts) do
        local p = layout[i]
        if p and comp:IsValid() then
            local info = MeshInfo[p.Mesh]
            entry.Actor:SetComponentRelativeScale(comp.Name, FVector(p.Size[1] * s / info.W, p.Size[2] * s / info.W, p.Size[3] * s / info.H))
            comp.Location = FVector(feet.x, feet.y, feet.z + p.Z * s)
            local extraYaw = p.Spin and (spin * p.Spin) or 0
            comp.Rotation = FRotator(p.Rot[1], p.Rot[2] + yaw + extraYaw, p.Rot[3])
        end
    end
    entry.LockedYaw = yaw
end

-- 모델 컴포넌트: 스켈레탈 모델은 원래 스켈레탈, 스태틱 모델은 새로 붙인 컴포넌트
local function ModelComp(entry)
    local model = entry.Model and Enemy.Models[entry.Model]
    if not model then return nil end
    if model.Static then return entry.ModelComp end
    return entry.Skeletal
end

local function ShowVersion(entry)
    if not entry.Actor:IsValid() then return end
    local mesh = Evo.HasFor(entry.Actor, "StaticMesh")
    local count = #Enemy.Layouts[entry.Kind][entry.Mode]
    for i, comp in ipairs(entry.Parts) do
        local want = (not mesh) and i <= count
        if comp:IsValid() and comp.Visible ~= want then comp.Visible = want end
    end
    local model = entry.Model and Enemy.Models[entry.Model]
    local showSkeletal = mesh and (model == nil or model.Skeletal ~= nil)
    if entry.Skeletal and entry.Skeletal:IsValid() and entry.Skeletal.Visible ~= showSkeletal then entry.Skeletal.Visible = showSkeletal end
    if entry.ModelComp and entry.ModelComp:IsValid() then
        local showStatic = mesh and model ~= nil and model.Static ~= nil
        if entry.ModelComp.Visible ~= showStatic then entry.ModelComp.Visible = showStatic end
    end
end

-- 빠진 텍스처를 슬롯 이름으로 채운다 (지금 색 텍스처가 없는 슬롯만)
local function FillTextures(comp, rules)
    if not rules then return end
    for slot = 0, comp:GetNumMaterials() - 1 do
        local cur = comp:GetMaterialTexture(slot, "BaseColorTexture")
        local has = cur ~= nil and cur ~= "" and cur ~= "WhiteTexture"
        if not has then
            local slotName = comp.GetMaterialSlotName and comp:GetMaterialSlotName(slot) or ""
            for _, rule in ipairs(rules) do
                if rule.Slot == nil or slotName:find(rule.Slot, 1, true) == 1 then
                    if rule.Base then comp:SetMaterialTexture(slot, "BaseColorTexture", rule.Base) end
                    if rule.Normal then comp:SetMaterialTexture(slot, "NormalTexture", rule.Normal) end
                    break
                end
            end
        end
    end
end

-- 적 전용 애니 그래프. 전투 코드가 쓰는 변수 이름(DoAttack·DoSkill·DoHit·IsDead)을 그대로 쓴다.
-- 클립이 없는 모델은 빈 그래프 → 기본 자세 (다른 스켈레톤의 UAL 그래프가 남지 않게)
local function GraphMark(name) return "AnimSet_Enemy_" .. name end

local function BuildGraph(actor, name)
    local model = Enemy.Models[name]
    local graph = actor:CreateAnimGraph()
    graph:SetBool(GraphMark(name), true)
    local C = model.Clips
    if not (C and C.Idle) then return end
    local function Player(path, loop, rate)
        local seq = graph:LoadSequence(path)
        if not seq then error("EvoEnemy: animation not found: " .. path) end
        return graph:SequencePlayer(seq, { Loop = loop, PlayRate = rate or 1 })
    end
    local machine = graph:StateMachine()
    local sIdle = machine:AddState("Idle", Player(C.Idle, true, C.IdleRate))
    if C.Attack then
        local sAttack = machine:AddState("Attack", Player(C.Attack, false), { OnExit = { Bool = "DoAttack", Value = false } })
        machine:AddTransition(sIdle, sAttack, { Bool = "DoAttack", Value = true }, { Crossfade = 0.08 })
        machine:AddTransition(sAttack, sIdle, { Finished = true }, { Crossfade = 0.12 })
        local sSkill = machine:AddState("Skill", Player(C.Skill or C.Attack, false), { OnExit = { Bool = "DoSkill", Value = false } })
        machine:AddTransition(sIdle, sSkill, { Bool = "DoSkill", Value = true }, { Crossfade = 0.08 })
        machine:AddTransition(sSkill, sIdle, { Finished = true }, { Crossfade = 0.12 })
    end
    if C.Hit then
        local sHit = machine:AddState("Hit", Player(C.Hit, false), { OnExit = { Bool = "DoHit", Value = false } })
        machine:AddTransition(sIdle, sHit, { Bool = "DoHit", Value = true }, { Crossfade = 0.06 })
        machine:AddTransition(sHit, sIdle, { Finished = true }, { Crossfade = 0.12 })
        -- 쓰러짐 클립이 없어 피격 클립을 느리게 한 번 틀고 멈춘다 (회색·넘어짐은 대체 연출)
        local sDeath = machine:AddState("Death", Player(C.Hit, false, 0.6))
        machine:AddTransition(nil, sDeath, { Bool = "IsDead", Value = true }, { Priority = -2, Crossfade = 0.10 })
        machine:AddTransition(sDeath, sIdle, { Bool = "IsDead", Value = false }, { Crossfade = 0.10 })
    end
    machine:SetInitialState(sIdle)
    graph:SetRoot(machine)
end

local function GraphReady(actor, name)
    local graph = actor:GetAnimGraph()
    return graph ~= nil and graph:GetBool(GraphMark(name), false)
end

-- 모델을 입힌다. 크기 맞추기는 메시 크기를 잴 수 있을 때 Tick에서 한다 (entry.Fit)
local function DressModel(entry, name)
    local model = Enemy.Models[name]
    if not model then return end
    local actor = entry.Actor
    if model.Static then
        local comp = entry.ModelComp
        if not (comp and comp:IsValid()) then
            comp = actor:AddStaticMeshComponent(Enemy.ModelCompName, model.Static)
            entry.ModelComp = comp
            Look.AddComponent(actor, comp)
        elseif comp.StaticMesh ~= model.Static then
            comp.StaticMesh = model.Static
            Look.RescanComponent(actor, comp)
        end
        FillTextures(comp, model.Textures)
        local c = model.Color or { 1, 1, 1 }
        Look.SetColor(actor, comp, c[1], c[2], c[3])
        comp.Rotation = FRotator(0, model.Yaw or 0, 0)
    elseif entry.Skeletal and entry.Skeletal:IsValid() then
        local comp = entry.Skeletal
        if comp.SkeletalMesh ~= model.Skeletal then
            comp.SkeletalMesh = model.Skeletal     -- 덮어쓴 머티리얼은 엔진이 지운다 → 텍스처 채우기·Look 다시 읽기
            FillTextures(comp, model.Textures)
            Look.RescanComponent(actor, comp)
        end
        local c = model.Color or { 1, 1, 1 }
        Look.SetColor(actor, comp, c[1], c[2], c[3])
        comp.Rotation = FRotator(0, model.Yaw or 0, 0)
        entry.GraphFailed = nil
        local ok, err = pcall(BuildGraph, actor, name)
        if not ok then
            entry.GraphFailed = true
            print("[EvoEnemy] " .. actor.Name .. " anim graph: " .. tostring(err))
        end
    end
    -- 메시를 바꾼 프레임에는 스켈레탈 크기가 아직 이전 메시 값일 수 있어 두 프레임 뒤에 잰다
    entry.Model, entry.Fit, entry.FitWait, entry.ScaleFix = name, true, 2, nil
    entry.Jitter = (entry.Kind == "mob") and (1 + (math.random() * 2 - 1) * Enemy.MobSizeJitter) or 1
end

-- 메시 크기를 재서 가장 긴 변을 Size로 맞추고, 발바닥(가장 낮은 점)을 바닥에 놓는다
local function FitModel(entry)
    local comp = ModelComp(entry)
    local model = Enemy.Models[entry.Model]
    if not (comp and comp:IsValid() and comp.GetLocalBounds) then return end
    local mn, mx = comp:GetLocalBounds()
    local dx, dy, dz = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
    local longest = math.max(dx, dy, dz)
    if longest <= 1e-4 then return end            -- 아직 메시가 준비 안 됨 → 다음 Tick
    local s = model.Size * entry.Jitter / longest
    entry.ScaleFix = FVector(s, s, s)
    entry.Actor:SetComponentRelativeScale(comp.Name, entry.ScaleFix)
    local feet = entry.FeetPos or FVector(0, 0, 0)
    comp.Location = FVector(feet.x, feet.y, feet.z - mn.z * s)
    entry.Fit = false
end

function Enemy.Apply(actor, kind, scale, modelName)
    if not (actor and actor:IsValid()) then return end
    kind = Enemy.Layouts[kind] and kind or "mob"
    scale = scale or 1
    local entry = Dressed[actor.UUID]
    if not entry or not entry.Actor:IsValid() then
        entry = { Actor = actor, Skeletal = FindSkeletal(actor), Parts = {} }
        entry.FeetPos = entry.Skeletal and entry.Skeletal:IsValid() and entry.Skeletal.Location or FVector(0, 0, 0)
        Dressed[actor.UUID] = entry
        -- 캡슐이 게임에서 숨김이면 그 아래 도형도 안 그려진다 (jrpg_evo_hero와 같은 처리)
        for _, name in ipairs(actor:GetComponentNames()) do
            local comp = actor:GetComponent(name)
            if comp and comp.ClassName == "UCapsuleComponent" and comp.HiddenInGame then comp.HiddenInGame = false end
        end
    end
    entry.Kind, entry.Scale, entry.Mode = kind, scale, ModeFor(actor)

    local layout = Enemy.Layouts[kind][entry.Mode]
    local created = false
    if kind == "boss_tex" or kind == "boss_audio" then
        Evo.SetAlwaysOn(actor.Name, "Texture")
    end
    for i, p in ipairs(layout) do
        local comp = entry.Parts[i]
        if not (comp and comp:IsValid()) then
            comp = actor:AddStaticMeshComponent(Enemy.PartPrefix .. i, p.Mesh)
            entry.Parts[i] = comp
            Look.AddComponent(actor, comp)
            created = true
        elseif comp.StaticMesh ~= p.Mesh then
            comp.StaticMesh = p.Mesh
        end
        if p.BaseTex then
            for slot = 0, comp:GetNumMaterials() - 1 do
                comp:SetMaterialTexture(slot, "BaseColorTexture", p.BaseTex)
            end
            Look.RescanComponent(actor, comp)
        end
        Look.SetColor(actor, comp, p.Color[1], p.Color[2], p.Color[3])
    end
    PlaceParts(entry)

    if modelName and modelName ~= entry.Model then
        DressModel(entry, modelName)
        created = true
    end

    -- 보스 8(파티클 보스) 등 모델 전용 상시 오라 휘감기 (예외 기능 Particle 켜고 루프 재생)
    local modelSpec = modelName and Enemy.Models[modelName] or nil
    if modelSpec and modelSpec.Aura and actor.AddParticleSystemComponent then
        Evo.SetAlwaysOn(actor.Name, "Particle")
        local aura = entry.AuraComp
        if not (aura and aura:IsValid()) then
            aura = actor:AddParticleSystemComponent("EvoBossAura", modelSpec.Aura, true)
            entry.AuraComp = aura
        elseif aura.ParticleTemplate ~= modelSpec.Aura then
            aura.ParticleTemplate = modelSpec.Aura
        end
        local feet = entry.FeetPos or FVector(0, 0, 0)
        aura.Location = FVector(feet.x, feet.y, feet.z)
        aura.Visible = true
        aura:ActivateParticle(true)
    elseif entry.AuraComp and entry.AuraComp:IsValid() then
        entry.AuraComp.Visible = false
        entry.AuraComp:DeactivateParticle()
    end

    if created then
        local ok, Shadow = pcall(require, "jrpg_evo_shadow")
        if ok then pcall(Shadow.Apply) end
    end
    ShowVersion(entry)
end

-- ── 자리 ↔ 적 (A의 전투 상태, C의 적 데이터를 읽기만 한다) ──
Enemy.BattleSlots = { "BattleEnemy", "BattleEnemy_2", "BattleEnemy_3" }

-- 필드 적 액터 → 적 템플릿. 액터 이름은 조우(ENCOUNTER_DB)에 있고, 모습은 그 조우의 대표 적(보스가 있으면 보스)을 따른다.
-- 적 템플릿에 actorName이 직접 있으면 그것도 쓴다 (STAGE-03 전 데이터 호환)
local FieldEnemies
local function DB()
    if FieldEnemies == nil then
        FieldEnemies = {}
        local ok, D = pcall(require, "jrpg_data_enemy")
        if ok and type(D) == "table" and type(D.ENEMY_DB) == "table" then
            local seen = {}
            for _, enc in pairs(D.ENCOUNTER_DB or {}) do
                if enc.actorName and not seen[enc.actorName] then
                    local pick
                    for _, id in ipairs(enc.enemies or {}) do
                        local t = D.ENEMY_DB[id]
                        if t and (not pick or (t.kind ~= "mob" and pick.kind == "mob")) then pick = t end
                    end
                    if pick then
                        seen[enc.actorName] = true
                        table.insert(FieldEnemies, { ActorName = enc.actorName, Template = pick })
                    end
                end
            end
            for _, t in pairs(D.ENEMY_DB) do
                if t.actorName and not seen[t.actorName] then
                    seen[t.actorName] = true
                    table.insert(FieldEnemies, { ActorName = t.actorName, Template = t })
                end
            end
        end
    end
    return FieldEnemies
end

local Actors, Missing = {}, {}
local Clock = 0
local function ActorNamed(name)
    local a = Actors[name]
    if a and a:IsValid() then return a end
    if Missing[name] and Clock - Missing[name] < 1.0 then return nil end
    a = GetActorByName(name)
    Actors[name] = a
    Missing[name] = (a == nil) and Clock or nil
    return a
end

local Failed = {}
local function Sync(actor, t, scale)
    if not (actor and actor:IsValid()) then return end
    local kind = KindOf(t)
    local modelName = ModelFor(t, kind)
    local entry = Dressed[actor.UUID]
    if entry and entry.Kind == kind and entry.Scale == scale and entry.Mode == ModeFor(actor) and entry.Model == modelName then return end
    local failKey = actor.UUID .. "/" .. kind .. "/" .. tostring(modelName)
    if Failed[failKey] then return end
    local ok, err = pcall(Enemy.Apply, actor, kind, scale, modelName)
    if not ok then
        Failed[failKey] = true
        print("[EvoEnemy] " .. actor.Name .. " (" .. kind .. ", " .. tostring(modelName) .. "): " .. tostring(err))
    end
end

local BattleMod
local function BattleEnemies()
    if BattleMod == nil then
        local ok, B = pcall(require, "jrpg_battle")
        BattleMod = (ok and type(B) == "table") and B or false
    end
    local state = BattleMod and BattleMod.GetBattleState and BattleMod.GetBattleState() or nil
    return state and state.enemies or nil
end

local function TickEntry(entry)
    if entry.LockedYaw and math.abs(entry.LockedYaw - WantYaw(entry.Actor)) > 0.25 then PlaceParts(entry) end
    if entry.AuraComp and entry.AuraComp:IsValid() and entry.AuraComp.Visible then
        entry.AuraComp.Rotation = FRotator(0, (Clock * 110) % 360, 0)
    end
    if not entry.Model then return end
    if entry.Fit then
        if (entry.FitWait or 0) > 0 then entry.FitWait = entry.FitWait - 1 else FitModel(entry) end
    end
    local model = Enemy.Models[entry.Model]
    -- 전투 코드(A)는 적 스켈레탈 크기를 0.01 × 적 크기로 다시 쓴다 → 맞춘 크기로 되돌린다
    if model.Skeletal and entry.ScaleFix and entry.Skeletal and entry.Skeletal:IsValid() then
        entry.Actor:SetComponentRelativeScale(entry.Skeletal.Name, entry.ScaleFix)
    end
    -- 액터 스크립트(jrpg_battle_actor)가 BeginPlay·리로드에서 UAL 그래프를 다시 만들면 이 모델의 그래프로 되돌린다
    if model.Skeletal and not entry.GraphFailed and not GraphReady(entry.Actor, entry.Model) then
        local ok, err = pcall(BuildGraph, entry.Actor, entry.Model)
        if not ok then
            entry.GraphFailed = true
            print("[EvoEnemy] " .. entry.Actor.Name .. " anim graph: " .. tostring(err))
        end
    end
end

function Enemy.Tick(dt)
    Clock = Clock + (dt or 0)
    local enemies = BattleEnemies()
    if enemies then
        for i, name in ipairs(Enemy.BattleSlots) do
            local e = enemies[i]
            if e then
                local actor = (e.actor and e.actor:IsValid()) and e.actor or ActorNamed(name)
                Sync(actor, e, e.scale or 1)
            end
        end
    end
    for _, f in ipairs(DB()) do
        Sync(ActorNamed(f.ActorName), f.Template, 1)
    end
    for key, entry in pairs(Dressed) do
        if entry.Actor:IsValid() then
            if (entry.Kind == "boss_3d" or entry.Kind == "boss_audio") and not Evo.HasFor(entry.Actor, "StaticMesh") then
                pcall(PlaceParts, entry, Clock)
            end
            local ok, err = pcall(TickEntry, entry)
            if not ok and not entry.TickFailed then
                entry.TickFailed = true
                print("[EvoEnemy] " .. entry.Actor.Name .. " tick: " .. tostring(err))
            end
        else
            Dressed[key] = nil
        end
    end
end

function Enemy.RefreshAll()
    for key, entry in pairs(Dressed) do
        if entry.Actor:IsValid() then
            -- 2D↔3D가 바뀌었으면 다음 Tick의 Sync가 모양을 다시 놓는다. 여기서는 보이기만 맞춘다
            ShowVersion(entry)
        else
            Dressed[key] = nil
        end
    end
end

function Enemy.InitScene()
    Enemy.Tick(0)
    Evo.AddApplier(Enemy.RefreshAll)
end

return Enemy
