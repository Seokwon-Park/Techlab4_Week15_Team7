-- require 테스트 액터 1 (Test_B_Require.scene). 결과는 Output Log의 [REQ] 줄
local function Check(name, ok, detail)
    print(string.format("[REQ] %s %s %s", ok and "PASS" or "FAIL", name, detail or ""))
end

local Counter = require("Test.req_counter")
Check("returns table", type(Counter) == "table")
Check("cached same table", require("Test.req_counter") == Counter)
Check("nested require", Counter.Bump() == 1)
Check("module global isolated", leaked_global == nil)
Check("engine call from module fn", Counter.SaveToGame("Test.Req", 7) == 7)

local ok, err = pcall(require, "Test.does_not_exist")
Check("missing module errors", not ok and tostring(err):find("not found") ~= nil, tostring(err))
ok, err = pcall(require, "../evil")
Check("bad name rejected", not ok and tostring(err):find("bad module name") ~= nil, tostring(err))
ok, err = pcall(require, "Test.req_cycle_a")
Check("cycle detected", not ok and tostring(err):find("circular") ~= nil, tostring(err))

function BeginPlay()
    Counter.StartTicker(function(v) Check("coroutine from module", v == 1) end)
end
