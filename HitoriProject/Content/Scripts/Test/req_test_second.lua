-- require 테스트 액터 2: 액터 1과 같은 모듈 상태를 보는지
local Counter = require("Test.req_counter")
function BeginPlay()
    local n = Counter.Bump()
    print(string.format("[REQ] %s shared between actors (count=%d, loaded=%d)", (n == 2 and Counter.LoadedTimes == 1) and "PASS" or "FAIL", n, Counter.LoadedTimes))
end
