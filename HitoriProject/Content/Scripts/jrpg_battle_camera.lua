-- ============================================================================
-- jrpg_battle_camera.lua — 전투 카메라 (담당: B, 기획 5.11 / B 계획 10~14번)
-- ============================================================================
-- 좌표를 박지 않는다. 전투에 들어갈 때 아군·적 액터 위치로 "전투 틀"을 만들고, 모든 샷을 그 틀 기준으로 계산한다.
--   틀: 원점 = 아군 중심(발 높이), 앞 = 아군 중심 → 적 중심, 오른쪽 = 앞에서 90도 오른쪽, 위 = +Z
--   → 스테이지마다 전투 무대가 어디 있든, 어느 방향을 보든 같은 구도가 나온다.
--
-- 단계별 (Evo 기준)
--   2D (3D 기능 전): 직교 탑뷰. 전장 전체가 화면에 들어오고 화면 위쪽 = 적, 아래쪽 = 아군 (jrpg_evo_view.lua 탑뷰 초점)
--   3D 이후        : 원근. 아군 뒤쪽 비스듬한 위에서 적을 본다 (프로토타입 구도를 틀 기준으로 옮긴 것)
--   3D 전환 직후 첫 전투: 탑뷰에서 아군 뒤쪽으로 내려온다 (돌리 줌). Enter가 true를 돌려주면 높이 축 안내를 띄운다
--
--   BattleCam.Enter{ Camera = 카메라 액터, Allies = {액터…}, Enemies = {액터…} }  → 첫 3D 전투면 true
--   BattleCam.Intro(t)               인트로 이동 (t 0~1, 전투 시작 연출 동안 매 프레임)
--   BattleCam.Shot(name, actor?)     정해진 샷으로 바로 자른다. 이름은 아래 Shots 표.
--                                    "Choice"는 actor(지금 턴인 아군) 쪽으로 살짝 치우친다
--   BattleCam.FocusOn(actor)         적 공격 중: 공격받는 캐릭터 쪽으로 살짝 다가간다 (부드럽게)
--   BattleCam.CloseUp(a, b, seconds) 판정 성공 확대: a·b 사이로 확대했다가 seconds 뒤 원래 샷으로 (D가 판정 이벤트에서 부른다)
--   BattleCam.Exit()                 전투가 끝날 때. 탑뷰 초점을 플레이어로 돌린다
-- ============================================================================

local Evo  = require("jrpg_evolution")
local View = require("jrpg_evo_view")

local BattleCam = {}

BattleCam.FirstKey        = "Evo.First3DBattleDone"  -- GameInstance 값: 첫 3D 전투를 봤는가 (0/1)
BattleCam.FirstBlendTime  = 3.0     -- 첫 3D 전투: 탑뷰 → 아군 뒤 (초)
BattleCam.FocusTime       = 0.5     -- FocusOn 이동 시간
BattleCam.TopMargin       = 4.0     -- 2D 탑뷰: 전장 바깥 여유 (m, 양쪽 합). 회피 격자 좌우 1m씩 포함
BattleCam.TopMinWidth     = 10.0
BattleCam.ScreenAspect    = 16 / 9

-- 샷: 카메라 위치 = 아군 중심 + 앞·오른쪽·위 (m), 바라보는 곳 = 적 중심 + 위 LookUp (m)
-- 프로토타입 고정 좌표를 그 전투 틀 기준으로 옮긴 값이다.
BattleCam.Shots = {
    IntroStart = { Fwd = -7.25, Right =  2.35, Up = 2.60, LookUp = 0.85 },
    Default    = { Fwd = -5.90, Right =  2.20, Up = 2.30, LookUp = 0.72 },
    Choice     = { Fwd = -5.60, Right =  2.20, Up = 2.25, LookUp = 0.72 },  -- + 지금 턴인 아군 쪽 치우침
    Attack     = { Fwd = -3.00, Right = -1.25, Up = 2.05, LookUp = 1.35 },  -- 아군 공격·스킬
    Rapid      = { Fwd = -2.80, Right =  1.90, Up = 2.05, LookUp = 1.35 },  -- 연속 사격
    Cast       = { Fwd = -4.05, Right =  0.55, Up = 2.00, LookUp = 1.35 },  -- 주문 영창 (QTE)
    Summon     = { Fwd = -3.45, Right = -0.65, Up = 2.00, LookUp = 1.25 },  -- 소환수 공격
    EnemyTurn  = { Fwd = -4.60, Right =  1.15, Up = 2.30, LookUp = 1.30 },  -- 적 공격 준비 (전체 공격 포함)
    EnemyRoar  = { Fwd = -1.35, Right =  0.95, Up = 1.55, LookUp = 1.95 },  -- 보스 2페이즈 각성 (낮게 올려다봄)
}
BattleCam.ChoiceLean = 0.2   -- Choice: 지금 턴인 아군의 좌우 위치 × 이 값만큼 카메라를 옆으로

