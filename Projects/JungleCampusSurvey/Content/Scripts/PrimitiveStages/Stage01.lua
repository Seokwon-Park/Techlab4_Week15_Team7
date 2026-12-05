function BeginPlay()
    SetGameValue("Evo.Stage", 0)
    local pawn = GetPlayerPawn()
    if not (pawn and pawn:IsValid()) then return end
    SetMouseCursorVisible(true)
    SetTopDownView{Mix=1, Focus=pawn, Yaw=0, Width=50, Height=30}
end
