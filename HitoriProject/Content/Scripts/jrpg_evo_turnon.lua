-- ============================================================================
-- jrpg_evo_turnon.lua — 기능별 켜짐 연출 (담당: B, B 계획 16번)
-- ============================================================================
-- 진화 연출(jrpg_evo_cutscene.lua) 4단계에서 부른다. 각 함수는 ctx를 받는다:
--   ctx.Apply()          기능을 켠다 (Evo.SetStage). 안 부르면 연출이 끝난 뒤 자동으로 켠다
--   ctx.Wait(초)          실제 시간으로 기다린다. Tab으로 넘기면 false
--   ctx.Frame()          한 프레임 기다린다. Tab으로 넘기면 false
--   ctx.Reveal(blend)    씬의 EvoReveal_<기능 Id> 카메라로 넘어간다 (없으면 nil, 지금 화면 그대로)
--   ctx.Flash(alpha, 초)  하얗게 번쩍
--
-- 씬 배치 규칙 (C가 스테이지 씬에 둔다. Content/Evo/README.md에도 적음)
--   EvoReveal_<기능 Id>     연출 동안 쓸 카메라 (ACameraActor). 그 기능 때문에 달라지는 곳을 비춘다
--   3D      EvoReveal_3D_Focus (선택): 탑뷰가 처음 내려다볼 점. 없으면 카메라 정면 10m
--           배치: 다리·지붕 아래로 지나가는 통로. 탑뷰에서는 덮개만 보이고, 기울이면 입구가 드러난다
--   Light   EvoLamp_1, EvoLamp_2 … : 통로를 따라 놓은 램프(광원 포함). 번호 순서로 하나씩 켜진다
--           배치: 통로 바닥·벽을 바깥 벽과 같은 단색으로 → Unlit에서는 평평한 벽처럼 보인다
--   Shadow  이름 끝 _ShadowOnly : 안 보이는 다리·발판. 화면에는 안 그리고 그림자만 드리운다 (충돌은 그대로)
--           → 그림자 기능 전에는 그림자도 없어서 존재를 모른다. 해가 돌면서 그림자가 바닥에 다리를 그린다
--   Terrain _Flat / _Terrain 바닥 (jrpg_evo_terrain.lua). 지형이 아래에서 솟아오르고 평지가 사라진다
-- ============================================================================

local Evo  = require("jrpg_evolution")
local View = require("jrpg_evo_view")

local TurnOn = {}

-- ── 공통 도우미 ─────────────────────────────────────────────────────────

local function Lerp(a, b, t) return a + (b - a) * t end
local function Ease(a) return a < 0.5 and 2 * a * a or 1 - (-2 * a + 2) ^ 2 / 2 end

-- seconds 동안 매 프레임 fn(0~1). 넘기면 fn(1) 후 false
local function Animate(ctx, seconds, fn)
    local t = 0
    while t < seconds do
        fn(t / seconds)
        if not ctx.Frame() then fn(1) return false end
        t = t + GetDeltaTime()
    end
    fn(1)
    return true
end

local function Components(actor, pred)
    local out = {}
    for _, name in ipairs(actor:GetComponentNames()) do
        local c = actor:GetComponent(name)
        if c and pred(c) then table.insert(out, c) end
    end
    return out
end

local function IsDirectional(c) return c:IsLight() and c.ClassName == "UDirectionalLightComponent" end

-- 레벨의 해 (디렉셔널 라이트가 있는 액터)
local function SunActors()
    local out = {}
    for _, a in ipairs(GetAllActors()) do
        if #Components(a, IsDirectional) > 0 then table.insert(out, a) end
    end
    return out
end

-- EvoLamp_1, EvoLamp_2 … 번호 순
local function Lamps()
    local list = {}
    for _, a in ipairs(GetAllActors()) do
        local n = a.Name:match("^EvoLamp_(%d+)$")
        if n then table.insert(list, { N = tonumber(n), Actor = a }) end
    end
    table.sort(list, function(x, y) return x.N < y.N end)
    return list
end

local function Forward(rot)
    -- 이 엔진은 pitch +가 아래
    local p, y = math.rad(rot.pitch), math.rad(rot.yaw)
    return FVector(math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), -math.sin(p))
end

-- ── 3D: 탑뷰에서 기울며 다리·지붕 아래 통로가 드러난다 ──────────────────

TurnOn.ThreeDTime = 3.2

TurnOn["3D"] = function(ctx)
    local cam = ctx.Reveal(0)          -- 탑뷰(Mix 1) 상태라 화면은 아직 위에서 본 그대로
    if cam then
        local focus = GetActorByName("EvoReveal_3D_Focus")
        local point = focus and focus.Location or (cam.Location + Forward(cam.Rotation) * 10)
        View.SetFocus(point, nil, View.DefaultWidth)   -- yaw nil = 카메라 방향이 화면 위쪽
    end
    ctx.Apply()                                       -- 3D 얻음 (기본 2초 전환이 시작된다)
    View.BlendTo(0, TurnOn.ThreeDTime)                -- 더 천천히: 덮개 → 입구가 드러나는 시간을 준다
    ctx.Wait(TurnOn.ThreeDTime + 0.5)
