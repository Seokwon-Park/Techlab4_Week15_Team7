-- 진화 단계 API 테스트 (Test_B_Evolution.scene). 결과는 Output Log의 [EVO] 줄
local Evo = require("jrpg_evolution")

local function Check(name, ok, detail)
    print(string.format("[EVO] %s %s %s", ok and "PASS" or "FAIL", name, detail or ""))
end

function BeginPlay()
    local start = Evo.GetStage()
    Evo.SetStage(0)

    local calls = {}
    local off = Evo.OnChanged(function(new, old) table.insert(calls, old .. ">" .. new) end)

    Check("stage 0 has nothing", not Evo.Has("Texture") and not Evo.Has("Terrain"))
    Evo.SetStage(2)
    Check("stage 2 has Texture and 3D", Evo.Has("Texture") and Evo.Has("3D") and not Evo.Has("Audio"))
    Check("persisted in game value", GetGameValue("Evo.Stage", -1) == 2)
    Evo.Advance()
    Check("advance to 3", Evo.GetStage() == 3 and Evo.Has("Audio"))
    Check("clamp high", Evo.SetStage(42) == 9)
    Check("clamp low", Evo.SetStage(-5) == 0)
    Check("no event when same", (function() local n = #calls; Evo.SetStage(0); return #calls == n end)())
    Check("events in order", table.concat(calls, ",") == "0>2,2>3,3>9,9>0", table.concat(calls, ","))

    off()
    Evo.SetStage(1)
    Check("unsubscribe", calls[#calls] == "9>0")

    Evo.SetAlwaysOn("Boss_Test", "Light")
    Check("boss exception on", Evo.HasFor("Boss_Test", "Light") and not Evo.Has("Light"))
    Check("other actor off", not Evo.HasFor("Mob_Test", "Light"))
    Check("actor ref works", Evo.HasFor(obj, "Texture") and not Evo.HasFor(obj, "Light"))

    local ok, err = pcall(Evo.Has, "Shadows")
    Check("typo errors", not ok and tostring(err):find("unknown feature") ~= nil, tostring(err))
    Check("feature name", Evo.Feature(7).Id == "Shadow" and Evo.Feature(7).Name == "그림자")

    Evo.SetStage(start)
    -- 디버그 키 확인용: 이후 키를 누르면 이 줄이 찍힌다
    Evo.OnChanged(function(new, old) print(string.format("[EVO] changed %d -> %d (Has Shadow: %s)", old, new, tostring(Evo.Has("Shadow")))) end)
end
