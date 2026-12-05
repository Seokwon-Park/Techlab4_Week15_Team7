function BeginPlay()
    SetGameValue("Evo.Stage", 3)
    local pawn = GetPlayerPawn()
    if not (pawn and pawn:IsValid()) then return end
    SetMouseCursorVisible(false)
    SetTopDownView{Mix=0, Focus=false, Yaw=false}
end

function Tick(dt)
    if IsKeyPressed("F") then
        PlaySoundAtLocation("Sounds/SFX/SFX_HiddenPath.wav", FVector(-59, 8.5, 1.1), 0.8, 1.0)
    end
end
