-- ============================================================================
-- jrpg_evo_path.lua — 새로 열린 길 카메라 (담당: B, 기획 12장 7번 / B 계획 17번)
-- ============================================================================
-- 진화 연출이 끝나고 필드로 돌아오면, 카메라가 그 기능으로 열린 길을 차례로 비추고 플레이어에게 돌아온다.
--
-- 씬 배치 (C):
--   EvoPath_<기능 Id>            비출 곳 (빈 액터나 길 자체). 예: EvoPath_3D, EvoPath_Light
--   EvoPath_<기능 Id>_1, _2 …    여러 곳이면 번호 순서대로 비춘다
--   EvoPathCam_<기능 Id>         (선택) 그 기능 전용으로 놓은 카메라. 있으면 첫 곳은 그 카메라 그대로
--   EvoPathCam                   (3D 이후 필요) 자동 위치로 움직일 카메라(ACameraActor) 한 대. 씬에 하나만 두면 된다
--   2D 단계(3D 전)는 카메라 없이 탑뷰 가운데만 옮긴다.
--
--   Path.Show(featureId, done)   비출 곳이 없으면 바로 done(). 보는 동안 필드 입력은 잠긴다. Tab으로 넘긴다
--   Path.Has(featureId)
-- ============================================================================

local Evo  = require("jrpg_evolution")
local View = require("jrpg_evo_view")

local Path = {}

Path.MoveTime  = 1.2     -- 한 곳으로 날아가는 시간 (초)
Path.HoldTime  = 1.4     -- 한 곳에 머무는 시간
Path.BackTime  = 0.9     -- 플레이어에게 돌아오는 시간
Path.Back      = 7.0     -- 자동 카메라: 비출 곳에서 플레이어 쪽으로 물러나는 거리 (m)
Path.Up        = 4.5     -- 자동 카메라 높이 (m)
Path.LookUp    = 0.8     -- 비출 곳의 이 높이를 본다
Path.Width2D   = 12.0    -- 2D 탑뷰 폭
Path.SkipKey   = "Tab"

local function V(x, y, z) return FVector(x, y, z) end
local function Lerp(a, b, t) return V(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t) end
local function EaseInOut(a) return a < 0.5 and 2 * a * a or 1 - (-2 * a + 2) ^ 2 / 2 end

local function Forward(rot)   -- 이 엔진은 pitch +가 아래
    local p, y = math.rad(rot.pitch), math.rad(rot.yaw)
    return V(math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), -math.sin(p))
end

