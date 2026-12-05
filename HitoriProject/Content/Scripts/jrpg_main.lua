-- 정글 크로니클: 게임 진행 (소유: A)
-- GameManager 액터에 붙는 스크립트. 화면 전환과 입력을 맡고, 나머지는 모듈이 한다.
--   jrpg_session : 공용 상태와 파티        jrpg_ui     : 화면 표시
--   jrpg_field   : 필드 탐험               jrpg_battle : 전투
--   jrpg_util    : 소리, VFX, 카메라       jrpg_data_*, jrpg_text : 수치와 대사
--   jrpg_present : 연출과 효과음           jrpg_evolution : 엔진 진화 단계
-- 모듈끼리 서로 require할 수 없으므로, 필드와 전투 사이의 이동은 여기서 Flow로 연결한다.

local S      = require("jrpg_session")
local Util   = require("jrpg_util")
local UI     = require("jrpg_ui")
local Field  = require("jrpg_field")
local Battle = require("jrpg_battle")
local BattleView = require("jrpg_battle_present")
local Text   = require("jrpg_text")
local Present = require("jrpg_present")
local FX     = require("jrpg_fx")
local Evo    = require("jrpg_evolution")
local EvoCut = require("jrpg_evo_cutscene")

local Actors, Run, W, SOUNDS = S.Actors, S.Run, UI.W, Util.SOUNDS
local SafePlaySound = Util.SafePlaySound
local AimCamera = Util.AimCamera
local SetChildText = UI.SetChildText
local ShowOnlyScreen = UI.ShowOnlyScreen
local ShowToast = UI.ShowToast
local BindButton = UI.BindButton
local ForEachAllHeroes = S.ForEachAllHeroes
local ResetRunState = S.ResetRunState

-- 진화 단계는 B의 jrpg_evolution이 갖는다. 전투 데이터의 기능 이름을 B의 이름으로 바꿔 묻는다.
local EVO_FEATURE = {
    texture = "Texture", ["3d"] = "3D", audio = "Audio", static_mesh = "StaticMesh", anim = "Animation",
    light = "Light", shadow = "Shadow", particle = "Particle", terrain = "Terrain",
}
S.EvoBridge.GetStage   = Evo.GetStage
S.EvoBridge.ApplyStage = Evo.SetStage
S.EvoBridge.HasFeature = function(key) return Evo.Has(EVO_FEATURE[key]) end

-- 전투용 적 액터는 여러 전투가 돌려쓰므로, 새 목록을 걸기 전에 지난 전투의 예외를 지운다
local ExceptionActors = {}
S.EvoBridge.OnHeroJoined = Present.OnHeroJoined
S.EvoBridge.SetBossExceptions = function(list)
    for _, actor in ipairs(ExceptionActors) do Evo.ClearAlwaysOn(actor) end
    ExceptionActors = {}
    for _, x in ipairs(list) do
        local feature = EVO_FEATURE[x.feature]
        if not feature then
            print("[JRPG] 모르는 bossException: " .. tostring(x.feature))
        elseif x.actor and x.actor:IsValid() then
            Evo.SetAlwaysOn(x.actor, feature)
            table.insert(ExceptionActors, x.actor)
        end
    end
end

-- 보스를 이기면 그 보스의 기능까지 진화한다. 이미 얻은 기능이면 그대로 둔다 (같은 보스를 다시 이긴 경우)
local function UnlockEvo(key)
    for stage, feature in ipairs(Evo.Features) do
        if feature.Id == EVO_FEATURE[key] then
            if stage > S.GetEvoStage() then S.SetEvoStage(stage) end
            return
        end
    end
    print("[JRPG] 모르는 unlockFeature: " .. tostring(key))
end

