-- ============================================================================
-- jrpg_evo_hero.lua — 아군 캐릭터 겉모습: 도형 ↔ 마네킹 (담당: B, EVO-04)
-- ============================================================================
-- 스태틱 메시 기능(4단계) 전에는 직업 도형으로, 이후에는 직업 색을 입힌 마네킹으로 보인다 (기획 3.3).
--   바바리안 주황 정육면체 / 회피 탱커 파랑 넓은 상자 / 활 딜러 초록 가는 캡슐
--   마법사 보라 구 / 사제 흰 원기둥 / 성기사 노랑 원뿔        (색은 D의 UI.CLASS_COLORS와 같은 값)
--
-- 씬은 고치지 않는다. 실행 중에 액터에 "EvoHeroShape" 스태틱 메시 컴포넌트를 붙이고(C++ AddStaticMeshComponent),
-- 그 자리에 들어온 파티원에 맞춰 도형·크기·색을 바꾼다. 그래서 어느 스테이지 씬이든 같은 이름의 액터면 된다.
--   전투 슬롯  BattleHero_1~3  ← Run.party[1~3]    (대기 파티원 교체도 따라간다)
--   필드      Player          ← Run.party[Run.leaderIndex]  (리더 교체를 따라간다)
--
--   Hero.InitScene()        씬 시작 때 한 번 (디렉터가 부른다)
--   Hero.Tick(dt)           매 프레임 (디렉터가 부른다). 자리의 파티원이 바뀌면 다시 입히고, 2D에서는 도형 방향을 화면 축에 고정한다
--   Hero.Apply(actor, heroId, scale)   이 액터를 이 파티원 모습으로 (테스트·다른 씬용)
--   Hero.Shapes             직업별 도형 표 (크기는 m, 파티원 scale이 곱해진다)
--
-- 피격 깜빡임·쓰러짐 회색은 jrpg_evo_look이 도형에도 똑같이 칠한다 (Look.AddComponent로 넣어 둔다).
-- 무기 메시는 에셋을 구한 뒤 (EVO-04 나머지).
-- ============================================================================

local Evo = require("jrpg_evolution")
local Look = require("jrpg_evo_look")

local Hero = {}

-- 이름 끝을 _Shape로 하지 않는다 (진화 버전 전환 규칙 _Shape/_Tex/_Mesh와 섞이지 않게)
Hero.ShapeName = "EvoHeroShape"

-- 기본 도형 메시의 원래 크기 (엔진 FGeometryGenerator): 지름·높이와 원점 위치
--   Cube 1x1x1 가운데 / Sphere 지름 2 가운데 / Cylinder 지름 2 높이 1 가운데 / Cone 지름 2 높이 1 바닥이 원점 / Capsule 폭 1 높이 2 가운데
local MeshInfo = {
    Cube     = { W = 1, H = 1, Centered = true },
    Sphere   = { W = 2, H = 2, Centered = true },
    Cylinder = { W = 2, H = 1, Centered = true },
    Cone     = { W = 2, H = 1, Centered = false },
    Capsule  = { W = 1, H = 2, Centered = true },
}

-- 직업별 도형. Size = { 앞뒤(X), 좌우(Y), 높이(Z) } m. 마네킹 키가 약 1.8m
Hero.Shapes = {
    junwon    = { Mesh = "Cube",     Size = { 1.25, 1.25, 1.25 } },  -- 바바리안 · 큰 정육면체
    seongmin  = { Mesh = "Cube",     Size = { 0.90, 1.60, 1.15 } },  -- 회피 탱커 · 넓은 상자 (좌우로 넓다)
    jonggon   = { Mesh = "Capsule",  Size = { 0.55, 0.55, 1.80 } },  -- 활 딜러 · 가는 캡슐
    seokwon   = { Mesh = "Sphere",   Size = { 1.25, 1.25, 1.25 } },  -- 마법사 · 구
    seunghyun = { Mesh = "Cylinder", Size = { 0.90, 0.90, 1.55 } },  -- 사제 · 원기둥
    jeonghwan = { Mesh = "Cone",     Size = { 1.20, 1.20, 1.80 } },  -- 성기사 · 원뿔
}
Hero.DefaultShape = { Mesh = "Cube", Size = { 0.9, 0.9, 1.6 } }
Hero.DefaultColor = { 0.86, 0.86, 0.88 }

-- 직업 색은 D의 UI 표를 그대로 쓴다 (UI가 없는 테스트 씬이면 기본값)
local UIColors
local function HeroColor(heroId)
    if UIColors == nil then
        local ok, UI = pcall(require, "jrpg_ui")
        UIColors = (ok and type(UI) == "table" and UI.CLASS_COLORS) or false
    end
    return (UIColors and UIColors[heroId]) or Hero.DefaultColor
end

local function FindSkeletal(actor)
    for _, name in ipairs(actor:GetComponentNames()) do
        local comp = actor:GetComponent(name)
        if comp and comp:IsSkeletal() then return comp end
    end
end

-- 액터 UUID → { Actor, Shape, Skeletal, HeroId, Scale }
local Dressed = {}

local function ShowVersion(entry)
    if not entry.Actor:IsValid() then return end
    local mesh = Evo.HasFor(entry.Actor, "StaticMesh")
    if entry.Shape and entry.Shape:IsValid() and entry.Shape.Visible == mesh then entry.Shape.Visible = not mesh end
    if entry.Skeletal and entry.Skeletal:IsValid() and entry.Skeletal.Visible ~= mesh then entry.Skeletal.Visible = mesh end
end

