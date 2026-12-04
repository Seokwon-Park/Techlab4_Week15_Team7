-- ============================================================================
-- jrpg_evo_enemy.lua — 적 겉모습: 도형 ↔ 메시 (담당: B, EVO-04)
-- ============================================================================
-- 스태틱 메시 기능(보스 4 처치) 전에는 적이 기본 도형을 조합한 모양으로 보이고, 이후에는 원래 스켈레탈 메시가 보인다.
-- 보스 4는 "실제 모델을 가진 적"이라 보스 예외(Evo.SetAlwaysOn)로 처음부터 메시가 보인다.
--   일반 몹   : 회색 막대 두 개를 엇갈린 X자 + 가운데 검은 상자
--               2D(탑뷰)에서는 바닥에 눕힌 X, 3D부터는 아군 쪽을 보고 선 X (어느 카메라에서든 X로 읽히게)
--   보스      : 검은 구 + 사방 가시 4개 + 위로 솟은 뿔 3개 (가시 박힌 기뢰 같은 모양)
--   최종 보스 : 보스 모양에 가시가 8개, 몸은 짙은 보라 (빨강은 위험 칸 전용이라 쓰지 않는다)
-- 색은 기획 3.3 규칙대로 회색·검정 톤. 피격 깜빡임·쓰러짐 회색은 jrpg_evo_look이 도형에도 칠한다.
--
-- 씬은 고치지 않는다. 실행 중에 적 액터에 "EvoEnemy_<n>" 스태틱 메시 컴포넌트를 붙인다.
--   전투  BattleEnemy / BattleEnemy_2 / BattleEnemy_3  ← jrpg_battle의 Battle.enemies[1~3] (읽기만)
--   필드  ENEMY_DB[].actorName 액터 (Enemy_Goblin 등)   ← jrpg_data_enemy (읽기만)
--
--   Enemy.InitScene()            씬 시작 때 한 번 (디렉터가 부른다)
--   Enemy.Tick(dt)               매 프레임 (디렉터가 부른다). 자리의 적이 바뀌거나 2D↔3D가 바뀌면 다시 입힌다
--   Enemy.Apply(actor, kind, scale)   이 액터를 이 모양으로 (kind = "mob" | "boss" | "final", 테스트용)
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
local function BossLayout(coreColor, spikeCount, spikeColor)
    return Join(
        { { Mesh = "Sphere", Size = { 1.4, 1.4, 1.4 }, Z = BossCoreZ, Rot = { 0, 0, 0 }, Color = coreColor } },
        Spikes(spikeCount, 45, { 0.5, 0.5, 1.75 }, BossCoreZ, spikeColor),
        {
            { Mesh = "Cone", Size = { 0.55, 0.55, 1.65 }, Z = BossCoreZ, Rot = { 0, 0, 0 },    Color = Pale },   -- 정수리 뿔
            { Mesh = "Cone", Size = { 0.38, 0.38, 1.45 }, Z = BossCoreZ, Rot = { 35, 90, 0 },  Color = Pale },   -- 양옆 뿔 (좌우 쌍)
            { Mesh = "Cone", Size = { 0.38, 0.38, 1.45 }, Z = BossCoreZ, Rot = { -35, 90, 0 }, Color = Pale },
        })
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
    boss  = { Flat = BossLayout(Black, 4, Spike),  Stand = BossLayout(Black, 4, Spike) },
    final = { Flat = BossLayout(Violet, 8, Pale), Stand = BossLayout(Violet, 8, Pale) },
}

-- 적 데이터 → 모양 (jrpg_battle MakeEnemyInstance와 같은 규칙: kind 없는 보스는 최종 보스)
local function KindOf(t)
    if not t then return "mob" end
    if t.isFinalBoss ~= nil then                       -- 전투 인스턴스: 전투 코드가 이미 정해 둔 값
        return t.isFinalBoss and "final" or (t.isBoss and "boss" or "mob")
    end
    if t.kind == "final_boss" then return "final" end   -- 적 데이터 템플릿
    if t.kind == "boss" then return "boss" end
    if t.isBoss then return "final" end
    return "mob"
end

local function FindSkeletal(actor)
    for _, name in ipairs(actor:GetComponentNames()) do
        local comp = actor:GetComponent(name)
        if comp and comp:IsSkeletal() then return comp end
    end
end

-- 액터 UUID → { Actor, Skeletal, Parts = { comp... }, Kind, Scale, Mode, LockedYaw }
local Dressed = {}

local function ModeFor(actor)
    return Evo.HasFor(actor, "3D") and "Stand" or "Flat"
end

