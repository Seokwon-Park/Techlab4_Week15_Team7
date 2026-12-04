local Transfer = require("Test.stage_preview_transfer")

function OnBeginOverlap(other)
    local player = GetPlayerPawn()
    if player and other and other.UUID == player.UUID then
        Transfer.Save()
    end
end
