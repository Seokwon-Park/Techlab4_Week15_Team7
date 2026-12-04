-- 사운드 재생 · 전투 연출 (소유: D)
--
-- 사운드
--   무음 처리는 B의 엔진 오디오 게이트(jrpg_evo_audio.lua)가 맡는다. 진화 3단계(오디오) 전에는
--   이 월드의 모든 소리 볼륨이 0이 되므로, 여기서는 진화 단계를 따로 검사하지 않고 그냥 재생한다.
--   FX.PlaySfx(key, opts)     효과음 (SFX 표의 키). opts.isBoss3Exception = true면 무음 단계에서도 들리게 허용
--   FX.PlayBgm(key)           BGM 전환. 씬에 AudioComponent가 붙은 액터(BGM 표의 이름)가 있어야 한다
--   FX.StopBgm()
--   FX.AllowBoss3Sounds(keys) 보스 3 예외 사운드를 미리 허용 (보스 3 씬 BeginPlay에서)
--
-- 전투 연출 (판정 이벤트 기반)
--   FX.OnAttackJudge(grade, attacker, target, evoStage)   PERFECT/GOOD: 히트스톱 + 셰이크 + 대상 쪽 카메라 확대
--                                                          파티클 타격 이펙트는 진화 8단계(파티클) 이후에만
--   FX.OnDefenseJudge(kind, defender, attacker, evoStage) DODGE/PARRY 성공: 타임스톱 + 방어자 쪽 확대
--   FX.SetAttackTimingSlowMo(active)                       공격 타이밍 바 동안 화면 슬로모
--   FX.Tick(dt)                                            매 프레임 호출 (슬로모 유지)
--
-- 시간 주의: 히트스톱·슬로모는 엔진 StartHitStop(월드 시간 배율)을 쓴다. 월드 시간으로 도는 액터 Tick의 dt도
--   함께 느려지므로, 판정 시간에 영향을 주지 않으려면 타이밍 바·QTE 타이머는 실시간 GetDeltaTime()으로 돌려야 한다.

local S    = require("jrpg_session")
local Util = require("jrpg_util")
local Evo  = require("jrpg_evolution")

local FX = {}
local Actors = S.Actors

-- ============================================================================
-- 사운드
-- ============================================================================
-- 임시 음원 (무료 라이선스 음원으로 교체 예정. 경로만 바꾸면 된다)
local SND = {
    hit   = "Content/Sounds/Hit.wav",
    heavy = "Content/Sounds/AE86_BackfirePop.wav",
    stepL = "Content/Sounds/Footstep_StoneL.flac",
    stepR = "Content/Sounds/Footstep_StoneR.flac",
}

-- key -> { 경로, 볼륨, 피치 }
FX.SFX = {
    ui_click      = { SND.stepL, 0.35, 1.35 },
    ui_focus      = { SND.stepL, 0.25, 1.60 },
    ui_back       = { SND.stepR, 0.35, 0.90 },
    turn_change   = { SND.stepR, 0.40, 1.20 },
    hit           = { SND.hit,   0.70, 1.00 },
    hit_heavy     = { SND.heavy, 0.80, 1.10 },
    dodge         = { SND.stepL, 0.50, 1.80 },
    parry         = { SND.heavy, 0.75, 1.50 },
    judge_perfect = { SND.stepR, 0.60, 1.50 },
    judge_good    = { SND.stepR, 0.45, 1.20 },
    judge_miss    = { SND.stepL, 0.40, 0.70 },
    attack_cue    = { SND.stepR, 0.70, 0.80 },  -- 적 공격 예고음 (사운드 큐)
    rhythm_beat   = { SND.hit,   0.50, 1.40 },  -- 바바리안 리듬 박자
    evolve        = { SND.heavy, 0.70, 0.80 },
}

-- key -> 씬에 배치한 BGM 액터 이름 (AudioComponent 1개 부착, 자동 재생 꺼 둠)
FX.BGM = {
    field  = "BGM_Field",
    battle = "BGM_Battle",
    boss   = "BGM_Boss",
    ending = "BGM_Ending",
}

local CurrentBgmActor = nil
local AllowedPaths = {}
local WarnedBgm = {}

local function AllowPath(path)
    if AllowedPaths[path] then return end
    local ok, err = pcall(SetSoundAllowed, path, true)
    if ok then AllowedPaths[path] = true
    else print("[FX] 보스 예외 사운드 허용 실패: " .. tostring(path) .. " / " .. tostring(err)) end
