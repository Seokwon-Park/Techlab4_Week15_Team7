-- ============================================================================
-- jrpg_evo_cutscene.lua — 진화 연출 공통 틀 (담당: B, 기획 12장 / B 계획 15번)
-- ============================================================================
-- 보스를 이겼을 때 한 번 부른다. 순서 (기획 12장):
--   1 슬로모 → 2 화면 정지(번쩍) → 3 "OO 기능 획득" 문구 → 4 기능 켜짐 연출 → 5 결과창 → 6 필드 복귀 → 7 새로 열린 길 카메라
--   3번 문구부터 4번 켜짐까지 3~5초. Tab으로 1~4를 넘긴다 (바로 켜진 상태로).
--
--   EvoCut.Play{
--       Feature  = "Light",                 -- 얻을 기능 Id. 없으면 다음 단계 기능
--       OnResult = function(done) … end,    -- 5 결과창 (A·D). 다 보면 done()을 부른다. 없으면 건너뜀
--       OnField  = function() … end,        -- 6 필드 복귀 (A·C). 없으면 건너뜀
--       OnPath   = function(done) … end,    -- 7 새로 열린 길 카메라 (계획 17번). 없으면 EvoPath_<Id>를 비춤(jrpg_evo_path), false면 건너뜀
--       OnDone   = function() … end,        -- 다 끝났을 때
--   }
--   EvoCut.IsPlaying()
--   EvoCut.TurnOn[기능 Id] = function(ctx) … end   -- 기능별 켜짐 연출 (계획 16번). ctx.Apply()로 기능을 켠다.
--                                                   -- 함수가 끝날 때까지 기다린다 (ctx.Wait(초) 사용). 없으면 공통 연출(번쩍 + 전환)
--   EvoCut.ShowText(title, sub, stage) / EvoCut.HideText()  -- 문구 표시. D의 진화 배너(JRPG_Notice)가 있으면 그것, 없으면 EvoUnlock.widget
--
-- 시간은 실제 시간(GetDeltaTime)으로 잰다. 슬로모·정지는 엔진 히트스톱(StartHitStop: 실제 시간 동안 월드 시간 배율)을 쓴다.
-- ============================================================================

local Evo  = require("jrpg_evolution")
local View = require("jrpg_evo_view")

local EvoCut = {}

EvoCut.SlowDilation  = 0.2    -- 1 슬로모 배율
EvoCut.SlowTime      = 1.0    -- 1 슬로모 길이 (실제 초)
EvoCut.FreezeTime    = 0.6    -- 2 화면 정지 길이
EvoCut.TextLeadTime  = 1.3    -- 3 문구만 보이는 시간 (그 뒤 켜짐 연출 시작)
EvoCut.TurnOnTime    = 2.2    -- 4 공통 켜짐 연출 길이 (문구~켜짐 합계 3.5초)
EvoCut.TextHoldTime  = 0.8    -- 4 켜진 뒤 문구가 더 남는 시간
EvoCut.WidgetPath    = "Content/UI/Evo/EvoUnlock.widget"
EvoCut.SkipKey       = "Tab"

EvoCut.TurnOn = require("jrpg_evo_turnon")   -- [기능 Id] = function(ctx) (3D·빛·그림자·지형 전용)
EvoCut.Path   = require("jrpg_evo_path")     -- 7 새로 열린 길 카메라

local Playing = false
local Widget = nil

-- ── 문구 (D가 덮어써도 된다) ────────────────────────────────────────────

-- D의 진화 배너(JRPG_Notice, Text.EVOLUTION_NOTICES)가 떠 있으면 그것을 쓴다.
-- jrpg_present도 단계가 바뀔 때 같은 배너를 띄우므로, 같은 배너를 다시 채울 뿐 두 개가 겹치지 않는다.
local UsingNotice = false

local function DUI()
    local ok, UI = pcall(require, "jrpg_ui")
    if ok and type(UI) == "table" and UI.W and UI.W.Notice and UI.W.Notice:IsValid() then return UI end
    return nil
end

function EvoCut.ShowText(title, sub, stage)
    local UI = stage and DUI()
    if UI and UI.ShowEvolutionNotice(stage, 30.0) then   -- 끝날 때 HideText로 내린다
        UsingNotice = true
        return
    end
    if not (Widget and Widget:IsValid()) then
        local ok, w = pcall(CreateWidget, EvoCut.WidgetPath)
        Widget = ok and w or nil
    end
    if not Widget then print("[EvoCut] " .. title .. "  " .. (sub or "")) return end
    local t, s = Widget:Find("UnlockText"), Widget:Find("UnlockSub")
    if t then t:SetText(title) end
    if s then s:SetText(sub or "") end
    Widget:AddToViewport(50)
    Widget.Visible = true
    Widget.Opacity = 1
end

function EvoCut.HideText()
    if UsingNotice then
        local UI = DUI()
        if UI then UI.HideNoticeBanner() end
        UsingNotice = false
    end
    if Widget and Widget:IsValid() then
        Widget.Visible = false
        Widget:RemoveFromViewport()
    end
end

-- ── 내부 ────────────────────────────────────────────────────────────────

