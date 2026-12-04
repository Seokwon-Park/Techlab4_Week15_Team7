-- ============================================================================
-- Test/evotest_keys.lua — 프로토타입 기반 evotest 씬의 진화 연출 테스트 키 (담당: B)
-- ============================================================================
-- 진화 단계 키(PageUp/PageDown/Home/End)는 EvoDirector가 맡는다. 여기서는 연출만:
--   G : 다음 기능 획득 연출 (슬로모 → 정지 → 문구 → 켜짐 → 새 길 카메라)
--   K : 마지막으로 얻은 기능의 새 길 카메라만 다시 보기
--   J : 플레이어 위치·탑뷰 섞임 정도 출력 (디버그)
-- 게임(jrpg_main)이 쓰지 않는 키만 쓴다.
-- ============================================================================

local Evo = require("jrpg_evolution")
local EvoCut = require("jrpg_evo_cutscene")

local Prev = {}
local function Pressed(key)
    local down = IsInputKeyDown(key)
    local edge = down and not Prev[key]
    Prev[key] = down
    return edge
end

function BeginPlay()
    print("[EvoTest] G 다음 기능 획득 연출, K 마지막 기능의 새 길 카메라. 단계: PageUp/PageDown/Home/End")
end

local function Keys()
    local g, k, j = Pressed("G"), Pressed("K"), Pressed("J")
    if j then   -- 디버그: 카메라 상태
        local p = GetPlayerPawn()
        local l = p and p.Location
        print(string.format("[EvoTest] pawn %s at (%.1f, %.1f, %.1f), topdown mix %.2f",
            p and p.Name or "nil", l and l.x or 0, l and l.y or 0, l and l.z or 0, GetTopDownMix()))
    end
    if g then
        if EvoCut.IsPlaying() then return end
        if Evo.GetStage() >= Evo.MaxStage then print("[EvoTest] 이미 9단계. Home으로 0단계") return end
        EvoCut.Play({})
    end
    if k and not EvoCut.IsPlaying() then
        local f = Evo.Feature(Evo.GetStage())
        if not f then print("[EvoTest] 아직 얻은 기능이 없다 (G 또는 PageUp)") return end
        EvoCut.Path.Show(f.Id, function() print("[EvoTest] path done") end)
    end
end

function Tick(dt)
    -- 에러 한 번이면 엔진이 이 스크립트 Tick을 끄므로 감싼다
    local ok, err = pcall(Keys)
    if not ok then print("[EvoTest] error: " .. tostring(err)) end
end