-- 2D에서는 도형 방향을 화면 축에 고정한다 (jrpg_evo_hero와 같다). 3D부터는 액터와 같이 돈다
local function WantYaw(actor)
    if Evo.HasFor(actor, "3D") then return 0 end
    return (GetTopDownYaw() - actor.Rotation.yaw) % 360
end

local function PlaceParts(entry)
    local layout = Enemy.Layouts[entry.Kind][entry.Mode]
    local yaw = WantYaw(entry.Actor)
    local s = entry.Scale
    local feet = entry.Skeletal and entry.Skeletal:IsValid() and entry.Skeletal.Location or FVector(0, 0, 0)
    for i, comp in ipairs(entry.Parts) do
        local p = layout[i]
        if p and comp:IsValid() then
            local info = MeshInfo[p.Mesh]
            entry.Actor:SetComponentRelativeScale(comp.Name, FVector(p.Size[1] * s / info.W, p.Size[2] * s / info.W, p.Size[3] * s / info.H))
            comp.Location = FVector(feet.x, feet.y, feet.z + p.Z * s)
            comp.Rotation = FRotator(p.Rot[1], p.Rot[2] + yaw, p.Rot[3])
        end
    end
    entry.LockedYaw = yaw
end

local function ShowVersion(entry)
    if not entry.Actor:IsValid() then return end
    local mesh = Evo.HasFor(entry.Actor, "StaticMesh")
    local count = #Enemy.Layouts[entry.Kind][entry.Mode]
    for i, comp in ipairs(entry.Parts) do
        local want = (not mesh) and i <= count
        if comp:IsValid() and comp.Visible ~= want then comp.Visible = want end
    end
    if entry.Skeletal and entry.Skeletal:IsValid() and entry.Skeletal.Visible ~= mesh then entry.Skeletal.Visible = mesh end
end

function Enemy.Apply(actor, kind, scale)
    if not (actor and actor:IsValid()) then return end
    kind = Enemy.Layouts[kind] and kind or "mob"
    scale = scale or 1
    local entry = Dressed[actor.UUID]
    if not entry or not entry.Actor:IsValid() then
        entry = { Actor = actor, Skeletal = FindSkeletal(actor), Parts = {} }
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
        Look.SetColor(actor, comp, p.Color[1], p.Color[2], p.Color[3])
    end
    PlaceParts(entry)

    if created then
        local ok, Shadow = pcall(require, "jrpg_evo_shadow")
        if ok then pcall(Shadow.Apply) end
    end
    ShowVersion(entry)
end

-- ── 자리 ↔ 적 (A의 전투 상태, C의 적 데이터를 읽기만 한다) ──
Enemy.BattleSlots = { "BattleEnemy", "BattleEnemy_2", "BattleEnemy_3" }

local EnemyDB
local function DB()
    if EnemyDB == nil then
        local ok, D = pcall(require, "jrpg_data_enemy")
        EnemyDB = (ok and type(D) == "table" and D.ENEMY_DB) or false
    end
    return EnemyDB or nil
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
local function Sync(actor, kind, scale)
    if not (actor and actor:IsValid()) then return end
    local entry = Dressed[actor.UUID]
    if entry and entry.Kind == kind and entry.Scale == scale and entry.Mode == ModeFor(actor) then return end
    local failKey = actor.UUID .. "/" .. kind
    if Failed[failKey] then return end
    local ok, err = pcall(Enemy.Apply, actor, kind, scale)
    if not ok then
        Failed[failKey] = true
        print("[EvoEnemy] " .. actor.Name .. " (" .. kind .. "): " .. tostring(err))
    end
end

local function BattleEnemies()
    local B = package.loaded["jrpg_battle"]
    local state = type(B) == "table" and B.GetBattleState and B.GetBattleState() or nil
    return state and state.enemies or nil
end

function Enemy.Tick(dt)
    Clock = Clock + (dt or 0)
    local enemies = BattleEnemies()
    if enemies then
        for i, name in ipairs(Enemy.BattleSlots) do
            local e = enemies[i]
            if e then
                local actor = (e.actor and e.actor:IsValid()) and e.actor or ActorNamed(name)
                Sync(actor, KindOf(e), e.scale or 1)
            end
        end
    end
    local db = DB()
    if db then
        for _, t in pairs(db) do
            if t.actorName then Sync(ActorNamed(t.actorName), KindOf(t), 1) end
        end
    end
    for key, entry in pairs(Dressed) do
        if entry.Actor:IsValid() then
            if entry.LockedYaw and math.abs(entry.LockedYaw - WantYaw(entry.Actor)) > 0.25 then pcall(PlaceParts, entry) end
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