-- 보스 격파 시 7단계 진화 연출(슬로모 → 정지 → 배너 → 기능 켜짐 → 결과 요약 → 필드 복귀 → 새 길 카메라)을 재생한다
local function PlayBossEvolution(key, opts)
    local featureId = EVO_FEATURE[key]
    if not featureId then
        print("[JRPG] 모르는 unlockFeature: " .. tostring(key))
        return false
    end
    local targetStage = nil
    for stage, feature in ipairs(Evo.Features) do
        if feature.Id == featureId then targetStage = stage break end
    end
    if not targetStage or targetStage <= S.GetEvoStage() or EvoCut.IsPlaying() then
        return false
    end
    opts = opts or {}
    return EvoCut.Play({
        Feature  = featureId,
        BossName = opts.bossName,
        Stats    = opts.stats,
        OnField  = opts.onField,
        ReturnTarget = opts.returnTarget,
        -- Run.evoStage까지 맞추되, 동료 합류 배너는 진화 배너와 겹치지 않게 연출이 끝난 뒤 띄운다
        ApplyStage = function(stage) S.SetEvoStage(stage, true) end,
        OnDone     = function() S.NotifyHeroJoinsForStage(targetStage) end,
    }) == true
end

-- 타이밍 바와 입력 잠금이 실제 시간으로 흐르므로 공격 슬로모를 켤 수 있다
Present.EnableTimingSlowMo = true

local BootTimer = 0.0
local TitleOrbitAngle = 0.0
local TitleCursor = 1
local CreditsReturnState = "RESULT_RANK"
local CreditsPageIndex = 1
local CreditsPageTimer = 0.0

-- ============================================================================
-- 입력
-- ============================================================================
local PrevKeys = {}
local PrevMouseLeft = false
local WatchKeys = {
    "W", "A", "S", "D", "E", "H", "R", "T", "Q",
    "Up", "Down", "Left", "Right",
    "Enter", "Space", "Tab", "Backspace",
    "1", "2", "3", "4", "5",
    "F1", "F5", "F6", "F7", "F9", "F10",
    "LeftMouseButton",
}

local function UpdateInputEdges()
    local pressed = {}
    for _, k in ipairs(WatchKeys) do
        local down = IsInputKeyDown(k)
        pressed[k] = down and not (PrevKeys[k] or false)
        PrevKeys[k] = down
    end
    local mouseNow = IsLeftMouseButtonPressed()
    pressed["MouseClick"] = (mouseNow and not PrevMouseLeft) or pressed["LeftMouseButton"]
    PrevMouseLeft = mouseNow
    -- [Gamepad Extension Point]
    -- if IsGamepadButtonPressed("A") then pressed["Enter"] = true; pressed["Space"] = true end
    -- if IsGamepadButtonPressed("LB") or IsGamepadButtonPressed("RB") then pressed["Q"] = true end
    return pressed
end

-- ============================================================================
-- 화면 전환
-- ============================================================================
local EnterIntroCutscene, EnterStaffRoll, EnterResultScreen, EnterBootSplash

local function ActivateTitleOption(idx)
    if S.State ~= "TITLE" or S.HelpOpen or S.InputLock > 0 then return end
    TitleCursor = idx
    UI.RefreshTitleMenu(TitleCursor)
    S.InputLock = 0.25
    SafePlaySound(SOUNDS.chime, 0.65, 1.2)
    if idx == 1 then
        EnterIntroCutscene()
    elseif idx == 2 then
        UI.ToggleHelp(true)
    elseif idx == 3 then
        EnterStaffRoll("TITLE")
    elseif idx == 4 then
        EnterBootSplash()
    end
end

EnterBootSplash = function()
    S.State = "BOOT_SPLASH"
    BootTimer = 0.0
    S.InputLock = 0.25
    ShowOnlyScreen(W.Boot, 15)
    SetMouseCursorVisible(true)
    if Actors.TitleCamera then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.0, "Linear", 1.0)
    end
    StartCameraFade(1.0, 0.0, 0.8, 0.0, 0.0, 0.0, false)
end

local function EnterTitle()
    EvoCut.StopEndingPanorama()
    S.State = "TITLE"
    S.InputLock = 0.25
    TitleCursor = 1
    ShowOnlyScreen(W.Title, 15)
    SetMouseCursorVisible(true)
    UI.RefreshTitleMenu(TitleCursor)
    if Actors.TitleCamera then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.6, "EaseInOut", 2.0)
    end
    StartCameraFade(0.6, 0.0, 0.45, 0.0, 0.0, 0.0, false)
    FX.StopBgm()
    pcall(function() obj:PlayAudio() end)
