-- ============================================================================
-- Test/test_b_enemy_db.lua — STAGE-03 적·조우 데이터 확인용 키 (Test_B_EnemyDB.scene)
-- ============================================================================
-- 실제 게임(jrpg_main) 위에서 ENCOUNTER_DB의 아무 조우나 골라 바로 싸운다. 필드에 있을 때만 동작한다.
--   N / M : 이전 / 다음 조우 고르기 (스테이지 순서, 프로토타입 별칭은 맨 뒤)
--   B     : 고른 조우로 전투 시작. 진화 단계를 그 스테이지에 맞춘다 (스테이지 N = N-1단계, 최종 = 9단계)
--   V     : 진화 단계는 그대로 두고 전투 시작 (예: 9단계에서 1스테이지 적)
-- 게임이 쓰지 않는 키만 쓴다. 전투 중 F5 = 즉시 승리 (보스면 진화 연출까지 이어진다)
-- ============================================================================

local EnemyData = require("jrpg_data_enemy")
local Evo = require("jrpg_evolution")
local Session = require("jrpg_session")
local Field = require("jrpg_field")
local UI = require("jrpg_ui")
local BattleView = require("jrpg_battle_present")

local Prev = {}
local function Pressed(key)
    local down = IsInputKeyDown(key)
    local edge = down and not Prev[key]
    Prev[key] = down
    return edge
end

local Ids = {}
local Cursor = 1

local function BuildList()
    local canonical, aliases = {}, {}
    for id, enc in pairs(EnemyData.ENCOUNTER_DB or {}) do
        if enc.actorName or not enc.stage or not string.find(id, "_") then
            table.insert(aliases, id)
        else
            table.insert(canonical, id)
        end
    end
    local function StageOf(id) return EnemyData.ENCOUNTER_DB[id].stage or 99 end
    table.sort(canonical, function(a, b)
        if StageOf(a) ~= StageOf(b) then return StageOf(a) < StageOf(b) end
        local ab, bb = EnemyData.ENCOUNTER_DB[a].isBoss and 1 or 0, EnemyData.ENCOUNTER_DB[b].isBoss and 1 or 0
        if ab ~= bb then return ab < bb end
        return a < b
    end)
    table.sort(aliases)
    Ids = canonical
    for _, id in ipairs(aliases) do table.insert(Ids, id) end
end

local function Describe(id)
    local enc = EnemyData.ENCOUNTER_DB[id]
    local names = {}
    for _, eid in ipairs(enc.enemies or {}) do
        local t = EnemyData.ENEMY_DB[eid]
        table.insert(names, t and t.name or ("?" .. eid))
    end
    return string.format("[%d/%d] %s (스테이지 %s%s): %s", Cursor, #Ids, id, tostring(enc.stage),
        enc.isBoss and ", 보스" or "", table.concat(names, ", "))
end

local function Show()
    local text = Describe(Ids[Cursor])
    print("[EnemyDB] " .. text)
    UI.ShowToast(text .. "  |  B 시작, V 단계 유지", 3.0)
end

local function StartSelected(matchStage)
    if Session.State ~= "FIELD" then
        UI.ShowToast("필드에서만 시작할 수 있다", 2.0)
        return
    end
    local id = Ids[Cursor]
    local enc = EnemyData.ENCOUNTER_DB[id]
    if matchStage then
        local stage = math.max(0, math.min(Evo.MaxStage, (enc.stage or 1) - 1))
        Session.SetEvoStage(stage, true)   -- 합류 알림은 띄우지 않는다 (전투 전환과 겹치지 않게)
        print(string.format("[EnemyDB] 진화 단계 %d로 맞춤", stage))
    end
    -- 첫 조우 튜토리얼은 한 번 보면 다시 안 뜬다 (에디터를 끌 때까지 남는다). 테스트에서는 매번 보이게 지운다
    BattleView.ResetTutorials()
    Session.Run.tutorialSeen = {}
    print("[EnemyDB] 전투 시작: " .. id .. (enc.tutorialId and (" (튜토리얼 " .. enc.tutorialId .. ")") or ""))
    Field.Flow.StartBattle(id)
end

function BeginPlay()
    BuildList()
    print(string.format("[EnemyDB] 조우 %d개. N/M 고르기, B 시작(단계 맞춤), V 시작(단계 유지)", #Ids))
end

local function Keys()
    if #Ids == 0 then return end
    local n, m, b, v = Pressed("N"), Pressed("M"), Pressed("B"), Pressed("V")
    if n then Cursor = (Cursor - 2) % #Ids + 1; Show() end
    if m then Cursor = Cursor % #Ids + 1; Show() end
    if b then StartSelected(true) end
    if v then StartSelected(false) end
end

function Tick(dt)
    -- 에러 한 번이면 엔진이 이 스크립트 Tick을 끄므로 감싼다
    local ok, err = pcall(Keys)
    if not ok then print("[EnemyDB] error: " .. tostring(err)) end
end
