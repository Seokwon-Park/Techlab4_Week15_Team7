-- ============================================================================
-- jrpg_evo_view.lua — 진화 2단계 "3D" 토글: 직교 탑뷰 ↔ 원근 (담당: B)
-- ============================================================================
-- 3D 기능 전에는 어떤 카메라로 보든 최종 화면이 위에서 내려다보는 직교 탑뷰가 된다 (엔진 APlayerCameraManager::TopDownView).
-- 3D를 얻으면 돌리 줌으로 원래 카메라(필드 카메라, 전투 카메라)로 이어진다.
--
--   View.InitScene()                 씬 시작 때 한 번 (디렉터가 부른다). 지금 단계로 바로 맞추고, 단계가 바뀌면 전환
--   View.SetFocus(focus, yaw, width) 화면 가운데·위쪽 방향·폭. focus = 액터 / FVector / nil(플레이어 폰)
--                                    yaw = 화면 위쪽이 가리킬 방향(도), nil이면 원래 카메라 방향
--                                    예) 전투: View.SetFocus(전장 중심, 아군→적 yaw, 전장 폭)  (B 계획 10번)
--   View.BlendTo(mix, seconds)       직접 섞기. 1 = 탑뷰, 0 = 원래 카메라. 진화 연출이 시간을 바꿔 부른다
--   View.TransitionTime              단계가 바뀔 때 기본 전환 시간 (초)
--
-- 엔진 함수: SetTopDownView{ Mix, Focus, Yaw, Width, Height, MinFOV }, GetTopDownMix()
-- 2D 단계의 W/S(점프·숙이기) 막기는 A가 Evo.Has("3D")로 처리한다.
-- 3D 전에는 높이 안개(ExponentialHeightFog)도 끈다 (탑뷰가 멀리서 보므로 화면이 뿌옇게 덮인다).
-- ============================================================================

local Evo = require("jrpg_evolution")

local View = {}

View.TransitionTime = 2.0
View.DefaultWidth = 16.0

local Token = 0

local function EaseInOut(a) return a < 0.5 and 2 * a * a or 1 - (-2 * a + 2) ^ 2 / 2 end

function View.TargetMix()
    return Evo.Has("3D") and 0 or 1
end

function View.BlendTo(target, seconds, onDone)
    Token = Token + 1
    local my = Token
    local from = GetTopDownMix()
    seconds = seconds or View.TransitionTime
    if seconds <= 0 or from == target then
        SetTopDownView({ Mix = target })
        if onDone then onDone() end
        return
    end
    StartCoroutine(function()
        local t = 0
        while Token == my do
            t = t + GetDeltaTime()
            local a = math.min(t / seconds, 1)
            SetTopDownView({ Mix = from + (target - from) * EaseInOut(a) })
            if a >= 1 then
                if onDone then onDone() end
                return
            end
            wait_frame()
        end
    end)
end

function View.SetFocus(focus, yaw, width)
    SetTopDownView({
        Focus = focus or false,
        Yaw = yaw or false,
        Width = width or View.DefaultWidth,
    })
end

-- 2D 탑뷰는 아주 멀리서 좁은 화각으로 보므로 높이 안개가 화면 전체를 뿌옇게 덮는다 → 3D 전에는 안개를 끈다
local function ApplyFog()
    local on = Evo.Has("3D")
    for _, actor in ipairs(GetAllActors()) do
        for _, name in ipairs(actor:GetComponentNames()) do
            local comp = actor:GetComponent(name)
            if comp and comp.ClassName == "UExponentialHeightFogComponent" and comp.Visible ~= on then
                comp.Visible = on
            end
        end
    end
end

function View.InitScene()
    SetTopDownView({ Mix = View.TargetMix() })
    pcall(ApplyFog)
    Evo.AddApplier(function()
        local target = View.TargetMix()
        if GetTopDownMix() ~= target then View.BlendTo(target, View.TransitionTime) end
        pcall(ApplyFog)
    end)
end

return View
