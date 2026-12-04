-- require 테스트용 모듈: 여러 액터가 같은 테이블을 쓰는지, 모듈 함수에서 엔진 함수가 되는지 확인
local Util = require("Test.req_util")
local Counter = { Count = 0, LoadedTimes = (Counter_LoadedTimes or 0) + 1 }
leaked_global = "module-only"      -- 모듈 environment에만 남아야 한다

function Counter.Bump()
    Counter.Count = Util.Add(Counter.Count, 1)
    return Counter.Count
end

-- obj가 없는 모듈 함수에서 월드가 필요한 엔진 함수 호출
function Counter.SaveToGame(key, value)
    SetGameValue(key, value)
    return GetGameValue(key, -1)
end

function Counter.StartTicker(onDone)
    StartCoroutine(function()
        wait(0.2)
        SetGameValue("Test.CoroutineFromModule", 1)
        onDone(GetGameValue("Test.CoroutineFromModule", 0))
    end)
end
return Counter
