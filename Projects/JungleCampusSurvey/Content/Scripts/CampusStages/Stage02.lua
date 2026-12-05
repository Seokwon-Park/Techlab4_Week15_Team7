local driver = require("campus_stage_preview")
function BeginPlay() driver.Begin(2) end
function Tick(dt) driver.Tick(dt) end