end

-- ── 빛: 암전 → Lit + 해가 서서히 → 통로 램프가 하나씩 ────────────────────

TurnOn.LightRampTime = 1.6
TurnOn.LampInterval  = 0.25

TurnOn["Light"] = function(ctx)
    ctx.Reveal(0)
    StartCameraFade(0.0, 1.0, 0.4, 0, 0, 0, true)     -- 암전 (유지)
    if not ctx.Wait(0.5) then return end

    -- 모든 광원 밝기를 기억하고 0으로
    local lights = {}
    for _, a in ipairs(GetAllActors()) do
        for _, c in ipairs(Components(a, function(c) return c:IsLight() end)) do
            table.insert(lights, { Comp = c, Orig = c.Intensity, Actor = a })
            c.Intensity = 0
        end
    end
    ctx.Apply()                                       -- Unlit → Lit
    StartCameraFade(1.0, 0.0, 0.3, 0, 0, 0, false)

    local lamps = Lamps()
    local lampOf = {}                                  -- 액터 → 몇 번째 램프인지
    for i, l in ipairs(lamps) do lampOf[l.Actor.Name] = i end
    local total = math.max(TurnOn.LightRampTime, #lamps * TurnOn.LampInterval + 0.4)

    Animate(ctx, total, function(a)
        local t = a * total
        for _, l in ipairs(lights) do
            local idx = lampOf[l.Actor.Name]
            local k
            if idx then
                k = (t >= (idx - 1) * TurnOn.LampInterval) and 1 or 0   -- 램프: 차례로 탁
            else
                k = Ease(math.min(t / TurnOn.LightRampTime, 1))       -- 해·그 밖: 서서히
            end
            l.Comp.Intensity = l.Orig * k
        end
    end)
    ctx.Wait(0.6)
end

-- ── 그림자: 해가 돌며 안 보이는 다리의 그림자가 바닥에 나타난다 ──────────

TurnOn.ShadowSweepTime = 2.6
TurnOn.ShadowSweepYaw  = 70      -- 해가 이만큼 돌아서 원래 각도에 도착한다

TurnOn["Shadow"] = function(ctx)
    ctx.Reveal(0)
    local suns = {}
    for _, a in ipairs(SunActors()) do
        local r = a.Rotation
        table.insert(suns, { Actor = a, Pitch = r.pitch, Yaw = r.yaw, Roll = r.roll })
    end
    local function SetSun(a)
        for _, s in ipairs(suns) do
            s.Actor.Rotation = FRotator(s.Pitch, s.Yaw - TurnOn.ShadowSweepYaw * (1 - a), s.Roll)
        end
    end
    SetSun(0)
    ctx.Flash(0.5, 0.5)
    ctx.Apply()                                       -- 그림자 켜짐
    Animate(ctx, TurnOn.ShadowSweepTime, function(a) SetSun(Ease(a)) end)
    ctx.Wait(0.6)
end

-- ── 지형: 바닥이 아래에서 솟아오른다 ────────────────────────────────────

TurnOn.RiseTime  = 2.6
TurnOn.RiseDepth = 9.0          -- m. 지형이 이만큼 아래에서 올라온다

TurnOn["Terrain"] = function(ctx)
    ctx.Reveal(0)
    local terrains, flats = {}, {}
    for _, a in ipairs(GetAllActors()) do
        if a.Name:sub(-8) == "_Terrain" then
            table.insert(terrains, { Actor = a, Home = a.Location, Comps = Components(a, function(c) return c:IsPrimitive() end) })
        elseif a.Name:sub(-5) == "_Flat" then
            table.insert(flats, Components(a, function(c) return c:IsPrimitive() end))
        end
    end
    -- 지형을 아래로 내려 두고 보이게만 한다 (평지는 충돌 그대로 → 캐릭터가 안 떨어진다)
    for _, t in ipairs(terrains) do
        t.Actor.Location = FVector(t.Home.x, t.Home.y, t.Home.z - TurnOn.RiseDepth)
        for _, c in ipairs(t.Comps) do c.Visible = true end
    end
    StartCameraShake(0.8)
    local flatHidden = false
    Animate(ctx, TurnOn.RiseTime, function(a)
        local k = Ease(a)
        for _, t in ipairs(terrains) do
            t.Actor.Location = FVector(t.Home.x, t.Home.y, t.Home.z - TurnOn.RiseDepth * (1 - k))
        end
        if not flatHidden and k > 0.75 then        -- 지형이 평지를 뚫고 올라올 즈음 평지를 지운다
            flatHidden = true
            for _, comps in ipairs(flats) do for _, c in ipairs(comps) do c.Visible = false end end
            StartCameraShake(0.5)
        end
    end)
    for _, t in ipairs(terrains) do t.Actor.Location = t.Home end
    ctx.Apply()                                       -- 보이기·충돌을 최종 상태로 (jrpg_evo_terrain)
    ctx.Wait(0.6)
end

return TurnOn
