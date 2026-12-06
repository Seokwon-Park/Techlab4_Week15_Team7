-- Keep the two early visual test worlds in the orthographic field view.
function BeginPlay()
    local pawn = GetPlayerPawn()
    if pawn and pawn:IsValid() then
        SetMouseCursorVisible(true)
        SetTopDownView{Mix=1, Focus=pawn, Yaw=0, Width=50, Height=30}
    end
end