end

local function EnterField(showWelcomeToast)
    -- 필드 BGM 액터가 있는 씬에서는 타이틀 음악을 끈다
    if GetActorByName(FX.BGM.field) then pcall(function() obj:StopAudio() end) end
    Present.OnFieldEnter()
    Field.Enter(showWelcomeToast)
end

EnterIntroCutscene = function()
    ResetRunState()
    S.SetEvoStage(0)   -- 새 게임은 진화 0단계부터. ResetRunState는 씬이 열릴 때마다 불려서 거기서 하면 안 된다
    BattleView.ResetTutorials()
    S.State = "INTRO_CUTSCENE"
    StartCameraFade(0.8, 0.0, 0.5, 0.0, 0.0, 0.0, false)
    UI.StartDialogue(Text.INTRO_DIALOGUE, true, function()
        EnterField(true)
    end)
end

local function EnterEndingCutscene()
    S.State = "ENDING_CUTSCENE"
    Present.OnEnding()
    EvoCut.StartEndingPanorama()
    StartCameraFade(0.8, 0.0, 0.6, 1.0, 0.96, 0.85, false)
    UI.StartDialogue(Text.ENDING_DIALOGUE, true, function()
        EnterStaffRoll("RESULT_RANK")
    end)
end

local function EnterGameOver()
    S.State = "GAME_OVER"
    S.InputLock = 0.25
    ShowOnlyScreen(W.GameOver, 25)
    local retryLabel = (Run.lastBattleId == "boss")
        and "▶  보스전부터 바로 재도전  [R / Enter]"
        or  "▶  직전 체크포인트에서 재도전  [R / Enter]"
    SetChildText(W.GameOver, "LblRetryBoss", retryLabel)
end

local function RetryFromGameOver()
    ForEachAllHeroes(function(m)
        m.hp = m.maxHp
        m.mp = m.maxMp
    end)
    Run.potions = math.max(Run.potions, 3)
    StartCameraFade(0.8, 0.0, 0.45, 0.0, 0.0, 0.0, false)
    if Run.lastBattleId == "boss" then
        Battle.Start("boss")
    else
        if Actors.Player and Actors.Player:IsValid() then
            Actors.Player:StopPathFollowing()
            Actors.Player.Location = Run.checkpointPos
            S.LockedPlayerPos = Run.checkpointPos
        end
        EnterField(false)
        ShowToast("체크포인트(" .. Run.checkpointName .. ")에서 원정대 전원 회복 후 복귀!", 3.5)
    end
end

EnterStaffRoll = function(returnState)
    S.State = "STAFF_ROLL"
    CreditsReturnState = returnState or "RESULT_RANK"
    CreditsPageIndex = 1
    CreditsPageTimer = 0.0
    S.InputLock = 0.25
    ShowOnlyScreen(W.Credits, 25)
    UI.RefreshCreditsPage(CreditsPageIndex, CreditsReturnState)
    if Actors.TitleCamera and not (EvoCut.Path and EvoCut.Path.IsEndingPanoramaActive()) then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.8, "EaseInOut", 2.0)
    end
    StartCameraFade(0.7, 0.0, 0.5, 0.0, 0.0, 0.0, false)
end

local function AdvanceCredits(skipAll)
    if skipAll or CreditsPageIndex >= #Text.STAFF_ROLL_PAGES then
        if CreditsReturnState == "RESULT_RANK" then
            EnterResultScreen()
        else
            EnterTitle()
        end
    else
        CreditsPageIndex = CreditsPageIndex + 1
        CreditsPageTimer = 0.0
        S.InputLock = 0.18
        UI.RefreshCreditsPage(CreditsPageIndex, CreditsReturnState)
        SafePlaySound(SOUNDS.step, 0.35, 1.2)
    end
end