local Frame = nil     -- { Camera, Origin, Enemy, F, R, Yaw, Center, Width }
local MoveToken = 0
local LastPos, LastLook = nil, nil

local function V(x, y, z) return FVector(x, y, z) end

local function Average(actors)
    local x, y, z, n = 0, 0, 0, 0
    for _, a in ipairs(actors or {}) do
        if a and a:IsValid() then
            local p = a.Location
            x, y, z, n = x + p.x, y + p.y, z + p.z, n + 1
        end
    end
    if n == 0 then return nil end
    return V(x / n, y / n, z / n)
end

-- 틀 좌표 (앞, 오른쪽, 위) → 월드
local function ToWorld(base, fwd, right, up)
    local F, R = Frame.F, Frame.R
    return V(base.x + F.x * fwd + R.x * right,
             base.y + F.y * fwd + R.y * right,
             base.z + up)
end

-- 월드 → 틀 좌표 (앞, 오른쪽)
local function ToFrame(p)
    local dx, dy = p.x - Frame.Origin.x, p.y - Frame.Origin.y
    return dx * Frame.F.x + dy * Frame.F.y, dx * Frame.R.x + dy * Frame.R.y
end

local function Lerp(a, b, t)
    return V(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
end

local function Aim(pos, look)
    local cam = Frame and Frame.Camera
    if not (cam and cam:IsValid()) then return end
    cam.Location = pos
    local dir = look - pos
    if dir:Length() > 0.001 then
        local rot = FRotator(0, 0, 0)
        rot:LookDirection(dir:Normalize())
        cam.Rotation = rot
    end
    LastPos, LastLook = pos, look
end

local function ShotPose(shot)
    return ToWorld(Frame.Origin, shot.Fwd, shot.Right, shot.Up),
           V(Frame.Enemy.x, Frame.Enemy.y, Frame.Enemy.z + shot.LookUp)
end

local function EaseInOut(a) return a < 0.5 and 2 * a * a or 1 - (-2 * a + 2) ^ 2 / 2 end

-- 지금 위치에서 pos/look까지 seconds 동안 부드럽게
local function MoveTo(pos, look, seconds)
    MoveToken = MoveToken + 1
    local my = MoveToken
    if not (LastPos and seconds and seconds > 0) then Aim(pos, look) return end
    local fromPos, fromLook = LastPos, LastLook
    StartCoroutine(function()
        local t = 0
        while MoveToken == my do
            t = t + GetDeltaTime()
            local a = EaseInOut(math.min(t / seconds, 1))
            Aim(Lerp(fromPos, pos, a), Lerp(fromLook, look, a))
            if a >= 1 then return end
            wait_frame()
        end
    end)
end

local function Cut(pos, look)
    MoveToken = MoveToken + 1   -- 진행 중인 이동을 멈춘다
    Aim(pos, look)
end

-- 2D 탑뷰: 전장 전체가 들어가는 폭과 가운데
local function FitTopDown(allies, enemies)
    local minF, maxF, maxR = 0, 0, 0
    local function Add(list)
        for _, a in ipairs(list or {}) do
            if a and a:IsValid() then
                local f, r = ToFrame(a.Location)
                minF, maxF = math.min(minF, f), math.max(maxF, f)
                maxR = math.max(maxR, math.abs(r))
            end
        end
    end
    Add(allies); Add(enemies)
    local lateral = maxR * 2 + BattleCam.TopMargin
    local depth = (maxF - minF) + BattleCam.TopMargin
    Frame.Width = math.max(BattleCam.TopMinWidth, lateral, depth * BattleCam.ScreenAspect)
    Frame.Center = ToWorld(Frame.Origin, (minF + maxF) * 0.5, 0, 0)
end

function BattleCam.Enter(opts)
    local allyPos = Average(opts.Allies)
    local enemyPos = Average(opts.Enemies)
    if not (allyPos and enemyPos) then
        print("[BattleCam] Enter: 아군 또는 적 액터가 없다")
        return false
    end
    if not (opts.Camera and opts.Camera:IsValid()) then
        print("[BattleCam] Enter: 카메라 액터가 없다 (3D 샷은 움직이지 않음)")
    end
    local dx, dy = enemyPos.x - allyPos.x, enemyPos.y - allyPos.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then dx, dy, len = 1, 0, 1 end
    local F = V(dx / len, dy / len, 0)
    Frame = {
        Camera = opts.Camera,
        Origin = allyPos,
        Enemy = enemyPos,
        F = F,
        R = V(-F.y, F.x, 0),                     -- 앞(X)에서 오른쪽(Y)으로 90도
        Yaw = math.deg(math.atan(dy, dx)),
    }
    FitTopDown(opts.Allies, opts.Enemies)
    LastPos, LastLook = nil, nil

    -- 2D든 3D든 탑뷰 초점은 전장으로 (3D에서는 Mix가 0이라 쓰이지 않지만, 진화 전환 중에도 맞게)
    View.SetFocus(Frame.Center, Frame.Yaw, Frame.Width)
    BattleCam.Intro(0)

    local first = Evo.Has("3D") and GetGameValue(BattleCam.FirstKey, 0) < 1
    if first then
        SetGameValue(BattleCam.FirstKey, 1)
        SetTopDownView({ Mix = 1 })
        View.BlendTo(0, BattleCam.FirstBlendTime)
    end
    return first
end

function BattleCam.Intro(t)
    if not Frame then return end
    local s = BattleCam.Shots
    local p0, l0 = ShotPose(s.IntroStart)
    local p1, l1 = ShotPose(s.Default)
    Cut(Lerp(p0, p1, t), Lerp(l0, l1, t))
end

function BattleCam.Shot(name, actor)
    if not Frame then return end
    local shot = BattleCam.Shots[name]
    if not shot then error("BattleCam.Shot: unknown shot '" .. tostring(name) .. "'", 2) end
    local pos, look = ShotPose(shot)
    if name == "Choice" and actor and actor:IsValid() then
        local _, r = ToFrame(actor.Location)
        pos = ToWorld(pos, 0, r * BattleCam.ChoiceLean, 0)
    end
    Cut(pos, look)
end

function BattleCam.FocusOn(actor)
    if not Frame then return end
    if not (actor and actor:IsValid()) then BattleCam.Shot("EnemyTurn") return end
    local basePos, baseLook = ShotPose(BattleCam.Shots.EnemyTurn)
    local p = actor.Location
    local f, r = ToFrame(p)
    -- 카메라는 맞는 캐릭터 쪽으로 옆 35%·앞 1m, 시선은 캐릭터 가슴과 적 사이 (적 쪽 35%)
    local pos = ToWorld(basePos, 1.0, (r - BattleCam.Shots.EnemyTurn.Right) * 0.35, -0.1)
    local look = Lerp(V(p.x, p.y, p.z + 1.15), baseLook, 0.35)
    MoveTo(pos, look, BattleCam.FocusTime)
end

function BattleCam.CloseUp(a, b, seconds)
    if not Frame then return end
    seconds = seconds or 0.6
    local pa = (a and a:IsValid()) and a.Location or Frame.Origin
    local pb = (b and b:IsValid()) and b.Location or Frame.Enemy
    local mid = Lerp(pa, pb, 0.5)
    local restorePos, restoreLook = LastPos, LastLook

    if not Evo.Has("3D") then
        -- 2D: 탑뷰 폭을 줄여 두 캐릭터 사이로 확대
        local dx, dy = pb.x - pa.x, pb.y - pa.y
        View.SetFocus(mid, Frame.Yaw, math.max(5.0, math.sqrt(dx * dx + dy * dy) + 3.0))
    else
        -- 두 캐릭터를 옆에서 본다: 사이 거리에 비례해 옆으로 물러나 둘 다 화면에 들어오게
        local dx, dy = pb.x - pa.x, pb.y - pa.y
        local side = math.max(2.5, math.sqrt(dx * dx + dy * dy) * 0.6)
        local pos = ToWorld(mid, -side * 0.35, side, 1.4)
        Cut(pos, V(mid.x, mid.y, mid.z + 0.9))
    end

    local my = MoveToken
    StartCoroutine(function()
        local t = 0
        while t < seconds do
            t = t + GetDeltaTime()
            wait_frame()
        end
        if not Frame then return end
        View.SetFocus(Frame.Center, Frame.Yaw, Frame.Width)
        -- 그 사이 다른 샷으로 바뀌지 않았으면 원래 샷으로
        if MoveToken == my and restorePos then Cut(restorePos, restoreLook) end
    end)
end

function BattleCam.Exit()
    MoveToken = MoveToken + 1
    Frame = nil
    View.SetFocus(nil, nil, View.DefaultWidth)
end

function BattleCam.GetFrame() return Frame end

return BattleCam