local function Targets(featureId)
    local prefix = "EvoPath_" .. featureId
    local list = {}
    for _, a in ipairs(GetAllActors()) do
        local name = a.Name
        if name == prefix then
            list[#list + 1] = { a = a, n = 0 }
        elseif name:sub(1, #prefix + 1) == prefix .. "_" then
            local n = tonumber(name:sub(#prefix + 2))
            if n then list[#list + 1] = { a = a, n = n } end
        end
    end
    table.sort(list, function(x, y) return x.n < y.n end)
    local out = {}
    for i, t in ipairs(list) do out[i] = t.a end
    return out
end

function Path.Has(featureId)
    return #Targets(featureId) > 0
end

-- 필드 입력 잠금 (A의 S.InputLock). 매 프레임 조금씩 다시 건다
local function HoldInput()
    local ok, S = pcall(require, "jrpg_session")
    if ok and type(S) == "table" then S.InputLock = math.max(S.InputLock or 0, 0.2) end
end

local function Aim(cam, pos, look)
    cam.Location = pos
    local dir = look - pos
    if dir:Length() > 0.001 then
        local rot = FRotator(0, 0, 0)
        rot:LookDirection(dir:Normalize())
        cam.Rotation = rot
    end
end

-- 자동 카메라 자리: 플레이어 → 비출 곳 방향으로, 비출 곳 앞 Back m·위 Up m에서 내려다본다
local function AutoPose(target, from)
    local p = target.Location
    local dx, dy = p.x - from.x, p.y - from.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then dx, dy, len = 1, 0, 1 end
    local back = math.min(Path.Back, math.max(3.0, len * 0.8))
    local pos = V(p.x - dx / len * back, p.y - dy / len * back, p.z + Path.Up)
    return pos, V(p.x, p.y, p.z + Path.LookUp)
end

function Path.Show(featureId, done)
    done = done or function() end
    local targets = Targets(featureId)
    if #targets == 0 then
        print("[EvoPath] " .. tostring(featureId) .. ": 비출 곳 없음 (EvoPath_" .. tostring(featureId) .. ")")
        done()
        return
    end

    local pawn = GetPlayerPawn()
    local startPos = pawn and pawn.Location or targets[1].Location
    local is3D = Evo.Has("3D")
    local fixedCam = GetActorByName("EvoPathCam_" .. featureId)
    local autoCam = GetActorByName("EvoPathCam")
    if is3D and not (fixedCam or autoCam) then
        print("[EvoPath] 3D 이후에는 카메라가 필요하다 (EvoPathCam 또는 EvoPathCam_" .. featureId .. ")")
        done()
        return
    end

    StartCoroutine(function()
        local skipped = false
        local prevKey = true
        local function Frame()
            HoldInput()
            local down = IsInputKeyDown(Path.SkipKey)
            if down and not prevKey then skipped = true end
            prevKey = down
            wait_frame()
            return not skipped
        end
        local function Wait(s)
            local t = 0
            while t < s do
                if not Frame() then return false end
                t = t + GetDeltaTime()
            end
            return true
        end
        -- fn(a) 를 seconds 동안 0→1로
        local function Animate(seconds, fn)
            local t = 0
            while true do
                local a = EaseInOut(math.min(t / seconds, 1))
                fn(a)
                if a >= 1 then return true end
                if not Frame() then fn(1) return false end
                t = t + GetDeltaTime()
            end
        end

        print(string.format("[EvoPath] %s: %d곳", featureId, #targets))
        if is3D then
            -- 첫 곳: 고정 카메라가 있으면 그것, 없으면 자동 카메라를 그 자리에 두고 블렌드로 날아간다
            local cam, pos, look
            if fixedCam then
                cam = fixedCam
            else
                cam = autoCam
                pos, look = AutoPose(targets[1], startPos)
                Aim(cam, pos, look)
            end
            SetViewTargetWithBlend(cam, Path.MoveTime, "EaseInOut", 2.0)
            local ok = Wait(Path.MoveTime) and Wait(Path.HoldTime)
            -- 다음 곳들: 자동 카메라로 이어서 옮긴다
            if ok and #targets > 1 and autoCam then
                if cam ~= autoCam then   -- 고정 카메라 자리에서 자동 카메라로 이어 받는다
                    pos = cam.Location
                    look = pos + Forward(cam.Rotation) * 5.0
                    Aim(autoCam, pos, look)
                    SetViewTargetWithBlend(autoCam, 0, "EaseInOut", 2.0)
                end
                for i = 2, #targets do
                    local fromPos, fromLook = pos, look
                    local toPos, toLook = AutoPose(targets[i], targets[i - 1].Location)
                    if not Animate(Path.MoveTime, function(a)
                        Aim(autoCam, Lerp(fromPos, toPos, a), Lerp(fromLook, toLook, a))
                    end) then break end
                    pos, look = toPos, toLook
                    if not Wait(Path.HoldTime) then break end
                end
            end
            if pawn then SetViewTargetWithBlend(pawn, skipped and 0.3 or Path.BackTime, "EaseInOut", 2.0) end
            if not skipped then Wait(Path.BackTime) end
        else
            -- 2D: 탑뷰 가운데를 비출 곳으로 옮긴다
            local from = startPos
            for i = 1, #targets do
                local to = targets[i].Location
                if not Animate(Path.MoveTime, function(a) View.SetFocus(Lerp(from, to, a), nil, Path.Width2D) end) then break end
                from = to
                if not Wait(Path.HoldTime) then break end
            end
            local back = pawn and pawn.Location or startPos
            if not skipped then
                Animate(Path.BackTime, function(a) View.SetFocus(Lerp(from, back, a), nil, Path.Width2D) end)
            end
            View.SetFocus(nil, nil, View.DefaultWidth)
        end
        if skipped then print("[EvoPath] skipped") end
        done()
    end)
end

return Path
