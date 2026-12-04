local Session = require("jrpg_session")
local View = require("jrpg_evo_view")

local FieldYaw = 0.0
local FieldWidth = 24.0
local lastState
local BodyIds = { "junwon", "seongmin", "jonggon", "seokwon" }
local shownBody = {}

local function ShowPartyBody(actor, hero)
    if not actor or not hero then return end
    local heroId = hero.id
    if shownBody[actor.UUID] == heroId then return end

    for _, id in ipairs(BodyIds) do
        local body = actor:GetComponent("PreviewBody_" .. id)
        body.Visible = id == heroId
    end
    shownBody[actor.UUID] = heroId
end

function Tick()
    local state = Session.State
    if state == "FIELD" then
        ShowPartyBody(Session.Actors.Player, Session.Run.party[Session.Run.leaderIndex])
    elseif state == "BATTLE" then
        for slot = 1, 3 do
            ShowPartyBody(Session.Actors["BattleHero_" .. slot], Session.Run.party[slot])
        end
    end
    if state == lastState then return end
    local returnedFromBattle = lastState == "BATTLE" and state == "NPC_DIALOGUE"
    lastState = state

    if state == "FIELD" or returnedFromBattle then
        View.SetFocus(nil, FieldYaw, FieldWidth)
        SetTopDownView({ Mix = View.TargetMix() })
    elseif state == "BOOT_SPLASH" or state == "TITLE" or state == "INTRO_CUTSCENE" then
        SetTopDownView({ Mix = 0 })
    end
end