end

-- 보스 3 예외는 소리 경로 단위로 허용된다. 다른 곳과 같이 쓰는 음원을 허용하면 그 소리도 전부 들리므로
-- 보스 3 전용 음원 키에만 쓸 것.
function FX.PlaySfx(key, opts)
    local e = FX.SFX[key]
    if not e then
        print("[FX] 알 수 없는 효과음 키: " .. tostring(key))
        return
    end
    if opts and opts.isBoss3Exception then AllowPath(e[1]) end
    local vol = e[2] * ((opts and opts.volume) or 1.0)
    local pitch = (opts and opts.pitch) or e[3]
    Util.SafePlaySound(e[1], vol, pitch)
end

function FX.AllowBoss3Sounds(keys)
    for _, key in ipairs(keys or {}) do
        local e = FX.SFX[key]
        if e then AllowPath(e[1]) end
    end
end

local function FindBgmActor(key)
    local name = FX.BGM[key]
    if not name then return nil end
    local a = Actors[name]
    if not (a and a:IsValid()) then
        a = GetActorByName(name)
        Actors[name] = a
    end
    if not (a and a:IsValid()) and not WarnedBgm[name] then
        WarnedBgm[name] = true
        print("[FX] BGM 액터가 씬에 없음: " .. name)
    end
    return (a and a:IsValid()) and a or nil
end

function FX.StopBgm()
    if CurrentBgmActor and CurrentBgmActor:IsValid() then
        CurrentBgmActor:StopAudio()
    end
    CurrentBgmActor = nil
end

function FX.PlayBgm(key)
    local a = FindBgmActor(key)
    if a == CurrentBgmActor and a ~= nil then return end
    FX.StopBgm()
    if a then
        a:PlayAudio()
        CurrentBgmActor = a
    end
end

-- ============================================================================
-- 시간 연출: 히트스톱 · 타임스톱 · 슬로모
-- ============================================================================
local HitStopUntil = 0.0      -- 실시간(GetTime) 기준 히트스톱 종료 시각
local SlowMoActive = false
local SLOWMO_DILATION = 0.35
local SLOWMO_REFRESH  = 0.10

local function HitStop(duration, dilation)
    StartHitStop(duration, dilation)
    HitStopUntil = math.max(HitStopUntil, GetTime() + duration)
end

function FX.SetAttackTimingSlowMo(active)
    SlowMoActive = active and true or false
    if SlowMoActive then
        if GetTime() >= HitStopUntil then StartHitStop(SLOWMO_REFRESH, SLOWMO_DILATION) end
    elseif GetTime() >= HitStopUntil then
        StartHitStop(0.0, 1.0)   -- 남은 슬로모를 즉시 정상 속도로
    end
end

-- 매 프레임: 슬로모를 짧게 계속 갱신한다. 더 강한 히트스톱이 도는 동안은 덮어쓰지 않는다.
function FX.Tick(dt)
    if SlowMoActive and GetTime() >= HitStopUntil then
        StartHitStop(SLOWMO_REFRESH, SLOWMO_DILATION)
    end
end

-- ============================================================================
-- 카메라 확대 (펀치 인)
-- A가 AimCamera로 배치한 현재 위치를 기준으로 잠깐 다가갔다가 돌아온다.
-- 도중에 A가 카메라를 옮기면 그 위치를 존중하고 되돌리지 않는다.
-- ============================================================================
local ZoomToken = 0
local ZoomState = nil         -- 진행 중인 확대: { basePos, baseRot, lastSet }

local function Near(a, b)
    return (a - b):Length() < 0.001
end

local function Ease(t) return 1 - (1 - t) * (1 - t) end

local function ActorFocus(actor, zOffset)
    if not actor or not actor:IsValid() then return nil end
    local p = actor.Location
    return FVector(p.x, p.y, p.z + (zOffset or 1.2))
end