function Hero.Apply(actor, heroId, scale)
    if not (actor and actor:IsValid()) then return end
    scale = scale or 1
    local key = actor.UUID
    local entry = Dressed[key]
    if not entry or not entry.Actor:IsValid() then
        entry = { Actor = actor, Skeletal = FindSkeletal(actor) }
        Dressed[key] = entry
    end

    local shape = Hero.Shapes[heroId] or Hero.DefaultShape
    local info = MeshInfo[shape.Mesh]
    local created = not (entry.Shape and entry.Shape:IsValid())
    if created then
        -- 캐릭터 캡슐이 게임에서 숨김이면(씬 기본값) 그 아래 메시도 전부 안 그려진다 (엔진은 부모 숨김을 자식에게 물려준다).
        -- 캡슐은 그릴 메시가 없으니 숨김만 풀어 도형·마네킹이 보이게 한다
        for _, name in ipairs(actor:GetComponentNames()) do
            local comp = actor:GetComponent(name)
            if comp and comp.ClassName == "UCapsuleComponent" and comp.HiddenInGame then comp.HiddenInGame = false end
        end
        entry.Shape = actor:AddStaticMeshComponent(Hero.ShapeName, shape.Mesh)
    elseif entry.Shape.StaticMesh ~= shape.Mesh then
        entry.Shape.StaticMesh = shape.Mesh
    end

    -- 크기·위치: 발바닥 = 스켈레탈 메시 자리 (전투 슬롯은 0, 필드 캐릭터는 캡슐 아래 -0.96)
    local sx, sy, sz = shape.Size[1] * scale, shape.Size[2] * scale, shape.Size[3] * scale
    actor:SetComponentRelativeScale(Hero.ShapeName, FVector(sx / info.W, sy / info.W, sz / info.H))
    local feet = entry.Skeletal and entry.Skeletal:IsValid() and entry.Skeletal.Location or FVector(0, 0, 0)
    entry.Shape.Location = FVector(feet.x, feet.y, feet.z + (info.Centered and sz * 0.5 or 0))

    -- 색: 도형·마네킹 둘 다 직업 색 (텍스처·빛·깜빡임·회색은 Look이 이 색 위에 얹는다)
    local c = HeroColor(heroId)
    Look.AddComponent(actor, entry.Shape)
    Look.SetColor(actor, entry.Shape, c[1], c[2], c[3])
    if entry.Skeletal and entry.Skeletal:IsValid() then Look.SetColor(actor, entry.Skeletal, c[1], c[2], c[3]) end

    -- 새로 붙인 도형도 그림자 토글을 따르게 한다
    if created then
        local ok, Shadow = pcall(require, "jrpg_evo_shadow")
        if ok then pcall(Shadow.Apply) end
    end

    entry.HeroId, entry.Scale = heroId, scale
    ShowVersion(entry)
end

-- ── 자리 ↔ 파티원 (A의 Run 상태를 읽기만 한다) ──
Hero.Slots = { "BattleHero_1", "BattleHero_2", "BattleHero_3" }
Hero.FieldActor = "Player"

local Session
local function Run()
    if Session == nil then
        local ok, S = pcall(require, "jrpg_session")
        Session = (ok and type(S) == "table") and S or false
    end
    return Session and Session.Run
end

-- 이름으로 찾은 액터를 기억한다. 없는 씬이면 1초마다 다시 찾는다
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

local Failed = {}   -- 실패한 액터는 한 번만 알리고 다시 시도하지 않는다 (디렉터 Tick이 에러로 꺼지지 않게)
local function Sync(actor, member)
    if not (actor and actor:IsValid() and member and member.id) then return end
    local entry = Dressed[actor.UUID]
    local scale = member.scale or 1
    if entry and entry.HeroId == member.id and entry.Scale == scale and entry.Shape and entry.Shape:IsValid() then return end
    local failKey = actor.UUID .. "/" .. member.id
    if Failed[failKey] then return end
    local ok, err = pcall(Hero.Apply, actor, member.id, scale)
    if not ok then
        Failed[failKey] = true
        print("[EvoHero] " .. actor.Name .. " (" .. member.id .. "): " .. tostring(err))
    end
end

-- 2D(3D 기능 전)에서는 도형 방향을 화면 축에 고정한다. 캐릭터가 적·이동 방향으로 돌아도 화면에서 도형이 돌지 않게
-- (위에서 본 정육면체가 돌면 2D처럼 보이지 않는다). 3D부터는 캐릭터와 같이 돈다
local function LockYaw(entry)
    if not (entry.Actor:IsValid() and entry.Shape and entry.Shape:IsValid()) then return end
    local want = 0
    if not Evo.HasFor(entry.Actor, "3D") then
        want = (GetTopDownYaw() - entry.Actor.Rotation.yaw) % 360
    end
    if entry.LockedYaw == nil or math.abs(entry.LockedYaw - want) > 0.25 then
        entry.Shape.Rotation = FRotator(0, want, 0)
        entry.LockedYaw = want
    end
end

function Hero.Tick(dt)
    Clock = Clock + (dt or 0)
    local run = Run()
    if run and run.party then
        for i, name in ipairs(Hero.Slots) do Sync(ActorNamed(name), run.party[i]) end
        Sync(ActorNamed(Hero.FieldActor), run.party[run.leaderIndex or 1])
    end
    for _, entry in pairs(Dressed) do pcall(LockYaw, entry) end
end

function Hero.RefreshAll()
    for key, entry in pairs(Dressed) do
        if entry.Actor:IsValid() then ShowVersion(entry) else Dressed[key] = nil end
    end
end

function Hero.InitScene()
    Hero.Tick(0)
    Evo.AddApplier(Hero.RefreshAll)
end

return Hero