EnterResultScreen = function()
    -- 파노라마가 다른 카메라(EvoEndingCam)를 쓰고 있었다면 멈춘 화면이 남지 않게 타이틀 오르빗 카메라로 넘긴다
    local panorama = EvoCut.Path.IsEndingPanoramaActive()
    EvoCut.StopEndingPanorama()
    if panorama and Actors.TitleCamera and Actors.TitleCamera:IsValid() then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.8, "EaseInOut", 2.0)
    end
    S.State = "RESULT_RANK"
    S.InputLock = 0.25
    ShowOnlyScreen(W.Result, 25)

    local s = S.ComputeScoreBreakdown()
    local prevBest = GetGameValue("JRPG_BestScore", 0)
    if s.total > prevBest then
        SetGameValue("JRPG_BestScore", s.total)
    end

    UI.RefreshResult(s)

    SafePlaySound(SOUNDS.chime, 0.7, 1.25)
    StartCameraFade(0.6, 0.0, 0.45, 0.0, 0.0, 0.0, false)
end

-- 필드에서 적을 만나면 필드 화면이 깨지고 그 아래로 전투가 드러난다.
-- 전투 인트로(1.55초)가 끝나 입력을 받기 전에 조각이 다 떨어지게 한다.
local SHATTER_CRACK_TIME = 0.35
local SHATTER_FALL_TIME  = 1.1

Field.Flow.StartBattle = function(enemyId)
    -- 2D 세상(3D 해금 전): 달팽이 모양 검은 사각형이 바깥에서 안쪽으로 덮으며 전환
    if not S.HasEvoFeature("3d") then
        if UI.Is2DSpiralPlaying() then return end
        S.InputLock = 0.90
        if Actors.Player and Actors.Player:IsValid() then
            Actors.Player:StopPathFollowing()
            S.LockedPlayerPos = Actors.Player.Location
        end
        UI.Play2DSpiralTransition(function()
            Battle.Start(enemyId)
        end)
        return
    end
    -- 3D 세상(3D 해금 후): 화면이 유리처럼 깨지며 전투 드러남
    if StartScreenShatter then StartScreenShatter(0.5, 0.5, SHATTER_CRACK_TIME, SHATTER_FALL_TIME) end
    Battle.Start(enemyId)
end
Battle.Flow.EnterField = EnterField
Battle.Flow.EnterEndingCutscene = EnterEndingCutscene
Battle.Flow.EnterGameOver = EnterGameOver
Battle.Flow.UnlockEvo = UnlockEvo
Battle.Flow.PlayBossEvolution = PlayBossEvolution

