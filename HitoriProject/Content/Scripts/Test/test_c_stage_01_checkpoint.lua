local Battle = require("jrpg_battle")
local Checkpoint = require("jrpg_checkpoint")
local Field = require("jrpg_field")
local Session = require("jrpg_session")
local UI = require("jrpg_ui")
local View = require("jrpg_evo_view")

local originalEnterGameOver, originalEnterField, originalStartBattle
local defeatHeld = false
local travelHeld = false
local previousState
local LevelName = "Test_C_Stage01_Checkpoint"
local Destination = "Test_C_Stage02_Checkpoint"
-- World-space half-height of Player's capsule in this scene.
local PlayerCapsuleHalfHeight = 0.96

local function ContinueCheckpoint()
    if Session.State ~= "TITLE" or Session.HelpOpen or Session.InputLock > 0 then return end
    if Field.RestoreContinueCheckpoint() then
        Session.Run.checkpointPreviewReady = true
        Battle.Flow.EnterField(false)
    end
end

local function RetryCheckpoint()
    if Session.State ~= "GAME_OVER" or Session.HelpOpen or Session.InputLock > 0 then return false end
    local encounterId = Field.RestoreCheckpoint()
    if not encounterId then return false end
    originalStartBattle(encounterId)
    return true
end

-- The game's keyboard retry calls Battle.Start for the boss and Field.Enter for other encounters.
local function StartBattleWithCheckpoint(encounterId)
    if not RetryCheckpoint() then originalStartBattle(encounterId) end
end

local function EnterFieldWithCheckpoint(showWelcomeToast)
    if not RetryCheckpoint() then originalEnterField(showWelcomeToast) end
end

local function EnterCheckpointGameOver()
    Checkpoint.SaveContinueProgress()
    originalEnterGameOver()
    UI.SetChildText(UI.W.GameOver, "LblRetryBoss", "전투 직전 상태로 재도전 [R / Enter / 클릭]")
    UI.BindButton(UI.W.GameOver, "BtnRetryBoss", function()
        if Session.State ~= "GAME_OVER" or Session.HelpOpen or Session.InputLock > 0 then return end
        if not RetryCheckpoint() then
            UI.SetChildText(UI.W.GameOver, "LblRetryBoss", "전투 직전 기록이 없습니다.")
        end
    end)
end

function BeginPlay()
    Field.SetCheckpointLevel(LevelName, PlayerCapsuleHalfHeight)
    originalEnterGameOver = Battle.Flow.EnterGameOver
    originalEnterField = Field.Enter
    originalStartBattle = Battle.Start
    Battle.Flow.EnterGameOver = EnterCheckpointGameOver
    Field.Enter = EnterFieldWithCheckpoint
    Battle.Start = StartBattleWithCheckpoint
    print("[STAGE-01] Checkpoint preview loaded. L defeats the party during battle.")
end

function Tick()
    local state = Session.State
    if state ~= previousState then
        previousState = state
        if state == "FIELD" then
            View.SetFocus(nil, 0, 24)
            SetTopDownView({ Mix = View.TargetMix() })
        elseif state == "TITLE" then
            SetTopDownView({ Mix = 0 })
            UI.SetChildVisible(UI.W.Title, "BtnContinue", Checkpoint.HasContinue(LevelName))
            UI.BindButton(UI.W.Title, "BtnContinue", ContinueCheckpoint)
        elseif state == "INTRO_CUTSCENE" then
            Checkpoint.ClearForNewGame()
            SetTopDownView({ Mix = 0 })
        elseif state == "BOOT_SPLASH" then
            SetTopDownView({ Mix = 0 })
        end
    end

    local run = Session.Run
    if Session.State == "FIELD" and not run.checkpointPreviewReady then
        -- Start with a visible injury so restoring the snapshot differs from a full heal.
        local hero = run.party[1]
        hero.hp = math.min(hero.hp, math.max(1, math.floor(hero.maxHp / 2)))
        run.checkpointPreviewReady = true
        UI.ShowToast(string.format("1번 HP %d/%d | 전투 [L] 패배 | 필드 [N] 이동", hero.hp, hero.maxHp), 5.0)
    end

    local travelDown = IsInputKeyDown("N")
    if travelDown and not travelHeld and Session.State == "FIELD" and not Session.HelpOpen
        and Checkpoint.SaveStageTravel(Destination) then
        Checkpoint.SaveContinueProgress()
        OpenLevel(Destination)
    end
    travelHeld = travelDown

    local down = IsInputKeyDown("L")
    if down and not defeatHeld and Session.State == "BATTLE" then
        local battle = Battle.GetBattleState()
        if battle.subState ~= "DEFEAT" and battle.subState ~= "VICTORY" then
            for _, hero in ipairs(run.party) do hero.hp = 0 end
            battle.subState = "DEFEAT"
            battle.stateTimer = 0
        end
    end
    defeatHeld = down
end

function EndPlay()
    Field.SetCheckpointLevel(nil)
    if Battle.Flow.EnterGameOver == EnterCheckpointGameOver then
        Battle.Flow.EnterGameOver = originalEnterGameOver
    end
    if Field.Enter == EnterFieldWithCheckpoint then Field.Enter = originalEnterField end
    if Battle.Start == StartBattleWithCheckpoint then Battle.Start = originalStartBattle end
end
