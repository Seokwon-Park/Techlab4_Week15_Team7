-- Isolated survey fixtures. Stage is the number of already unlocked features.
local profiles = require("campus_stage_profiles")
local Preview = {}
local profile, camera, particle
local pendingView
local animation = "FBX/Anim_StandingIdle03Examine/Anim_StandingIdle03Examine.anim.bin"

local function PlayDemo()
    local demo = GetActorByName("CampusStage_SkeletalDemo")
    if not (demo and demo:IsValid()) then return end
    local ok, result = pcall(function()
        demo:DisableMovement()
        local comp = demo:GetComponent("SkeletalMeshComponent")
        if comp.SkeletalMesh == "" then
            comp.SkeletalMesh = "FBX/Hero_MageMale/Hero_MageMale.fbx.bin"
        end
        return demo:PlayAnimation(animation)
    end)
    print("[CampusStage] Animation " .. (ok and result and "started" or ("failed: " .. tostring(result))))
end

local function SetPreviewCamera()
    camera.Location = FVector(profile.eyeX, profile.eyeY, profile.eyeZ)
    camera.Rotation = FRotator(profile.pitch, profile.yaw, 0)
    SetViewTargetWithBlend(camera, 0, "Linear", 1)
    if type(SetTopDownView) == "function" then
        SetTopDownView{
            Mix = profile.stage < 2 and 1 or 0,
            Focus = FVector(profile.x, profile.y, profile.z),
            Yaw = 0, Width = profile.width, Height = 45
        }
    end
end

function Preview.Begin(level)
    profile = assert(profiles[level], "Unknown campus test stage")
    SetGameValue("Evo.Stage", profile.stage)
    camera = GetActorByName("CampusStage_View")
    SetPreviewCamera()
    pendingView = .18
    if profile.stage >= 5 then PlayDemo() end
    if profile.stage >= 8 then
        local host = GetActorByName("CampusStage_Test")
        local ok, result = pcall(function()
            host.Location = FVector(profile.x, profile.y, profile.z+1.1)
            return host:AddParticleSystemComponent(
                "CampusWind", "Evo/Effects/FieldGimmick/PS_FieldWind.particle", true)
        end)
        if ok then
            particle = result
        else
            print("[CampusStage] Particle initialization failed: " .. tostring(result))
        end
    end
    print(("[CampusStage] %s | Evo.Stage=%d | latest unlock=%s"):format(
        profile.name, profile.stage, profile.feature))
end

local function TestFeature()
    if profile.stage >= 3 then
        PlaySoundAtLocation("Sounds/SFX/SFX_HiddenPath.wav",
            FVector(profile.x, profile.y, profile.z+1.2), 0.8, 1.0)
    end
    if profile.stage >= 5 then PlayDemo() end
    if particle and particle:IsValid() then
        particle:ResetParticles()
        particle:ActivateParticle(true)
    end
    print(("[CampusStage] Test fired at Evo.Stage=%d"):format(profile.stage))
end

function Preview.Tick(dt)
    if not profile then return end
    if pendingView then
        pendingView = pendingView-dt
        if pendingView<=0 then
            SetPreviewCamera()
            pendingView = nil
        end
    end
    if IsKeyPressed("N") and profile.next then return OpenLevel(profile.next) end
    if IsKeyPressed("P") and profile.prev then return OpenLevel(profile.prev) end
    if IsKeyPressed("F") then TestFeature() end
    if IsKeyPressed("Tab") and profile.stage >= 2 then
        local pawn = GetPlayerPawn()
        if pawn and pawn:IsValid() then SetViewTargetWithBlend(pawn, .25, "Linear", 1) end
    end
    if IsKeyPressed("R") then
        SetPreviewCamera()
    end
end

return Preview