-- ============================================================================
-- 버튼 연결
-- ============================================================================
local function BindButtons()
    -- Boot
    BindButton(W.Boot, "BtnBootSkip", function()
        if S.State == "BOOT_SPLASH" and S.InputLock <= 0 then EnterTitle() end
    end)

    -- Title
    BindButton(W.Title, "BtnNewGame",   function() ActivateTitleOption(1) end)
    BindButton(W.Title, "BtnHowToPlay", function() ActivateTitleOption(2) end)
    BindButton(W.Title, "BtnCredits",   function() ActivateTitleOption(3) end)
    BindButton(W.Title, "BtnQuit",      function() ActivateTitleOption(4) end)

    -- Dialogue
    BindButton(W.Dialogue, "BtnAdvance", function()
        if (S.State == "INTRO_CUTSCENE" or S.State == "NPC_DIALOGUE" or S.State == "ENDING_CUTSCENE")
           and not S.HelpOpen and S.InputLock <= 0 then
            UI.AdvanceDialogue()
        end
    end)
    BindButton(W.Dialogue, "BtnSkip", function()
        if (S.State == "INTRO_CUTSCENE" or S.State == "ENDING_CUTSCENE") and not S.HelpOpen and S.InputLock <= 0 then
            UI.SkipDialogue()
        end
    end)

    -- Field HUD
    BindButton(W.FieldHUD, "BtnFieldChar1", function() Field.SelectSlot(1) end)
    BindButton(W.FieldHUD, "BtnFieldChar2", function() Field.SelectSlot(2) end)
    BindButton(W.FieldHUD, "BtnFieldChar3", function() Field.SelectSlot(3) end)
    BindButton(W.FieldHUD, "BtnInteract", function()
        if S.State == "FIELD" and not S.HelpOpen then
            Field.InteractCurrent()
        end
    end)
    BindButton(W.FieldHUD, "BtnHelp", function()
        if S.State == "FIELD" and S.InputLock <= 0 then UI.ToggleHelp() end
    end)
    BindButton(W.FieldHUD, "BtnBossWarp", function()
        if S.State == "FIELD" and not S.HelpOpen and S.InputLock <= 0 then Field.WarpToBoss() end
    end)

    -- Battle Commands + Target Selection + Reserve Member Swap Panel (3 Reserve Slots)!
    BindButton(W.Battle, "BtnAttack", function() Battle.TriggerCommand("ATTACK") end)
    BindButton(W.Battle, "BtnSkill",  function() Battle.TriggerCommand("SKILL") end)
    BindButton(W.Battle, "BtnSkill2", function() Battle.TriggerCommand("SKILL2") end)
    BindButton(W.Battle, "BtnSwitch", function() Battle.TriggerCommand("SWITCH") end)
    -- Multi-Enemy Target Selection (D Phase 2 MultiEnemyPanel)
    BindButton(W.Battle, "BtnTargetEnemy1", function() Battle.SelectTarget(1) end)
    BindButton(W.Battle, "BtnTargetEnemy2", function() Battle.SelectTarget(2) end)
    BindButton(W.Battle, "BtnTargetEnemy3", function() Battle.SelectTarget(3) end)
    -- Clicking the active turn party card also opens Reserve Member Swap!
    BindButton(W.Battle, "BtnPartySlot1", function() Battle.OnPartySlotClicked(1) end)
    BindButton(W.Battle, "BtnPartySlot2", function() Battle.OnPartySlotClicked(2) end)
    BindButton(W.Battle, "BtnPartySlot3", function() Battle.OnPartySlotClicked(3) end)
    -- Reserve Substitution Modal Buttons (3 Reserve Members)
    BindButton(W.Battle, "BtnSwapReserve1", function() Battle.ConfirmReserveSwap(1) end)
    BindButton(W.Battle, "BtnSwapReserve2", function() Battle.ConfirmReserveSwap(2) end)
    BindButton(W.Battle, "BtnSwapReserve3", function() Battle.ConfirmReserveSwap(3) end)
    BindButton(W.Battle, "BtnSwapCancel",   function() Battle.CloseReserveSwapMenu() end)

    -- 타이밍 바 클릭(BtnTimingHit)은 연결하지 않는다. 버튼은 마우스를 뗄 때 불리므로,
    -- 누르는 순간을 받는 Battle.Tick의 MouseClick과 겹쳐 두 번 입력된다.

    -- Help / Credits / Result / GameOver
    BindButton(W.Help, "BtnCloseHelp", function()
        if S.HelpOpen then UI.ToggleHelp(false) end
    end)
    BindButton(W.Credits, "BtnCreditsNext", function()
        if S.State == "STAFF_ROLL" and not S.HelpOpen and S.InputLock <= 0 then AdvanceCredits(false) end
    end)
    BindButton(W.Result, "BtnReturnTitle", function()
        if S.State == "RESULT_RANK" and not S.HelpOpen and S.InputLock <= 0 then
            ResetRunState()
            EnterTitle()
        end
    end)
    BindButton(W.GameOver, "BtnRetryBoss", function()
        if S.State == "GAME_OVER" and not S.HelpOpen and S.InputLock <= 0 then RetryFromGameOver() end
    end)
    BindButton(W.GameOver, "BtnGameOverTitle", function()
        if S.State == "GAME_OVER" and not S.HelpOpen and S.InputLock <= 0 then
            ResetRunState()
            EnterTitle()
        end
    end)
end

