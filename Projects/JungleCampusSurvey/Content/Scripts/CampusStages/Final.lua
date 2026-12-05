local driver = require("campus_stage_preview")
function BeginPlay() driver.Begin(10) end
function Tick(dt) driver.Tick(dt) end
