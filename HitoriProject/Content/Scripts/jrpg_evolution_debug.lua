-- jrpg_evolution_debug.lua — 진화 단계 디버그 키 (담당: B)
-- 씬의 아무 액터에나 붙인다 (스테이지 씬에는 C가 "EvoDebug" 액터로 배치). 발표 빌드에도 남긴다 (기획 15장).
--   PageUp   : 단계 +1
--   PageDown : 단계 -1
--   Home     : 단계 0
--   End      : 단계 9

local Evo = require("jrpg_evolution")

local Keys = { "PageUp", "PageDown", "Home", "End" }
local Prev = {}

local function Pressed(key)
    local down = IsInputKeyDown(key)
    local edge = down and not Prev[key]
    Prev[key] = down
    return edge
end

function BeginPlay()
    for _, k in ipairs(Keys) do Prev[k] = IsInputKeyDown(k) end
    print(string.format("[Evo] debug keys ready (stage %d). PageUp/PageDown +-1, Home 0, End 9", Evo.GetStage()))
end

function Tick(dt)
    if Pressed("PageUp") then Evo.Advance() end
    if Pressed("PageDown") then Evo.SetStage(Evo.GetStage() - 1) end
    if Pressed("Home") then Evo.SetStage(0) end
    if Pressed("End") then Evo.SetStage(Evo.MaxStage) end
end