-- ============================================================================
-- BeginPlay / Tick / EndPlay
-- ============================================================================
function BeginPlay()
    local names = {
        "Player", "TitleCamera", "CutsceneCamera", "BattleCamera",
        "BattleHero_1", "BattleHero_2", "BattleHero_3",
        "BattleEnemy", "BattleEnemy_2", "BattleEnemy_3", "BattleSummon",
        "BattleTurnMarker", "BattleTurnLight",
        "BattleVFX_Enemy", "BattleVFX_Hero", "FieldVFX",
        "NPC_Instructor", "NPC_Member1", "NPC_Member2",
        "Enemy_Goblin", "Enemy_Knight", "Enemy_Boss",
        "Prop_Chest", "Prop_ChestBeacon", "Prop_HealFountain", "Prop_SaveCrystal",
    }
    for _, n in ipairs(names) do
        Actors[n] = GetActorByName(n)
    end
    if not Actors.Player then
        Actors.Player = GetPlayerPawn()
    end
    if Actors.Player and Actors.Player:IsValid() then
        S.PlayerStartPos = Actors.Player.Location
        S.LockedPlayerPos = S.PlayerStartPos
    end

    for _, k in ipairs({ "Enemy_Goblin", "Enemy_Knight", "Enemy_Boss" }) do
        if Actors[k] and Actors[k]:IsValid() then
            S.SavedEnemyPositions[k] = Actors[k].Location
        end
    end

    for _, vfxName in ipairs({ "BattleVFX_Enemy", "BattleVFX_Hero", "FieldVFX" }) do
        local a = Actors[vfxName]
        if a and a:IsValid() then
            pcall(function()
                a:SetParticleTexture("Engine/SubUV/StarParticle.png")
                a:SetSubUVSize(4, 4)
                a:SetParticleFrameRate(24.0)
            end)
        end
    end

    UI.CreateWidgets()
    BindButtons()
    ResetRunState()
    EnterBootSplash()
    print("[JRPG Prototype] Ready")
end

function EndPlay()
    UI.DestroyWidgets()
    pcall(function() obj:StopAudio() end)
end

