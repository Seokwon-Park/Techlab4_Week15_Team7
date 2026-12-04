-- ============================================================================
-- jrpg_evolution.lua — 진화 단계 API (담당: B)
-- ============================================================================
-- 사용:  local Evo = require("jrpg_evolution")
--
--   Evo.GetStage()                 현재 진화 단계 0~9 (얻은 기능 수)
--   Evo.Has("Shadow")              기능을 얻었는가 (전역 기준)
--   Evo.HasFor(actor, "Shadow")    이 액터에게 켜져 있는가 (전역 + 보스 예외)
--   Evo.OnChanged(fn)              단계가 바뀌면 fn(newStage, oldStage). 해제 함수를 돌려준다
--   Evo.SetStage(n)                단계를 n으로 (보스 처치 후 진화, 디버그)
--   Evo.Advance()                  단계 +1 (보스 처치 시)
--   Evo.SetAlwaysOn(actor, "Light", ...)   보스 예외: 이 액터는 해당 기능이 항상 켜짐
--   Evo.Features                   기능 목록 (순서 = 단계 번호). 각 항목 { Id, Name }
--   Evo.Feature(n)                 n단계 기능 항목 (진화 연출의 "OO 기능 획득" 문구용)
--
-- 기능 이름 (단계 순서): Texture, 3D, Audio, StaticMesh, Animation, Light, Shadow, Particle, Terrain
--   단계 N이면 1..N번 기능이 켜져 있다. 오타는 에러로 알려 준다.
--
-- 값은 GameInstance의 "Evo.Stage"에 두므로 레벨이 바뀌어도 유지된다.
-- 지금은 Lua 껍데기다. 나중에 C++ 진화 서브시스템이 생겨도 이 함수 이름은 그대로 둔다.
-- 모듈 함수라 obj가 없다. 액터가 필요한 함수는 액터를 인자로 받는다.
-- ============================================================================

local Evo = {}

Evo.StageKey = "Evo.Stage"
Evo.MaxStage = 9

Evo.Features = {
    { Id = "Texture",    Name = "텍스처" },
    { Id = "3D",         Name = "3D" },
    { Id = "Audio",      Name = "오디오" },
    { Id = "StaticMesh", Name = "스태틱 메시" },
    { Id = "Animation",  Name = "애니메이션" },
    { Id = "Light",      Name = "빛" },
    { Id = "Shadow",     Name = "그림자" },
    { Id = "Particle",   Name = "파티클" },
    { Id = "Terrain",    Name = "지형" },
}

local FeatureStage = {}          -- "Shadow" → 7
for i, f in ipairs(Evo.Features) do FeatureStage[f.Id] = i end

local Listeners = {}             -- OnChanged 콜백 (등록 순서대로 부른다)
local AlwaysOn = {}              -- 액터 이름 → { [기능 Id] = true }

local function StageOf(feature)
    local n = FeatureStage[feature]
    if not n then
        error("Evo: unknown feature '" .. tostring(feature) .. "'", 3)
    end
    return n
end

local function ClampStage(n)
    n = math.floor(tonumber(n) or 0)
    if n < 0 then return 0 end
    if n > Evo.MaxStage then return Evo.MaxStage end
    return n
end

-- 액터 키: 씬에서 정한 이름. 같은 이름의 액터는 레벨이 바뀌어도 같은 예외를 쓴다
local function ActorKey(actor)
    if type(actor) == "string" then return actor end
    if actor and actor:IsValid() then return actor.Name end
    return nil
end

-- ── 조회 ────────────────────────────────────────────────────────────────

function Evo.GetStage()
    return ClampStage(GetGameValue(Evo.StageKey, 0))
end

function Evo.Has(feature)
    return Evo.GetStage() >= StageOf(feature)
end

function Evo.HasFor(actor, feature)
    local need = StageOf(feature)
    if Evo.GetStage() >= need then return true end
    local key = ActorKey(actor)
    local set = key and AlwaysOn[key]
    return set ~= nil and set[feature] == true
end

function Evo.Feature(n)
    return Evo.Features[n]
end

-- ── 변경 ────────────────────────────────────────────────────────────────

function Evo.SetStage(n)
    local new = ClampStage(n)
    local old = Evo.GetStage()
    if new == old then return new end
    SetGameValue(Evo.StageKey, new)
    print(string.format("[Evo] stage %d -> %d", old, new))
    -- 콜백 안에서 등록·해제해도 이번 순회가 깨지지 않게 복사본으로 돈다
    local snapshot = {}
    for i, fn in ipairs(Listeners) do snapshot[i] = fn end
    for _, fn in ipairs(snapshot) do
        local ok, err = pcall(fn, new, old)
        if not ok then print("[Evo] OnChanged listener error: " .. tostring(err)) end
    end
    return new
end

function Evo.Advance()
    return Evo.SetStage(Evo.GetStage() + 1)
end

function Evo.OnChanged(fn)
    assert(type(fn) == "function", "Evo.OnChanged needs a function")
    table.insert(Listeners, fn)
    return function()
        for i, f in ipairs(Listeners) do
            if f == fn then table.remove(Listeners, i) return end
        end
    end
end

-- ── 보스 예외 ───────────────────────────────────────────────────────────
-- 보스 N은 자기 기능을 이미 가진 유일한 존재다 (기획 3.2).
-- 예: Evo.SetAlwaysOn(GetActorByName("Boss_06"), "Light")
-- 나중에 진화 대응 컴포넌트의 속성(씬에서 지정)으로도 같은 표를 채운다.

function Evo.SetAlwaysOn(actor, ...)
    local key = ActorKey(actor)
    if not key then error("Evo.SetAlwaysOn: invalid actor", 2) end
    local set = AlwaysOn[key] or {}
    for _, feature in ipairs({ ... }) do
        StageOf(feature)          -- 오타 검사
        set[feature] = true
    end
    AlwaysOn[key] = set
end

function Evo.ClearAlwaysOn(actor)
    local key = ActorKey(actor)
    if key then AlwaysOn[key] = nil end
end

return Evo