-- 월드 시간 배율을 실제 seconds초 동안. 1이면 바로 보통 속도로 (남은 히트스톱 시간은 배율 1로 흘러감)
local function TimeScale(dilation, seconds)
    StartHitStop(seconds or 0, dilation)
end

local function Flash(alpha, seconds)
    -- 하얗게 번쩍했다가 걷힌다 (from alpha → 0)
    StartCameraFade(alpha, 0.0, seconds, 1.0, 1.0, 1.0, false)
end

local function FeatureInfo(id)
    for i, f in ipairs(Evo.Features) do
        if f.Id == id then return i, f end
    end
    error("EvoCut: unknown feature '" .. tostring(id) .. "'", 3)
end

function EvoCut.IsPlaying() return Playing end

function EvoCut.Play(opts)
    opts = opts or {}
    if Playing then print("[EvoCut] already playing") return end
    local stage, feature
    if opts.Feature then
        stage, feature = FeatureInfo(opts.Feature)
    else
        stage = Evo.GetStage() + 1
        feature = Evo.Feature(stage)
        if not feature then print("[EvoCut] 이미 모든 기능을 얻었다") return end
    end
    Playing = true

    local skipped = false
    local prevKey = true            -- 시작 프레임에 이미 눌려 있던 Tab은 무시
    local function CheckSkip()
        local down = IsInputKeyDown(EvoCut.SkipKey)
        if down and not prevKey then skipped = true end
        prevKey = down
        return skipped
    end
    -- 실제 시간으로 기다린다. 넘기기를 누르면 바로 false
    local function Wait(seconds)
        local t = 0
        while t < seconds do
            if CheckSkip() then return false end
            wait_frame()
            t = t + GetDeltaTime()
        end
        return not CheckSkip()
    end
    local function Frame()
        wait_frame()
        return not CheckSkip()
    end
    local revealed = false
    local function Reveal(blend)
        local cam = GetActorByName("EvoReveal_" .. feature.Id)
        if not cam then return nil end
        revealed = true
        SetViewTargetWithBlend(cam, blend or 0, "EaseInOut", 2.0)
        return cam
    end
    local applied = false
    local function Apply()
        if applied then return end
        applied = true
        Evo.SetStage(stage)
    end
    local function WaitUntilDone(fn)
        if not fn then return end
        local done = false
        fn(function() done = true end)
        while not done do wait_frame() end
    end

    StartCoroutine(function()
        print(string.format("[EvoCut] start: %s (stage %d)", feature.Name, stage))
        -- 1~4 (Tab으로 넘길 수 있음)
        repeat
            TimeScale(EvoCut.SlowDilation, EvoCut.SlowTime)            -- 1 슬로모
            if not Wait(EvoCut.SlowTime) then break end
            TimeScale(0.0001, EvoCut.FreezeTime)                       -- 2 정지 + 번쩍
            Flash(0.5, EvoCut.FreezeTime)
            if not Wait(EvoCut.FreezeTime) then break end
            TimeScale(1.0)
            EvoCut.ShowText(feature.Name .. " 기능 획득!", "세계가 한 단계 진화했다", stage)  -- 3 문구 (D 배너가 있으면 그것)
            if not Wait(EvoCut.TextLeadTime) then break end
            local custom = EvoCut.TurnOn[feature.Id]                   -- 4 켜짐
            if custom then
                local ok, err = pcall(custom, { Apply = Apply, Wait = Wait, Frame = Frame, Reveal = Reveal, Flash = Flash, Feature = feature, Stage = stage })
                if not ok then print("[EvoCut] TurnOn error: " .. tostring(err)) end
                if skipped then break end
            else
                Flash(1.0, 0.7)
                Apply()
                if not Wait(EvoCut.TurnOnTime) then break end
            end
            Wait(EvoCut.TextHoldTime)
        until true

        -- 넘겼거나 끝났으면 켜진 상태로 정리
        TimeScale(1.0)
        if not applied then Apply() end
        if skipped then
            View.BlendTo(View.TargetMix(), 0)     -- 3D 전환 중이었다면 바로 끝낸다
            print("[EvoCut] skipped")
        end
        EvoCut.HideText()
        StartCameraFade(0.0, 0.0, 0.01, 0, 0, 0, false)   -- 넘기다 남은 암전 정리
        if revealed then                                   -- 연출 카메라에서 돌아온다
            local back = opts.ReturnTarget or GetPlayerPawn()
            if back then SetViewTargetWithBlend(back, 0.8, "EaseInOut", 2.0) end
            View.SetFocus(nil, nil, View.DefaultWidth)
        end

        WaitUntilDone(opts.OnResult)                                   -- 5 결과창
        if opts.OnField then opts.OnField() end                        -- 6 필드 복귀
        local onPath = opts.OnPath                                     -- 7 새 길 카메라 (기본: EvoPath_<Id>를 비춘다)
        if onPath == nil then onPath = function(done) EvoCut.Path.Show(feature.Id, done) end end
        WaitUntilDone(onPath or nil)
        Playing = false
        print("[EvoCut] done")
        if opts.OnDone then opts.OnDone() end
    end)
end

return EvoCut
