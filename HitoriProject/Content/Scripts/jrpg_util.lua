-- 여러 모듈이 함께 쓰는 도우미 함수: 소리, VFX, 카메라, 마우스 (소유: A)

local M = {}

M.SOUNDS = {
    hit   = "Content/Sounds/Hit.wav",
    heavy = "Content/Sounds/AE86_BackfirePop.wav",
    step  = "Content/Sounds/Footstep_StoneL.flac",
    chime = "Content/Sounds/Footstep_StoneR.flac",
}

function M.SafePlaySound(path, vol, pitch)
    local ok, err = pcall(function() PlaySound2D(path, vol or 0.7, pitch or 1.0) end)
    if not ok then print("[JRPG] 소리 재생 실패: " .. tostring(path) .. " / " .. tostring(err)) end
end

function M.SafePlayVFX(actor, loc, scale)
    if not actor or not actor:IsValid() then return end
    if loc then actor.Location = loc end
    local ok, err = pcall(function() actor:PlayParticle(scale or 1.2) end)
    if not ok then print("[JRPG] VFX 재생 실패: " .. tostring(err)) end
end

function M.AimCamera(cam, pos, target)
    if not cam or not cam:IsValid() then return end
    cam.Location = pos
    local dir = target - pos
    if dir:Length() > 0.001 then
        local rot = FRotator(0, 0, 0)
        rot:LookDirection(dir:Normalize())
        cam.Rotation = rot
    end
end

function M.Dist2D(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function M.FormatTime(sec)
    local s = math.max(0, math.floor(sec))
    return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

function M.SetBattleAnim(actor, boolName, val)
    if not actor or not actor:IsValid() then return end
    local g = actor:GetAnimGraph()
    if g then g:SetBool(boolName, val) end
end

function M.GetNormalizedMouse()
    local mx, my = GetMousePosition()
    local vw, vh = GetViewportSize()
    if not mx or not my or not vw or not vh or vw <= 1 or vh <= 1 then
        return nil, nil
    end
    return mx / vw, my / vh
end

function M.HitTestNormRects(rects, nx, ny)
    if not nx or not ny then return nil end
    for _, r in ipairs(rects) do
        if nx >= r.x0 and nx <= r.x1 and ny >= r.y0 and ny <= r.y1 then
            return r.idx
        end
    end
    return nil
end

return M
