-- 정글 크로니클: 게임 진행 (소유: A)
-- GameManager 액터에 붙는 스크립트. 화면 전환과 입력을 맡고, 나머지는 모듈이 한다.
--   jrpg_session : 공용 상태와 파티        jrpg_ui     : 화면 표시
--   jrpg_field   : 필드 탐험               jrpg_battle : 전투
--   jrpg_util    : 소리, VFX, 카메라       jrpg_data_*, jrpg_text : 수치와 대사
-- 모듈끼리 서로 require할 수 없으므로, 필드와 전투 사이의 이동은 여기서 Flow로 연결한다.

local S      = require("jrpg_session")
local Util   = require("jrpg_util")
local UI     = require("jrpg_ui")
local Field  = require("jrpg_field")
local Battle = require("jrpg_battle")
local Text   = require("jrpg_text")

local Actors, Run, W, SOUNDS = S.Actors, S.Run, UI.W, Util.SOUNDS
local SafePlaySound = Util.SafePlaySound
local AimCamera = Util.AimCamera
local SetChildText = UI.SetChildText
local ShowOnlyScreen = UI.ShowOnlyScreen
local ShowToast = UI.ShowToast
local BindButton = UI.BindButton
local ForEachAllHeroes = S.ForEachAllHeroes
local ResetRunState = S.ResetRunState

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
    "F1", "F9",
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
    pcall(function() obj:PlayAudio() end)
end

EnterIntroCutscene = function()
    ResetRunState()
    S.State = "INTRO_CUTSCENE"
    StartCameraFade(0.8, 0.0, 0.5, 0.0, 0.0, 0.0, false)
    UI.StartDialogue(Text.INTRO_DIALOGUE, true, function()
        Field.Enter(true)
    end)
end

local function EnterEndingCutscene()
    S.State = "ENDING_CUTSCENE"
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
        Field.Enter(false)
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
    if Actors.TitleCamera then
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

Field.Flow.StartBattle = Battle.Start
Battle.Flow.EnterField = Field.Enter
Battle.Flow.EnterEndingCutscene = EnterEndingCutscene
Battle.Flow.EnterGameOver = EnterGameOver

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

    -- Battle Commands + Reserve Member Swap Panel (3 Reserve Slots)!
    BindButton(W.Battle, "BtnAttack", function() Battle.TriggerCommand("ATTACK") end)
    BindButton(W.Battle, "BtnSkill",  function() Battle.TriggerCommand("SKILL") end)
    BindButton(W.Battle, "BtnSkill2", function() Battle.TriggerCommand("SKILL2") end)
    BindButton(W.Battle, "BtnGuard",  function() Battle.TriggerCommand("GUARD") end)
    BindButton(W.Battle, "BtnPotion", function() Battle.TriggerCommand("POTION") end)
    BindButton(W.Battle, "BtnSwitch", function() Battle.TriggerCommand("SWITCH") end)
    -- Clicking the active turn party card also opens Reserve Member Swap!
    BindButton(W.Battle, "BtnPartySlot1", function() Battle.OnPartySlotClicked(1) end)
    BindButton(W.Battle, "BtnPartySlot2", function() Battle.OnPartySlotClicked(2) end)
    BindButton(W.Battle, "BtnPartySlot3", function() Battle.OnPartySlotClicked(3) end)
    -- Reserve Substitution Modal Buttons (3 Reserve Members)
    BindButton(W.Battle, "BtnSwapReserve1", function() Battle.ConfirmReserveSwap(1) end)
    BindButton(W.Battle, "BtnSwapReserve2", function() Battle.ConfirmReserveSwap(2) end)
    BindButton(W.Battle, "BtnSwapReserve3", function() Battle.ConfirmReserveSwap(3) end)
    BindButton(W.Battle, "BtnSwapCancel",   function() Battle.CloseReserveSwapMenu() end)

    BindButton(W.Battle, "BtnTimingHit", function()
        Battle.HandleTimingClick()
    end)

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
        "BattleHero_1", "BattleHero_2", "BattleHero_3", "BattleEnemy", "BattleSummon",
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

    if S.InputLock > 0 then
        S.InputLock = S.InputLock - safeDt
    end

    if (S.State ~= "FIELD" or S.HelpOpen) and Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        Actors.Player.Location = S.LockedPlayerPos
    end

    if S.InputLock <= 0 and (pressed["F1"] or pressed["H"]) and S.State ~= "BOOT_SPLASH" then
        UI.ToggleHelp()
        return
    end
    if S.HelpOpen then
        if S.InputLock <= 0 and (pressed["Enter"] or pressed["Space"] or pressed["Backspace"]) then
            UI.ToggleHelp(false)
        end
        return
    end

    if (S.State == "BOOT_SPLASH" or S.State == "TITLE" or S.State == "STAFF_ROLL" or S.State == "RESULT_RANK")
       and Actors.TitleCamera and Actors.TitleCamera:IsValid() then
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
