-- evotest.scene 전용: PlayAction 확인 키 (B 테스트용, 게임에서는 안 씀)
--   1 공격(EvoBox 쪽)  2 피격  3 왼쪽 회피  4 오른쪽 회피  5 점프  6 숙이기
--   7 중앙 복귀  8 쓰러짐  9 일어남
--   도형(ActShape)과 마네킹(ActMannequin)에 같이 건다.
--   진화 5단계(Animation) 미만이면 둘 다 트윈, 이상이면 마네킹만 애니메이션.
--   0 효과음(Hit, 오디오 단계부터 들림)  P 예외 효과음(발소리, 무음 단계에서도 들림 = 보스 3 예외 확인)
--   BGM(Dejavu)은 시작부터 재생된다. 오디오 단계 전에는 안 들린다.
--   V 파티클 (FxNormal: 파티클 단계부터 보임, FxBoss: 보스 8 예외로 항상 보임)
local Action = require("jrpg_action")

local Targets = {}
local Prev = {}
-- IsKeyPressed는 PIE 뷰포트 입력을 못 받는다. 플레이어 입력(IsInputKeyDown)으로 눌린 순간만 잡는다
local function Pressed(key)
    local down = IsInputKeyDown(key)
    local edge = down and not Prev[key]
    Prev[key] = down
    return edge
end
local Keys = {
    { "1", "Attack" }, { "2", "Hit" }, { "3", "Dodge", { Dir = "Left" } }, { "4", "Dodge", { Dir = "Right" } },
    { "5", "Jump" }, { "6", "Crouch" }, { "7", "Recenter" }, { "8", "Death" }, { "9", "Revive" },
}

function BeginPlay()
    -- 텍스처·빛 토글 보스 예외 확인: TexBoss는 0단계에서도 텍스처 + 조명 유지
    require("jrpg_evolution").SetAlwaysOn("TexBoss", "Texture", "Light", "Shadow")
    -- 3D 토글 확인: 2D 단계 탑뷰가 테스트 물체들 가운데를 보게 (폭 16m)
    require("jrpg_evo_view").SetFocus(FVector(2.3, -4, 5), nil, 16)
    -- 오디오 토글 확인: BGM 재생 + 발소리는 예외로 통과
    require("jrpg_evo_audio").AllowSound("Content/Sounds/Footstep_StoneL.flac")
    obj:PlayAudio()
    -- 파티클 토글 확인: FxBoss만 예외
    require("jrpg_evolution").SetAlwaysOn("FxBoss", "Particle")
    for _, n in ipairs({ "FxNormal", "FxBoss" }) do
        local fx = GetActorByName(n)
        if fx then
            fx:SetParticleTexture("Engine/SubUV/StarParticle.png")
            fx:SetSubUVSize(4, 4)
            fx:SetParticleFrameRate(24.0)
        end
    end
    for _, name in ipairs({ "ActShape", "ActMannequin" }) do
        local a = GetActorByName(name)
        if a then table.insert(Targets, a) else print("[ActionTest] missing actor " .. name) end
    end
    print("[ActionTest] keys 1 Attack 2 Hit 3/4 Dodge L/R 5 Jump 6 Crouch 7 Recenter 8 Death 9 Revive")
end

function Tick(dt)
    if Pressed("0") then PlaySound2D("Content/Sounds/Hit.wav", 0.8) print("[ActionTest] sound Hit (gate " .. GetAudioGate() .. ")") end
    if Pressed("V") then
        for _, n in ipairs({ "FxNormal", "FxBoss" }) do
            local fx = GetActorByName(n)
            if fx then fx:PlayParticle(2.0) end
        end
        print("[ActionTest] particles FxNormal + FxBoss")
    end
    if Pressed("P") then PlaySound2D("Content/Sounds/Footstep_StoneL.flac", 1.0) print("[ActionTest] sound Footstep (allowed)") end
    for _, k in ipairs(Keys) do
        if Pressed(k[1]) then
            for _, a in ipairs(Targets) do
                local opts = { Target = GetActorByName("EvoBox") }
                if k[3] then for key, v in pairs(k[3]) do opts[key] = v end end
                local d = Action.PlayAction(a, k[2], opts)
                print(string.format("[ActionTest] %s %s -> %s (%s)", a.Name, k[2], tostring(d),
                    Action.UsesAnimation(a) and "anim" or "tween"))
            end
        end
    end
end