function Tick(dt)
    local safeDt = math.min(dt, 0.05)
    local pressed = UpdateInputEdges()

    Present.Tick(safeDt)
    if S.InputLock > 0 then
        S.InputLock = S.InputLock - math.min(GetDeltaTime(), 0.05)   -- 슬로모 중에도 실제 시간으로 푼다
    end

    if (S.State ~= "FIELD" or S.HelpOpen) and Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        Actors.Player.Location = S.LockedPlayerPos
    end
    -- 점프(Space)는 필드 이동 중에만. 대화·도움말·전투·진화 연출(결과 요약의 Space 확인)에서 캐릭터 점프로 새지 않게 (EVO-02/03)
    local fieldControl = S.State == "FIELD" and not S.HelpOpen and not EvoCut.IsJumpBlocked()
    if Actors.Player and Actors.Player:IsValid() and Actors.Player.SetJumpEnabled then
        Actors.Player:SetJumpEnabled(fieldControl)
    end
    -- 마우스 시점 회전도 같은 조건: NPC·진화 스토리 대화(NPC_DIALOGUE), 도움말, 진화 연출 중에는 시점을 고정한다 (EVO-03)
    if type(SetCameraLookEnabled) == "function" then SetCameraLookEnabled(fieldControl) end

    if S.InputLock <= 0 and (pressed["F1"] or pressed["H"]) and S.State ~= "BOOT_SPLASH" then
        UI.ToggleHelp()
        return
    end
    if S.InputLock <= 0 and (pressed["F6"] or pressed["F7"]) and (S.State == "FIELD" or S.State == "BATTLE") then
        local delta = pressed["F7"] and 1 or -1
        local nextStage = S.SetEvoStage(S.GetEvoStage() + delta)
        local labels = {
            [0] = "0: 시작 (2D·무음·VFX없음)",
            [1] = "1: 텍스처 (무늬 예고 · 2D W/S잠김)",
            [2] = "2: 3D (W/S 회피 해금 · 성기사 전체공격)",
            [3] = "3: 오디오 (소리큐 · 바바리안 박자음)",
            [4] = "4: 스태틱 메시 (무기 예고)",
            [5] = "5: 애니메이션 (페인트 · 성기사 기본공격2회)",
            [6] = "6: 빛 (눈부심 · 성기사 적실명 ×1.2)",
            [7] = "7: 그림자 (공중 낙하 공격)",
            [8] = "8: 파티클 (불/전기 속성 · 성기사 피해×1.3)",
            [9] = "9: 지형 (모든 기믹 종합)",
        }
        S.InputLock = 0.14
        ShowToast("[디버그 진화] " .. (labels[nextStage] or tostring(nextStage)), 2.5)
    end
    -- F8은 에디터의 빙의 해제(Eject) 키라 F5를 쓴다
    if S.InputLock <= 0 and pressed["F5"] and S.State == "BATTLE" then
        S.InputLock = 0.25
        Battle.DebugForceWin()
    end
    if S.InputLock <= 0 and pressed["F10"] and (S.State == "FIELD" or S.State == "BATTLE") then
        S.InputLock = 0.14
        Battle.ToggleDebugJudgeWindow()
    end
    if S.HelpOpen then
        if S.InputLock <= 0 and (pressed["Enter"] or pressed["Space"] or pressed["Backspace"]) then
            UI.ToggleHelp(false)
        end
        return
    end

    if (S.State == "BOOT_SPLASH" or S.State == "TITLE" or S.State == "STAFF_ROLL" or S.State == "RESULT_RANK")
       and Actors.TitleCamera and Actors.TitleCamera:IsValid()
       and not (EvoCut.Path and EvoCut.Path.IsEndingPanoramaActive()) then
        TitleOrbitAngle = TitleOrbitAngle + safeDt * 0.14
        local cx = 2.0 + math.cos(TitleOrbitAngle) * 18.0
        local cy = -13.5 + math.sin(TitleOrbitAngle * 0.7) * 4.0
        AimCamera(Actors.TitleCamera, FVector(cx, cy, 8.8), FVector(2.0, 0.0, 1.4))
    end

    if S.State == "BOOT_SPLASH" then
        BootTimer = BootTimer + safeDt
        if BootTimer >= 2.6 or (S.InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"])) then
            EnterTitle()
        end

    elseif S.State == "TITLE" then
        local nx, ny = Util.GetNormalizedMouse()
        local hoveredIdx = Util.HitTestNormRects(UI.TITLE_BTN_RECTS, nx, ny)
        if hoveredIdx and hoveredIdx ~= TitleCursor then
            TitleCursor = hoveredIdx
            UI.RefreshTitleMenu(TitleCursor)
        end

        if S.InputLock <= 0 then
            if pressed["MouseClick"] and hoveredIdx then
                ActivateTitleOption(hoveredIdx)
            elseif pressed["W"] or pressed["Up"] then
                TitleCursor = ((TitleCursor - 2) % 4) + 1
                UI.RefreshTitleMenu(TitleCursor)
                SafePlaySound(SOUNDS.step, 0.35, 1.2)
            elseif pressed["S"] or pressed["Down"] then
                TitleCursor = (TitleCursor % 4) + 1
                UI.RefreshTitleMenu(TitleCursor)
                SafePlaySound(SOUNDS.step, 0.35, 1.0)
            elseif pressed["Enter"] or pressed["Space"] then
                ActivateTitleOption(TitleCursor)
            end
        end

    elseif S.State == "INTRO_CUTSCENE" or S.State == "NPC_DIALOGUE" or S.State == "ENDING_CUTSCENE" then
        if S.InputLock <= 0 then
            if pressed["Tab"] and UI.IsDialogueSkippable() then
                UI.SkipDialogue()
            elseif pressed["Space"] or pressed["Enter"] then
                UI.AdvanceDialogue()
            end
        end

    elseif S.State == "FIELD" then
        Field.Tick(safeDt, pressed)

    elseif S.State == "BATTLE" then
        Battle.Tick(safeDt, pressed)

    elseif S.State == "GAME_OVER" then
        if S.InputLock <= 0 then
            if pressed["R"] or pressed["Enter"] or pressed["Space"] then
                RetryFromGameOver()
            elseif pressed["T"] then
                ResetRunState()
                EnterTitle()
            end
        end

    elseif S.State == "STAFF_ROLL" then
        CreditsPageTimer = CreditsPageTimer + safeDt
        if CreditsPageTimer >= 5.2 then
            AdvanceCredits(false)
        elseif S.InputLock <= 0 then
            if pressed["Tab"] then
                AdvanceCredits(true)
            elseif pressed["Space"] or pressed["Enter"] then
                AdvanceCredits(false)
            end
        end

    elseif S.State == "RESULT_RANK" then
        if S.InputLock <= 0 and (pressed["Enter"] or pressed["Space"]) then
            ResetRunState()
            EnterTitle()
        end
    end
end