-- focus: 바라볼 월드 좌표, amount: 카메라→focus 거리 중 다가갈 비율, inT/holdT/outT: 실시간 초
local function PunchZoom(focus, amount, inT, holdT, outT)
    local cam = Actors.BattleCamera
    if not (cam and cam:IsValid() and focus) then return end
    ZoomToken = ZoomToken + 1
    local my = ZoomToken
    -- 이전 확대가 아직 진행 중이면(카메라가 그 확대가 둔 자리에 있으면) 그 기준 위치를 이어받는다.
    -- 그렇지 않으면 확대된 위치를 새 기준으로 잡아 카메라가 점점 밀려난다.
    local st = ZoomState
    if not (st and Near(cam.Location, st.lastSet)) then
        st = { basePos = cam.Location, baseRot = cam.Rotation }
    end
    st.lastSet = cam.Location
    ZoomState = st
    local basePos, baseRot = st.basePos, st.baseRot
    local d = focus - basePos
    local nearPos = FVector(basePos.x + d.x * amount, basePos.y + d.y * amount, basePos.z + d.z * amount)

    StartCoroutine(function()
        local t, total = 0.0, inT + holdT + outT
        while ZoomToken == my do
            if not cam:IsValid() or not Near(cam.Location, st.lastSet) then  -- A가 카메라를 옮김
                ZoomState = nil
                return
            end
            t = t + GetDeltaTime()
            local a
            if t < inT then a = Ease(t / inT)
            elseif t < inT + holdT then a = 1.0
            else a = 1.0 - Ease(math.min(1.0, (t - inT - holdT) / math.max(0.001, outT))) end
            if t >= total then
                cam.Location = basePos
                cam.Rotation = baseRot
                ZoomState = nil
                return
            end
            local p = FVector(basePos.x + (nearPos.x - basePos.x) * a,
                              basePos.y + (nearPos.y - basePos.y) * a,
                              basePos.z + (nearPos.z - basePos.z) * a)
            Util.AimCamera(cam, p, focus)
            st.lastSet = cam.Location
            wait_frame()
        end
    end)
end

-- ============================================================================
-- 판정 이벤트
-- ============================================================================
local function StageOr(evoStage)
    return evoStage or Evo.GetStage()
end

-- grade: "PERFECT" | "GOOD" | "MISS", attacker/target: 액터 (없으면 카메라 확대 생략)
function FX.OnAttackJudge(grade, attacker, target, evoStage)
    local g = string.upper(grade or "")
    local stage = StageOr(evoStage)
    if g == "PERFECT" then
        HitStop(0.12, 0.05)
        StartCameraShake(0.45)
        PunchZoom(ActorFocus(target), 0.22, 0.06, 0.12, 0.25)
        FX.PlaySfx("hit_heavy")
        FX.PlaySfx("judge_perfect")
    elseif g == "GOOD" then
        HitStop(0.06, 0.15)
        StartCameraShake(0.25)
        PunchZoom(ActorFocus(target), 0.10, 0.05, 0.06, 0.18)
        FX.PlaySfx("hit")
        FX.PlaySfx("judge_good")
    else
        FX.PlaySfx("judge_miss")
        return
    end
    if stage >= 8 and target and target:IsValid() then
        Util.SafePlayVFX(Actors.BattleVFX_Enemy, ActorFocus(target, 1.2), (g == "PERFECT") and 1.6 or 1.0)
    end
end

-- kind: "DODGE" | "PARRY" (성공 시에만 호출)
function FX.OnDefenseJudge(kind, defender, attacker, evoStage)
    local k = string.upper(kind or "")
    local stage = StageOr(evoStage)
    local df, af = ActorFocus(defender), ActorFocus(attacker)
    if k == "PARRY" then
        HitStop(0.22, 0.02)
        StartCameraShake(0.35)
        -- 방어자와 공격자 사이를 바라보며 확대
        local focus = df
        if df and af then focus = FVector((df.x + af.x) * 0.5, (df.y + af.y) * 0.5, (df.z + af.z) * 0.5) end
        PunchZoom(focus, 0.25, 0.05, 0.20, 0.30)
        FX.PlaySfx("parry")
        if stage >= 8 and df then
            Util.SafePlayVFX(Actors.BattleVFX_Hero, df, 1.3)
        end
    elseif k == "DODGE" then
        HitStop(0.14, 0.05)
        PunchZoom(df, 0.15, 0.05, 0.12, 0.25)
        FX.PlaySfx("dodge")
    end
end

-- 전투 종료·씬 전환 시: 슬로모 해제, 진행 중인 확대 중단 (카메라는 A가 다시 배치)
function FX.Reset()
    SlowMoActive = false
    ZoomToken = ZoomToken + 1
    ZoomState = nil
    HitStopUntil = 0.0
    StartHitStop(0.0, 1.0)
end

return FX
