function BeginPlay()
    SetGameValue("Evo.Stage", 2)
    local pawn = GetPlayerPawn()
    if not (pawn and pawn:IsValid()) then return end
    SetMouseCursorVisible(false)
    SetTopDownView{Mix=0, Focus=false, Yaw=false}
end
