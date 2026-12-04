-- jrpg_evolution_director.lua — 씬마다 하나 두는 진화 디렉터 (담당: B)
-- 스테이지 씬에 "EvoDirector" 액터를 만들고 이 스크립트를 붙인다 (C가 배치).
--   BeginPlay: 진화 대응 오브젝트(_Shape/_Tex/_Mesh)를 찾아 지금 단계 버전으로 맞춘다
--   디버그 키 (발표 빌드에도 남긴다, 기획 15장):
--     PageUp   : 단계 +1
--     PageDown : 단계 -1
--     Home     : 단계 0
--     End      : 단계 9

local Evo = require("jrpg_evolution")
local Look = require("jrpg_evo_look")
local View = require("jrpg_evo_view")
local Audio = require("jrpg_evo_audio")
local Anim = require("jrpg_evo_anim")
local Shadow = require("jrpg_evo_shadow")
local Particle = require("jrpg_evo_particle")
local Terrain = require("jrpg_evo_terrain")
local Hero = require("jrpg_evo_hero")
local BattleVFX = require("jrpg_evo_battlevfx")

local Keys = { "PageUp", "PageDown", "Home", "End" }
local Prev = {}

local function Pressed(key)
    local down = IsInputKeyDown(key)
    local edge = down and not Prev[key]
    Prev[key] = down
    return edge
end

function BeginPlay()
    Evo.InitScene()      -- 도형/텍스처/메시 버전 전환
    Look.InitScene()     -- 텍스처 토글 (평균색 단색)
    View.InitScene()     -- 3D 토글 (직교 탑뷰 ↔ 원근, 돌리 줌)
    Audio.InitScene()    -- 오디오 토글 (무음 ↔ 소리, 페이드)
    Anim.InitScene()     -- 애니메이션 토글 (T포즈 고정 ↔ 재생)
    Shadow.InitScene()   -- 그림자 토글 (CastShadow 끔 ↔ 원래 값)
    Particle.InitScene() -- 파티클 토글 (파티클 컴포넌트 숨김 ↔ 원래 값)
    Terrain.InitScene()  -- 지형 토글 (_Flat ↔ _Terrain 액터, 보이기 + 충돌)
    Hero.InitScene()     -- 아군 겉모습 (직업 도형 ↔ 직업 색 마네킹, EVO-04)
    for _, k in ipairs(Keys) do Prev[k] = IsInputKeyDown(k) end
    print(string.format("[Evo] director ready (stage %d). PageUp/PageDown +-1, Home 0, End 9", Evo.GetStage()))
end

function Tick(dt)
    Particle.Tick(dt)
    Hero.Tick(dt)        -- 자리의 파티원이 바뀌면 도형·색을 다시 입힌다
    BattleVFX.Tick(dt)   -- 전투 이벤트 → 파티클 (리본·마법·힐·쳐내기·회피, EVO-04)
    if Pressed("PageUp") then Evo.Advance() end
    if Pressed("PageDown") then Evo.SetStage(Evo.GetStage() - 1) end
    if Pressed("Home") then Evo.SetStage(0) end
    if Pressed("End") then Evo.SetStage(Evo.MaxStage) end
end
