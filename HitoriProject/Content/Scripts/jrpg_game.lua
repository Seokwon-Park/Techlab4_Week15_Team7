-- ============================================================================
-- 정글 크로니클: 제4원정대 (3-Active + 2-Reserve Party JRPG Prototype)
-- Master Lua Scene State Machine for Hitori Engine
--
-- Features:
--   - 5-Hero Expedition Roster: 3 Active Playable Slots + 2 Reserve Bench Members
--     * Active  (3): 아론(전사), 세라(마법사), 카이(성기사)
--     * Reserve (2): 리나(암살자), 브람(버서커) — 전투/필드 중 신규 파티원 교체 투입!
--   - Clear "누구 턴인지" Turn UI:
--     * Top-Left Turn Banner + 4-Slot Visual Turn Queue + Active Card Gold Bar
--     * 3D Floating Gold Turn Marker & Spotlight over the active character
--   - Reserve Member Substitution (Tag-In Swap):
--     * Battle: [5 / Q] or '파티원 교체' button -> SwapPanel -> pick Reserve #1/#2
--       to swap OUT current member & tag IN a brand-new party member immediately!
--     * Field: [1/2/3] select slot, [Q] swap selected slot with Reserve member!
--   - Full Mouse Click + Keyboard Support on Title & All Menus
--   - Demo Shortcuts: [F1/H] Help, [Tab] Skip Cutscene, [F9] Boss Warp
-- ============================================================================

-- ============================================================================
-- 1. DATA TABLES
-- ============================================================================
local TEAM_CREDITS = {
    cohort = "KRAFTON JUNGLE  ·  Game Tech Lab 4기  ·  Team 8",
    gameTitle = "정글 크로니클: 제4원정대",
    -- 실제 팀원 이름으로 교체해서 사용하세요 (코치님 박제 금지! SVP)
    members = {
        { name = "아론 (팀원 A)", role = "Engine Core · Render & Scene Pipeline" },
        { name = "세라 (팀원 B)", role = "Animation Graph · Physics & Collision" },
        { name = "카이 (팀원 C)", role = "UI System · Audio & Particles" },
        { name = "리나 (팀원 D)", role = "Lua Gameplay · Battle & State Machine" },
    },
}

-- Fixed 3D Battle Arena Slot Positions, Facings & Actor Names (Slots 1..3)
-- Rear-angle over-the-shoulder Expedition 33 crescent formation facing the enemy ahead
local SLOT_ACTORS = { "BattleHero_1", "BattleHero_2", "BattleHero_3" }
local HERO_PORTRAIT_IDS = { "junwon", "seongmin", "jonggon", "seokwon", "seunghyun", "jeonghwan" }
local SLOT_POSITIONS = {
    FVector(-3.10, -36.85, 0.0),  -- Slot 1: Center-left foreground
    FVector(-2.00, -39.20, 0.0),  -- Slot 2: Left flank midground
    FVector(-1.50, -33.75, 0.0),  -- Slot 3: Right flank midground (above bottom-right HUD)
}
local SLOT_YAWS = { 19.0, 50.0, -31.0 }
local SUMMON_POS = FVector(-0.55, -37.25, 0.0)
local SUMMON_YAW = 32.0

-- 6 Playable Expedition Heroes: first 3 start Active, last 3 start in Reserve!
local ROSTER_TEMPLATE = {
    -- Active 1: 준원 (바바리안 · 물리 딜러) — 체력이 낮을수록 ATK UP + SPD UP!
    {
        id = "junwon",
        name = "준원",
        job = "바바리안",
        display = "준원 (바바리안)",
        maxHp = 145,
        maxMp = 45,
        atk = 25,
        spd = 11,
        scale = 1.10,
        passive = "BERSERK",
        evadeBonus = 0.0,
        skillName = "광폭 일격",
        skillDesc = "잃은 HP 비례 초강력 물리 강타 (저체력 ATK·SPD↑)",
        skillCost = 14,
        skillType = "BERSERK_STRIKE",
        skillMult = 1.75,
    },
    -- Active 2: 성민 (회피 탱커 · 탱커) — 높은 HP + 널널한 회피 타이밍 + 도발!
    {
        id = "seongmin",
        name = "성민",
        job = "회피 탱커",
        display = "성민 (회피 탱커)",
        maxHp = 185,
        maxMp = 50,
        atk = 19,
        spd = 10,
        scale = 1.06,
        passive = "EVADE_TANK",
        evadeBonus = 0.115,
        skillName = "도발",
        skillDesc = "2턴 적 어그로 집중 + 방어·회피 태세",
        skillCost = 12,
        skillType = "TAUNT",
        skillMult = 1.0,
    },
    -- Active 3: 종곤 (활 딜러 · 원거리 딜러) — 속사: 타이밍 맞추는 동안 무한 연사!
    {
        id = "jonggon",
        name = "종곤",
        job = "활 딜러",
        display = "종곤 (활 딜러)",
        maxHp = 110,
        maxMp = 55,
        atk = 22,
        spd = 15,
        scale = 0.96,
        passive = "SNIPER",
        evadeBonus = 0.02,
        skillName = "속사",
        skillDesc = "타이밍 성공 시 실패할 때까지 연속 화살 난사!",
        skillCost = 15,
        skillType = "RAPID_FIRE",
        skillMult = 0.68,
    },
    -- Reserve 1: 석원 (마법사 딜러 · 마법 딜러) — 주문: 제한시간 연속 QTE 캐스팅!
    {
        id = "seokwon",
        name = "석원",
        job = "마법사 딜러",
        display = "석원 (마법사)",
        maxHp = 105,
        maxMp = 75,
        atk = 22,
        spd = 12,
        scale = 0.98,
        passive = "ARCANE_QTE",
        evadeBonus = 0.0,
        skillName = "주문",
        skillDesc = "4.5초 연속 QTE! 많이 누를수록 주문 데미지 폭증",
        skillCost = 18,
        skillType = "MAGE_QTE",
        skillMult = 1.0,
    },
    -- Reserve 2: 승현 코치님 (소프트 스킬 서포터) — 소프트 스킬(2턴 타이밍 완화) + 상점 제출하세요(전체 힐)!
    {
        id = "seunghyun",
        name = "승현 코치님",
        job = "서포터",
        display = "승현 코치님 (서포터)",
        maxHp = 125,
        maxMp = 70,
        atk = 16,
        spd = 13,
        scale = 1.02,
        passive = "MORALE",
        evadeBonus = 0.02,
        skillName = "소프트 스킬",
        skillDesc = "팀 사기 UP! 2턴 동안 모든 타이밍 판정 대폭 완화",
        skillCost = 14,
        skillType = "SOFT_SKILL",
        skillMult = 1.0,
        skill2Name = "상점 제출하세요",
        skill2Desc = "파티 전체 회복 + 쓰러진 동료 부활",
        skill2Cost = 16,
        skill2Type = "HEAL_ALL",
        skill2Mult = 0.48,
    },
    -- Reserve 3: 정환 코치님 (소환사) — 수호령 소환: 3턴 간 전장 소환 + 매 공격 후 협동 추격!
    {
        id = "jeonghwan",
        name = "정환 코치님",
        job = "소환사",
        display = "정환 코치님 (소환사)",
        maxHp = 115,
        maxMp = 65,
        atk = 18,
        spd = 11,
        scale = 1.00,
        passive = "SUMMONER",
        evadeBonus = 0.01,
        skillName = "수호령 소환",
        skillDesc = "3턴 간 그림자 수호령 소환 + 매 공격 후 추가 협동타!",
        skillCost = 16,
        skillType = "SUMMON",
        skillMult = 1.15,
    },
}

local SOUNDS = {
    hit   = "Content/Sounds/Hit.wav",
    heavy = "Content/Sounds/AE86_BackfirePop.wav",
    step  = "Content/Sounds/Footstep_StoneL.flac",
    chime = "Content/Sounds/Footstep_StoneR.flac",
}

local INTRO_DIALOGUE = {
    {
        banner = "PROLOGUE · 정글 왕국 제4원정대",
        speaker = "기록관 · 카이 (성기사)",
        line1 = "서기 2026년, 크래프톤 정글 왕국에 어둠의 균열이 열렸습니다.",
        line2 = "Game Tech Lab 4기 Team 8 — 출전 3인(아론·세라·카이)과 대기 2인(리나·브람)이 집결했습니다.",
        camPos = FVector(-20.0, -9.5, 4.2),
        camTarget = FVector(-14.0, 1.0, 1.4),
    },
    {
        banner = "PROLOGUE · 신규 파티원 교체 출전 시스템",
        speaker = "암살자 · 리나 (대기 멤버)",
        line1 = "전투 중 화면 좌상단에서 '누구 턴인지' 확인하고, [5 / Q] 파티원 교체로 저나 브람을 투입하세요!",
        line2 = "체력이 낮거나 상성이 불리할 때 대기 파티원으로 교체하면 즉시 행동할 수 있습니다!",
        camPos = FVector(-8.5, -9.0, 4.8),
        camTarget = FVector(6.0, 0.0, 1.2),
    },
    {
        banner = "PROLOGUE · 타이밍 액션 커맨드",
        speaker = "버서커 · 브람 (대기 멤버)",
        line1 = "공격이나 스킬을 쓰면 타이밍 게이지가 나타난다! 황금 구간에 맞춰 SPACE나 클릭!",
        line2 = "PERFECT 판정으로 1.5배 데미지를 넣고, 동쪽 끝 '마왕의 제단' 보스를 박살내자!",
        camPos = FVector(16.0, -10.5, 5.5),
        camTarget = FVector(26.5, 0.0, 1.8),
    },
    {
        banner = "CHAPTER 1 · 출정",
        speaker = "원정대장 · 아론 (전사)",
        line1 = "모든 준비는 끝났다. The stage is set — 제4원정대, 지금 출정한다!",
        line2 = "조작법은 언제든 [F1]으로 확인할 수 있다. 먼저 마을 교관에게 가자!",
        camPos = FVector(-15.5, -6.5, 2.8),
        camTarget = FVector(-17.5, 0.0, 1.4),
    },
}

local ENDING_DIALOGUE = {
    {
        banner = "EPILOGUE · 어둠을 걷어낸 새벽",
        speaker = "원정대장 · 아론 (전사)",
        line1 = "심연의 군주가 마침내 쓰러졌다! 5명 모두의 교체 연계가 완벽했어!",
        line2 = "세라, 카이, 리나, 브람 — 제4원정대 모두 정말 수고했다!",
        camPos = FVector(20.5, -8.0, 3.8),
        camTarget = FVector(26.5, 0.0, 1.4),
    },
    {
        banner = "EPILOGUE · 정글 왕국의 평화",
        speaker = "암살자 · 리나",
        line1 = "적시에 대기 파티원으로 교체 투입한 전략이 보스 페이즈 2를 뚫어냈어요!",
        line2 = "이제 마을로 돌아가 승리의 축제를 즐깁시다!",
        camPos = FVector(-12.0, -9.5, 4.4),
        camTarget = FVector(-15.5, 2.0, 1.4),
    },
    {
        banner = "EPILOGUE · THE STAGE WAS OURS",
        speaker = "기록관 · 카이 (성기사)",
        line1 = "Hitori Engine 위에 써 내려간 Team 8의 JRPG 원정 기록 — 완결!",
        line2 = "이제 스태프롤과 최종 원정 스코어·랭크를 확인해 주세요.",
        camPos = FVector(-6.0, -13.0, 7.5),
        camTarget = FVector(4.0, 0.0, 1.2),
    },
}

local STAFF_ROLL_PAGES = {
    {
        header = "STAFF ROLL  ·  PROJECT",
        lines = {
            "정글 크로니클 : 제4원정대 (3인 출전 + 2인 교체 JRPG)",
            "KRAFTON JUNGLE  ·  Game Tech Lab 4기  ·  Team 8",
            "",
            "Powered by HITORI ENGINE",
            "Custom C++ Engine  +  Lua Scripting Prototype",
            "",
            "The stage is set. Let the game begin!",
        },
    },
    {
        header = "STAFF ROLL  ·  TEAM 8 CREDITS",
        lines = {
            "EXPEDITION MEMBERS  (Team 8)",
            TEAM_CREDITS.members[1].name .. "  —  " .. TEAM_CREDITS.members[1].role,
            TEAM_CREDITS.members[2].name .. "  —  " .. TEAM_CREDITS.members[2].role,
            TEAM_CREDITS.members[3].name .. "  —  " .. TEAM_CREDITS.members[3].role,
            TEAM_CREDITS.members[4].name .. "  —  " .. TEAM_CREDITS.members[4].role,
            "",
            "Game Tech Lab 4기  ·  Week 14 Final Showcase",
        },
    },
    {
        header = "STAFF ROLL  ·  ENGINE COMPONENTS USED",
        lines = {
            "HITORI ENGINE COMPONENTS SHOWCASE",
            "SkeletalMesh · AnimGraph · CharacterMovement · PathFollowing",
            "StaticMesh · BoxTrigger · Capsule · RotatingMovement",
            "Directional / Sky / Point Lights · ExponentialHeightFog",
            "CameraActor · ViewTargetBlend · CameraShake · Fade · HitStop",
            "ParticleSubUV · TextRender · AudioComponent · UserWidget UI",
            "Turn Queue UI · Reserve Party Substitution · Timing Action · Score",
        },
    },
    {
        header = "STAFF ROLL  ·  THANK YOU",
        lines = {
            "THANK YOU FOR PLAYING!",
            "",
            "KRAFTON JUNGLE  ·  Game Tech Lab 4기",
            "Team 8 — Hitori Engine JRPG Prototype",
            "",
            "잠시 후 최종 원정 결과와 랭크 화면으로 이동합니다...",
            "Press SPACE / ENTER or Click to view Result & Rank!",
        },
    },
}

local ENEMY_DB = {
    tutorial = {
        id = "tutorial",
        name = "훈련용 슬라임 스카우트 (튜토리얼)",
        maxHp = 130,
        atk = 14,
        gold = 100,
        scale = 0.88,
        isBoss = false,
        introMsg = "교관의 훈련용 모형 적이 나타났다! [5/Q]로 대기 파티원(리나·브람) 교체도 써보자!",
    },
    goblin = {
        id = "goblin",
        name = "정글 고블린 척후병",
        maxHp = 200,
        atk = 22,
        gold = 140,
        scale = 1.00,
        isBoss = false,
        actorName = "Enemy_Goblin",
        introMsg = "안개 속에서 정글 고블린 척후병이 덮쳐왔다!",
    },
    knight = {
        id = "knight",
        name = "어둠의 수문장 기사",
        maxHp = 285,
        atk = 30,
        gold = 220,
        scale = 1.20,
        isBoss = false,
        actorName = "Enemy_Knight",
        introMsg = "제단으로 향하는 길을 지키는 어둠의 수문장 기사가 검을 뽑았다!",
    },
    boss = {
        id = "boss",
        name = "심연의 군주 · 오버로드",
        maxHp = 560,
        atk = 38,
        gold = 600,
        scale = 1.65,
        isBoss = true,
        actorName = "Enemy_Boss",
        introMsg = "마왕의 제단이 진동한다! 최종 보스 '심연의 군주 · 오버로드' 강림!",
    },
}

-- Normalized screen rects for bulletproof mouse hover & click
local TITLE_BTN_RECTS = {
    { idx = 1, x0 = 0.11, y0 = 0.410, x1 = 0.44, y1 = 0.485 },
    { idx = 2, x0 = 0.11, y0 = 0.505, x1 = 0.44, y1 = 0.575 },
    { idx = 3, x0 = 0.11, y0 = 0.595, x1 = 0.44, y1 = 0.665 },
    { idx = 4, x0 = 0.11, y0 = 0.685, x1 = 0.44, y1 = 0.755 },
}

local FIELD_PARTY_RECTS = {
    { idx = 1, x0 = 0.028, y0 = 0.785, x1 = 0.196, y1 = 0.970 },
    { idx = 2, x0 = 0.203, y0 = 0.785, x1 = 0.371, y1 = 0.970 },
    { idx = 3, x0 = 0.378, y0 = 0.785, x1 = 0.546, y1 = 0.970 },
}

-- ============================================================================
-- 2. RUNTIME STATE & REFERENCES
-- ============================================================================
local State = "BOOT_SPLASH"
local HelpOpen = false
local InputLock = 0.0
local BootTimer = 0.0
local TitleOrbitAngle = 0.0
local TitleCursor = 1
local CreditsReturnState = "RESULT_RANK"
local CreditsPageIndex = 1
local CreditsPageTimer = 0.0
local ToastTimer = 0.0

local ActiveDialogue = nil
local DialogueIndex = 1
local DialogueOnFinish = nil
local DialogueSkippable = true

local Actors = {}
local SavedEnemyPositions = {}
local LockedPlayerPos = FVector(-18.0, 0.0, 1.2)
local PlayerStartPos = FVector(-18.0, 0.0, 1.2)
local BossGateCheckpointPos = FVector(15.2, -1.0, 1.2)

local UI = {}
local ActiveScreenWidget = nil
local HelpAttached = false

local PrevKeys = {}
local PrevMouseLeft = false
local WatchKeys = {
    "W", "A", "S", "D", "E", "H", "R", "T", "Q",
    "Up", "Down", "Left", "Right",
    "Enter", "Space", "Tab", "Backspace",
    "1", "2", "3", "4", "5",
    "F1", "F9",
    "LeftMouseButton",
}

local function UpdateInputEdges()
    local pressed = {}
    for _, k in ipairs(WatchKeys) do
        local down = IsInputKeyDown(k)
        pressed[k] = down and not (PrevKeys[k] or false)
        PrevKeys[k] = down
    end
    local mouseNow = IsLeftMouseButtonPressed()
    pressed["MouseClick"] = (mouseNow and not PrevMouseLeft) or pressed["LeftMouseButton"]
    PrevMouseLeft = mouseNow
    -- [Gamepad Extension Point]
    -- if IsGamepadButtonPressed("A") then pressed["Enter"] = true; pressed["Space"] = true end
    -- if IsGamepadButtonPressed("LB") or IsGamepadButtonPressed("RB") then pressed["Q"] = true end
    return pressed
end

local function GetNormalizedMouse()
    -- Call directly inside Lua function so sol::this_environment keeps the actor's _ENV (obj)!
    local mx, my = GetMousePosition()
    local vw, vh = GetViewportSize()
    if not mx or not my or not vw or not vh or vw <= 1 or vh <= 1 then
        return nil, nil
    end
    return mx / vw, my / vh
end

local function HitTestNormRects(rects, nx, ny)
    if not nx or not ny then return nil end
    for _, r in ipairs(rects) do
        if nx >= r.x0 and nx <= r.x1 and ny >= r.y0 and ny <= r.y1 then
            return r.idx
        end
    end
    return nil
end

-- ============================================================================
-- 3. 3-ACTIVE + 2-RESERVE PARTY ROSTER & RUN STATE
-- ============================================================================
local Run = {}
local Battle = {}

local function CloneHero(tpl)
    return {
        id = tpl.id,
        name = tpl.name,
        job = tpl.job,
        display = tpl.display,
        hp = tpl.maxHp,
        maxHp = tpl.maxHp,
        mp = tpl.maxMp,
        maxMp = tpl.maxMp,
        atk = tpl.atk,
        spd = tpl.spd or 10,
        scale = tpl.scale,
        passive = tpl.passive,
        evadeBonus = tpl.evadeBonus or 0.0,
        skillName = tpl.skillName,
        skillDesc = tpl.skillDesc,
        skillCost = tpl.skillCost,
        skillType = tpl.skillType,
        skillMult = tpl.skillMult,
        skill2Name = tpl.skill2Name,
        skill2Desc = tpl.skill2Desc,
        skill2Cost = tpl.skill2Cost,
        skill2Type = tpl.skill2Type,
        skill2Mult = tpl.skill2Mult,
        guarding = false,
        acted = false,
    }
end

-- Dynamic effective ATK & SPD (준원 바바리안: 체력이 낮을수록 공격력 & 스피드 UP!)
local function GetHeroEffectiveAtk(m)
    if not m then return 10 end
    if m.passive == "BERSERK" and m.maxHp > 0 then
        local missing = math.max(0.0, 1.0 - (m.hp / m.maxHp))
        return math.floor(m.atk * (1.0 + missing * 0.85) + 0.5)
    end
    return m.atk
end

local function GetHeroEffectiveSpd(m)
    if not m then return 10 end
    local base = m.spd or 10
    if m.passive == "BERSERK" and m.maxHp > 0 then
        local missing = math.max(0.0, 1.0 - (m.hp / m.maxHp))
        return math.floor(base * (1.0 + missing * 1.10) + 0.5)
    end
    return base
end

local function ForEachAllHeroes(fn)
    if not Run.party then return end
    for _, m in ipairs(Run.party) do fn(m) end
    for _, m in ipairs(Run.reserve) do fn(m) end
end

local function ApplyFieldLeaderVisual()
    if not Actors.Player or not Actors.Player:IsValid() then return end
    local leader = Run.party and Run.party[Run.leaderIndex]
    if not leader then return end
    local s = 0.01 * leader.scale
    pcall(function()
        Actors.Player:SetComponentRelativeScale("SkeletalMeshComponent", FVector(s, s, s))
    end)
end

local function SyncBattleSlotActorScale(slotIdx)
    local m = Run.party and Run.party[slotIdx]
    local actor = Actors[SLOT_ACTORS[slotIdx]]
    if not m or not actor or not actor:IsValid() then return end
    local s = 0.01 * m.scale
    pcall(function()
        actor:SetComponentRelativeScale("USkeletalMeshComponent", FVector(s, s, s))
    end)
    local g = actor:GetAnimGraph()
    if g then
        g:SetBool("IsDead", m.hp <= 0)
        g:SetBool("IsGuarding", m.guarding)
    end
end

local function ResetRunState()
    local activeParty = {
        CloneHero(ROSTER_TEMPLATE[1]),
        CloneHero(ROSTER_TEMPLATE[2]),
        CloneHero(ROSTER_TEMPLATE[3]),
    }
    local reserveParty = {
        CloneHero(ROSTER_TEMPLATE[4]),
        CloneHero(ROSTER_TEMPLATE[5]),
        CloneHero(ROSTER_TEMPLATE[6]),
    }

    Run = {
        level = 1,
        leaderIndex = 1,
        party = activeParty,      -- 3 Active Playable Slots
        reserve = reserveParty,   -- 3 Reserve Bench Members (for Substitution!)
        potions = 3,
        gold = 0,
        elapsedTime = 0.0,
        totalTurns = 0,
        totalDamageTaken = 0,
        perfectHits = 0,
        greatHits = 0,
        enemiesDefeated = 0,
        tutorialDone = false,
        chestOpened = false,
        saveActivated = false,
        checkpointName = "정글 마을",
        checkpointPos = FVector(-18.0, 0.0, 1.2),
        defeated = {},
        lastBattleId = "tutorial",
        encounterCooldown = 0.0,
    }

    for _, key in ipairs({ "Enemy_Goblin", "Enemy_Knight", "Enemy_Boss" }) do
        local a = Actors[key]
        if a and a:IsValid() and SavedEnemyPositions[key] then
            a.Location = SavedEnemyPositions[key]
            local g = a:GetAnimGraph()
            if g then g:SetBool("IsDefeated", false) end
        end
    end

    if Actors.Prop_ChestBeacon and Actors.Prop_ChestBeacon:IsValid() then
        Actors.Prop_ChestBeacon.Location = FVector(4.5, 6.5, 1.45)
    end

    if Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        Actors.Player.Location = PlayerStartPos
        LockedPlayerPos = PlayerStartPos
    end
    ApplyFieldLeaderVisual()
end

-- ============================================================================
-- 4. HELPER UTILITIES & CLEAN VIEWPORT MANAGEMENT
-- ============================================================================
local function SafePlaySound(path, vol, pitch)
    pcall(function() PlaySound2D(path, vol or 0.7, pitch or 1.0) end)
end

local function SafePlayVFX(actor, loc, scale)
    if not actor or not actor:IsValid() then return end
    if loc then actor.Location = loc end
    pcall(function() actor:PlayParticle(scale or 1.2) end)
end

local function AimCamera(cam, pos, target)
    if not cam or not cam:IsValid() then return end
    cam.Location = pos
    local dir = target - pos
    if dir:Length() > 0.001 then
        local rot = FRotator(0, 0, 0)
        rot:LookDirection(dir:Normalize())
        cam.Rotation = rot
    end
end

local function Dist2D(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function FormatTime(sec)
    local s = math.max(0, math.floor(sec))
    return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function SetChildText(root, name, txt)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w:SetText(txt) end
end

local function SetChildVisible(root, name, visible)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w.Visible = visible end
end

local function SetChildSlider(root, name, val)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w:SetValue(math.max(0.0, math.min(1.0, val))) end
end

local function ShowOnlyScreen(widget, zOrder)
    if ActiveScreenWidget and ActiveScreenWidget:IsValid() and ActiveScreenWidget ~= widget then
        ActiveScreenWidget:RemoveFromViewport()
    end
    ActiveScreenWidget = widget
    if widget and widget:IsValid() then
        widget:AddToViewport(zOrder or 15)
        widget.Visible = true
    end
end

local function ShowToast(msg, duration)
    ToastTimer = duration or 3.4
    SetChildText(UI.FieldHUD, "ToastText", msg)
    SetChildVisible(UI.FieldHUD, "ToastPanel", true)
end

local function SetBattleAnim(actor, boolName, val)
    if not actor or not actor:IsValid() then return end
    local g = actor:GetAnimGraph()
    if g then g:SetBool(boolName, val) end
end

local function ComputeScoreBreakdown()
    local timeScore = math.max(0, 2000 - math.floor(Run.elapsedTime * 5))
    local turnScore = math.max(0, 1800 - Run.totalTurns * 30)
    local dmgPenalty = math.floor(Run.totalDamageTaken * 1.5)
    local perfectBonus = Run.perfectHits * 180
    local goldBonus = Run.gold
    local total = math.max(100, timeScore + turnScore - dmgPenalty + perfectBonus + goldBonus)

    local rank, rankTitle = "B", "용감한 정글 도전자"
    if total >= 3400 then
        rank, rankTitle = "S", "전설의 제4원정대"
    elseif total >= 2400 then
        rank, rankTitle = "A", "정예 정글 원정대"
    end
    return {
        timeScore = timeScore,
        turnScore = turnScore,
        dmgPenalty = dmgPenalty,
        perfectBonus = perfectBonus,
        goldBonus = goldBonus,
        total = total,
        rank = rank,
        rankTitle = rankTitle,
    }
end

-- ============================================================================
-- 5. STATE TRANSITIONS
-- ============================================================================
local EnterBootSplash, EnterTitle, EnterIntroCutscene, EnterField
local StartDialogue, StartBattle, EnterGameOver, EnterEndingCutscene
local EnterStaffRoll, EnterResultScreen, ToggleHelp, WarpToBossArea

local function UpdateTitleMenuHighlights()
    local labels = {
        { "LblNewGame",   "새 게임 시작  (New Game)" },
        { "LblHowToPlay", "조작 방법  (How to Play · F1)" },
        { "LblCredits",   "제작진  (Credits)" },
        { "LblQuit",      "부트 화면 / 종료 안내  (ESC 종료)" },
    }
    for i, item in ipairs(labels) do
        local prefix = (i == TitleCursor) and "▶  " or "   "
        SetChildText(UI.Title, item[1], prefix .. item[2])
    end

    local best = math.floor(GetGameValue("JRPG_BestScore", 0))
    if best > 0 then
        SetChildText(UI.Title, "TitleBestScore", string.format("최고 원정 스코어:  %d pts", best))
    else
        SetChildText(UI.Title, "TitleBestScore", "최고 원정 스코어:  기록 없음 (첫 도전을 시작하세요!)")
    end
end

local function ActivateTitleOption(idx)
    if State ~= "TITLE" or HelpOpen or InputLock > 0 then return end
    TitleCursor = idx
    UpdateTitleMenuHighlights()
    InputLock = 0.25
    SafePlaySound(SOUNDS.chime, 0.65, 1.2)
    if idx == 1 then
        EnterIntroCutscene()
    elseif idx == 2 then
        ToggleHelp(true)
    elseif idx == 3 then
        EnterStaffRoll("TITLE")
    elseif idx == 4 then
        EnterBootSplash()
    end
end

EnterBootSplash = function()
    State = "BOOT_SPLASH"
    BootTimer = 0.0
    InputLock = 0.25
    ShowOnlyScreen(UI.Boot, 15)
    SetMouseCursorVisible(true)
    if Actors.TitleCamera then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.0, "Linear", 1.0)
    end
    StartCameraFade(1.0, 0.0, 0.8, 0.0, 0.0, 0.0, false)
end

EnterTitle = function()
    State = "TITLE"
    InputLock = 0.25
    TitleCursor = 1
    ShowOnlyScreen(UI.Title, 15)
    SetMouseCursorVisible(true)
    UpdateTitleMenuHighlights()
    if Actors.TitleCamera then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.6, "EaseInOut", 2.0)
    end
    StartCameraFade(0.6, 0.0, 0.45, 0.0, 0.0, 0.0, false)
    pcall(function() obj:PlayAudio() end)
end

local function ShowCurrentDialogueBeat()
    local beat = ActiveDialogue and ActiveDialogue[DialogueIndex]
    if not beat then
        if DialogueOnFinish then DialogueOnFinish() end
        return
    end
    SetChildText(UI.Dialogue, "SceneBanner", beat.banner or "DIALOGUE")
    SetChildText(UI.Dialogue, "SpeakerName", beat.speaker or "원정대")
    SetChildText(UI.Dialogue, "DialogueLine1", beat.line1 or "")
    SetChildText(UI.Dialogue, "DialogueLine2", beat.line2 or "")
    local more = DialogueIndex < #ActiveDialogue
    SetChildText(UI.Dialogue, "NextPrompt",
        more and string.format("(%d/%d) [Space / Enter / 클릭] 다음 ▶", DialogueIndex, #ActiveDialogue)
             or  string.format("(%d/%d) [Space / Enter / 클릭] 완료 ▶", DialogueIndex, #ActiveDialogue))
    if beat.camPos and beat.camTarget and Actors.CutsceneCamera then
        AimCamera(Actors.CutsceneCamera, beat.camPos, beat.camTarget)
        SetViewTargetWithBlend(Actors.CutsceneCamera, 0.55, "EaseInOut", 2.0)
    end
end

StartDialogue = function(lines, skippable, onFinish)
    ActiveDialogue = lines
    DialogueIndex = 1
    DialogueSkippable = skippable
    DialogueOnFinish = onFinish
    InputLock = 0.22
    ShowOnlyScreen(UI.Dialogue, 20)
    SetChildVisible(UI.Dialogue, "BtnSkip", skippable)
    ShowCurrentDialogueBeat()
end

local function AdvanceDialogue()
    if not ActiveDialogue then return end
    SafePlaySound(SOUNDS.step, 0.35, 1.35)
    DialogueIndex = DialogueIndex + 1
    if DialogueIndex > #ActiveDialogue then
        local cb = DialogueOnFinish
        ActiveDialogue = nil
        DialogueOnFinish = nil
        if cb then cb() end
    else
        ShowCurrentDialogueBeat()
        InputLock = 0.18
    end
end

local function SkipDialogue()
    if not DialogueSkippable or not ActiveDialogue then return end
    local cb = DialogueOnFinish
    ActiveDialogue = nil
    DialogueOnFinish = nil
    SafePlaySound(SOUNDS.chime, 0.45, 1.2)
    if cb then cb() end
end

EnterIntroCutscene = function()
    ResetRunState()
    State = "INTRO_CUTSCENE"
    StartCameraFade(0.8, 0.0, 0.5, 0.0, 0.0, 0.0, false)
    StartDialogue(INTRO_DIALOGUE, true, function()
        EnterField(true)
    end)
end

EnterEndingCutscene = function()
    State = "ENDING_CUTSCENE"
    StartCameraFade(0.8, 0.0, 0.6, 1.0, 0.96, 0.85, false)
    StartDialogue(ENDING_DIALOGUE, true, function()
        EnterStaffRoll("RESULT_RANK")
    end)
end

EnterField = function(showWelcomeToast)
    State = "FIELD"
    InputLock = 0.20
    ShowOnlyScreen(UI.FieldHUD, 10)
    SetMouseCursorVisible(true)
    if Actors.Player and Actors.Player:IsValid() then
        LockedPlayerPos = Actors.Player.Location
        SetViewTargetWithBlend(Actors.Player, 0.55, "EaseInOut", 2.0)
    end
    ApplyFieldLeaderVisual()
    if showWelcomeToast then
        ShowToast("마을 교관 NPC에게 [E]로 튜토리얼 전투 시작! ([Q] 대기 파티원 교체)", 4.8)
    end
end

ToggleHelp = function(forceState)
    local nextOpen = (forceState ~= nil) and forceState or (not HelpOpen)
    HelpOpen = nextOpen
    if UI.Help and UI.Help:IsValid() then
        if HelpOpen and not HelpAttached then
            UI.Help:AddToViewport(50)
            UI.Help.Visible = true
            HelpAttached = true
        elseif not HelpOpen and HelpAttached then
            UI.Help:RemoveFromViewport()
            HelpAttached = false
        end
    end
    InputLock = 0.18
    SafePlaySound(SOUNDS.step, 0.35, HelpOpen and 1.25 or 0.9)
end

-- Field: Select active slot (1..3)
local function SelectFieldSlot(idx)
    if State ~= "FIELD" or HelpOpen then return end
    local m = Run.party[idx]
    if not m then return end
    if Run.leaderIndex == idx then
        -- Clicking an already selected slot swaps it with Reserve #1 right away!
        local outgoing = Run.party[idx]
        local incoming = Run.reserve[1]
        if incoming then
            Run.party[idx] = incoming
            for r = 1, #Run.reserve - 1 do
                Run.reserve[r] = Run.reserve[r + 1]
            end
            Run.reserve[#Run.reserve] = outgoing
            ApplyFieldLeaderVisual()
            SafePlaySound(SOUNDS.chime, 0.65, 1.3)
            if Actors.Player and Actors.Player:IsValid() then
                SafePlayVFX(Actors.FieldVFX, Actors.Player.Location + FVector(0, 0, 0.5), 1.5)
            end
            ShowToast(string.format("🔄 파티원 교체! [%s] → 대기  /  [%s] 출전 합류!", outgoing.display, incoming.display), 3.4)
        end
        return
    end
    Run.leaderIndex = idx
    ApplyFieldLeaderVisual()
    SafePlaySound(SOUNDS.step, 0.45, 1.2)
    ShowToast(string.format("슬롯 %d 선택: %s  ([Q] 또는 다시 클릭하면 대기 파티원과 교체!)", idx, m.display), 2.8)
end

-- Field: [Q] Swap currently selected slot with Reserve #1 (rotating 3-person bench!)
local function SwapFieldSlotWithReserve()
    if State ~= "FIELD" or HelpOpen then return end
    local idx = Run.leaderIndex or 1
    local outgoing = Run.party[idx]
    local incoming = Run.reserve[1]
    if not outgoing or not incoming then return end
    Run.party[idx] = incoming
    for r = 1, #Run.reserve - 1 do
        Run.reserve[r] = Run.reserve[r + 1]
    end
    Run.reserve[#Run.reserve] = outgoing
    ApplyFieldLeaderVisual()
    SafePlaySound(SOUNDS.chime, 0.65, 1.3)
    if Actors.Player and Actors.Player:IsValid() then
        SafePlayVFX(Actors.FieldVFX, Actors.Player.Location + FVector(0, 0, 0.5), 1.5)
    end
    ShowToast(string.format("🔄 파티원 교체! [%s] → 대기  /  [%s] 출전 합류!", outgoing.display, incoming.display), 3.4)
end

WarpToBossArea = function()
    if State ~= "FIELD" then return end
    if not Actors.Player or not Actors.Player:IsValid() then return end
    Run.level = math.max(Run.level, 3)
    ForEachAllHeroes(function(m)
        m.maxHp = m.maxHp + 35
        m.hp = m.maxHp
        m.maxMp = m.maxMp + 15
        m.mp = m.maxMp
        m.atk = m.atk + 9
    end)
    Run.potions = math.max(Run.potions, 4)
    Run.saveActivated = true
    Run.checkpointName = "보스방 앞 세이브 크리스탈"
    Run.checkpointPos = BossGateCheckpointPos

    Actors.Player:StopPathFollowing()
    Actors.Player.Location = FVector(16.2, 0.0, 1.2)
    LockedPlayerPos = Actors.Player.Location
    SafePlaySound(SOUNDS.chime, 0.6, 1.3)
    SafePlayVFX(Actors.FieldVFX, FVector(16.2, 0.0, 1.5), 1.6)
    StartCameraFade(0.7, 0.0, 0.4, 0.4, 0.1, 0.6, false)
    ShowToast("[시연 워프] 5인 로스터 전원 Lv.3 보스전 세팅 완료! 동쪽 제단으로 진입하세요!", 4.2)
end

-- ============================================================================
-- 6. BATTLE SYSTEM: 6-HERO EXPEDITION 33 COMBAT + QTE + EVADE + SWAP MOTIONS
-- ============================================================================
local BattleEnemyBasePos = FVector(1.20, -35.35, 0.0)
local BattleEnemyBaseYaw = 195.0

-- Rear-angle behind-party battle cameras looking past the heroes toward the looming enemy
local BattleCamIntroStartPos    = FVector(-9.80, -36.90, 2.60)
local BattleCamIntroStartTarget = FVector(1.20,  -35.35, 0.85)
local BattleCamDefaultPos       = FVector(-8.50, -36.55, 2.30)
local BattleCamDefaultTarget    = FVector(1.20,  -35.35, 0.72)

local BattleSlotCamOffsets = {
    FVector(0.35, -0.15, -0.05),
    FVector(0.25, -0.65, -0.05),
    FVector(0.25,  0.55, -0.05),
}

local QTE_KEY_POOL = {
    { key = "W",     label = "[ W ]" },
    { key = "A",     label = "[ A ]" },
    { key = "S",     label = "[ S ]" },
    { key = "D",     label = "[ D ]" },
    { key = "Q",     label = "[ Q ]" },
    { key = "E",     label = "[ E ]" },
    { key = "Space", label = "[ SPACE ]" },
}

local function GetBattleChoiceCam(slotIdx)
    local off = BattleSlotCamOffsets[slotIdx or 1] or FVector(0, 0, 0)
    return BattleCamDefaultPos + off, BattleCamDefaultTarget
end

local function Dir2DToEnemy(fromPos)
    local dx = BattleEnemyBasePos.x - fromPos.x
    local dy = BattleEnemyBasePos.y - fromPos.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return FVector(1, 0, 0) end
    return FVector(dx / len, dy / len, 0.0)
end

local function GetSlotActor(slotIdx)
    return Actors[SLOT_ACTORS[slotIdx]]
end

local function GetActiveHero()
    return Run.party[Battle.activeSlot or 1]
end

local function GetAliveActiveSlots()
    local out = {}
    for i = 1, 3 do
        if Run.party[i] and Run.party[i].hp > 0 then table.insert(out, i) end
    end
    return out
end

local function HasAnyAliveReserve()
    for _, m in ipairs(Run.reserve) do
        if m.hp > 0 then return true end
    end
    return false
end

-- Speed-sorted turn order (준원 바바리안은 체력이 낮을수록 SPD가 급상승해 턴 순서가 앞당겨짐!)
local function GetSortedTurnSlots()
    local slots = { 1, 2, 3 }
    table.sort(slots, function(a, b)
        local ma, mb = Run.party[a], Run.party[b]
        local sa = GetHeroEffectiveSpd(ma)
        local sb = GetHeroEffectiveSpd(mb)
        if sa ~= sb then return sa > sb end
        return a < b
    end)
    return slots
end

local function FindNextUnactedAliveSlot()
    local order = GetSortedTurnSlots()
    for _, i in ipairs(order) do
        local m = Run.party[i]
        if m and m.hp > 0 and not m.acted then
            return i
        end
    end
    return nil
end

local function SyncSummonActorVisual()
    local sActor = Actors.BattleSummon
    if not sActor or not sActor:IsValid() then return end
    if Battle.summonTurns and Battle.summonTurns > 0 then
        sActor.Location = SUMMON_POS
        sActor.Rotation = FRotator(0, SUMMON_YAW, 0)
        SetBattleAnim(sActor, "IsDead", false)
    else
        sActor.Location = FVector(SUMMON_POS.x, SUMMON_POS.y, -30.0)
    end
end

local function SetTimingZoneVisual(useWide)
    SetChildVisible(UI.Battle, "TimingGreatZone", not useWide)
    SetChildVisible(UI.Battle, "TimingPerfectZone", not useWide)
    SetChildVisible(UI.Battle, "TimingGreatZoneWide", useWide)
    SetChildVisible(UI.Battle, "TimingPerfectZoneWide", useWide)
end

local function PositionBattleTurnMarker(isEnemyTurn, hideMarker)
    local marker = Actors.BattleTurnMarker
    local light = Actors.BattleTurnLight
    local targetPos

    for i = 1, 3 do
        local m = Run.party[i]
        local a = GetSlotActor(i)
        if a and a:IsValid() then
            local stepFwd = (not hideMarker and not isEnemyTurn and i == Battle.activeSlot and m and m.hp > 0) and 0.55 or 0.0
            local dir = Dir2DToEnemy(SLOT_POSITIONS[i])
            a.Location = SLOT_POSITIONS[i] + FVector(dir.x * stepFwd, dir.y * stepFwd, 0.0)
            a.Rotation = FRotator(0, SLOT_YAWS[i] or 0.0, 0)
        end
    end
    SyncSummonActorVisual()

    if hideMarker then
        if marker and marker:IsValid() then marker.Location = FVector(0, -36, -20.0) end
        if light and light:IsValid() then light.Location = BattleEnemyBasePos + FVector(-1.2, 0.0, 3.6) end
        return
    end

    if isEnemyTurn then
        targetPos = BattleEnemyBasePos + FVector(0, 0, (Battle.enemy and Battle.enemy.isBoss) and 3.8 or 2.8)
    else
        local slot = Battle.activeSlot or 1
        local base = SLOT_POSITIONS[slot]
        local dir = Dir2DToEnemy(base)
        targetPos = base + FVector(dir.x * 0.55, dir.y * 0.55, 2.75)
    end

    if marker and marker:IsValid() then marker.Location = targetPos end
    if light and light:IsValid() then light.Location = targetPos + FVector(0, 0, 0.5) end
end

local function RefreshSwapPanelUI()
    local active = GetActiveHero()
    if not active then return end
    SetChildText(UI.Battle, "SwapTitle", "파티원 교체 — 새로 투입할 대기 멤버 선택 (1~3 / 클릭)")
    SetChildText(UI.Battle, "SwapSubTitle",
        string.format("현재 출전 [%s] 퇴장 모션  ↔  신규 멤버 돌진 투입 (즉시 행동 가능!)", active.display))

    for r = 1, 3 do
        local res = Run.reserve[r]
        if res then
            local stateTag = (res.hp <= 0) and " (불능)" or " 투입!"
            SetChildText(UI.Battle, "SwapResName" .. r, string.format("[%d] %s%s", r, res.display, stateTag))
            local skillSummary = res.skill2Name
                and string.format("%s / %s", res.skillName, res.skill2Name)
                or  string.format("%s (%s)", res.skillName, res.skillDesc)
            SetChildText(UI.Battle, "SwapResSkill" .. r, skillSummary)
            SetChildText(UI.Battle, "SwapResHpText" .. r,
                string.format("HP %d/%d | ATK %d | SPD %d", res.hp, res.maxHp, GetHeroEffectiveAtk(res), GetHeroEffectiveSpd(res)))
            SetChildSlider(UI.Battle, "SwapResHpBar" .. r, res.hp / math.max(1, res.maxHp))
            SetChildText(UI.Battle, "SwapResMpText" .. r, string.format("MP %d / %d", res.mp, res.maxMp))
            SetChildSlider(UI.Battle, "SwapResMpBar" .. r, res.mp / math.max(1, res.maxMp))
        end
    end
end

local function RefreshBattleUI()
    local e = Battle.enemy
    if not e then return end
    local active = GetActiveHero()
    local isIntro = (Battle.subState == "INTRO")
    local isEnemyTurn = (Battle.subState == "ENEMY_ACTION" or Battle.subState == "PRE_ENEMY"
        or Battle.subState == "ENEMY_EVADE_INPUT" or Battle.subState == "BOSS_PHASE2")

    local showCombatHud = not isIntro
    SetChildVisible(UI.Battle, "TurnOrderPanel", showCombatHud)
    SetChildVisible(UI.Battle, "BattleLogPanel", showCombatHud)
    SetChildVisible(UI.Battle, "EnemyHpText", showCombatHud)
    SetChildVisible(UI.Battle, "EnemyIntentText", showCombatHud)

    -- Active Party Buff / Taunt / Summon Status Strip
    local buffTags = {}
    if Battle.softSkillTurns and Battle.softSkillTurns > 0 then
        table.insert(buffTags, string.format("✨ 소프트 스킬 (타이밍 완화 · %d턴)", Battle.softSkillTurns))
    end
    if Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot then
        local tm = Run.party[Battle.tauntSlot]
        if tm and tm.hp > 0 then
            table.insert(buffTags, string.format("🛡 %s 도발 집중 (%d턴)", tm.name, Battle.tauntTurns))
        end
    end
    if Battle.summonTurns and Battle.summonTurns > 0 then
        table.insert(buffTags, string.format("👻 수호령 소환 Lv.%d (%d턴 · 협동 추격)", Battle.summonPower or 1, Battle.summonTurns))
    end
    if showCombatHud and #buffTags > 0 then
        SetChildText(UI.Battle, "BattleBuffText", table.concat(buffTags, "   |   "))
        SetChildVisible(UI.Battle, "BattleBuffText", true)
    else
        SetChildVisible(UI.Battle, "BattleBuffText", false)
    end

    -- 1. Top-Left Speed-Sorted Turn Order Strip
    local reserveList = {}
    for _, rm in ipairs(Run.reserve) do table.insert(reserveList, rm.name) end
    if isEnemyTurn then
        SetChildText(UI.Battle, "ActiveTurnTitle", "ENEMY TURN · " .. e.name)
        SetChildText(UI.Battle, "TurnSwapHint", "적의 행동 차례 · 회피 타이밍 준비!")
    elseif active then
        local remain = 0
        for i = 1, 3 do
            if Run.party[i].hp > 0 and not Run.party[i].acted then remain = remain + 1 end
        end
        SetChildText(UI.Battle, "ActiveTurnTitle",
            string.format("CURRENT TURN · %s (%d)", active.name, remain))
        SetChildText(UI.Battle, "TurnSwapHint", "[5/Q] 교체: " .. table.concat(reserveList, "·"))
    end

    local turnOrder = GetSortedTurnSlots()
    for qIdx, slotIdx in ipairs(turnOrder) do
        local m = Run.party[slotIdx]
        local isCurrent = (not isIntro) and (not isEnemyTurn) and (slotIdx == Battle.activeSlot) and (m.hp > 0)
        local spdNow = GetHeroEffectiveSpd(m)
        local badgeTxt
        if m.hp <= 0 then
            badgeTxt = "✖ " .. m.name
        elseif isCurrent then
            badgeTxt = string.format("▶ %s (SPD %d)", m.name, spdNow)
        elseif m.acted then
            badgeTxt = "✔ " .. m.name
        else
            badgeTxt = string.format("%d. %s (SPD %d)", qIdx, m.name, spdNow)
        end
        SetChildText(UI.Battle, "TurnQueueTxt" .. qIdx, badgeTxt)
        SetChildVisible(UI.Battle, "TurnQueueActive" .. qIdx, isCurrent)
    end
    SetChildText(UI.Battle, "TurnQueueTxt4", isEnemyTurn and "▶ 적 턴" or "적 대기")
    SetChildVisible(UI.Battle, "TurnQueueActive4", isEnemyTurn)

    -- 2. Top-Center Sleek Crimson Enemy / Boss HP Bar & Name
    local phaseTag = ""
    if e.isBoss and Battle.bossPhase == 2 then
        phaseTag = " · 광폭화"
    end
    SetChildText(UI.Battle, "EnemyName", e.name .. phaseTag)
    SetChildText(UI.Battle, "EnemyHpText", string.format("HP  %d / %d", Battle.enemyHp, e.maxHp))
    SetChildSlider(UI.Battle, "EnemyHpBar", Battle.enemyHp / math.max(1, e.maxHp))

    local intentText = string.format("ROUND %d  ·  전투 태세", Battle.round)
    if Battle.enemyCharged then
        intentText = "⚠ 전체 강공격 예고 · 회피/방어 준비!"
    elseif e.isBoss and Battle.bossPhase == 2 then
        intentText = string.format("ROUND %d  ·  PHASE 2", Battle.round)
    end
    SetChildText(UI.Battle, "EnemyIntentText", intentText)

    -- 3. Bottom-Left Subtle Log Whisper
    SetChildText(UI.Battle, "LogLine1", Battle.log1 or "")
    SetChildText(UI.Battle, "LogLine2", Battle.log2 or "")

    -- 4. Bottom-Right Expedition 33 Party Cards (Silhouettes, Crimson HP, Blue AP Diamond & Pips)
    for i = 1, 3 do
        local m = Run.party[i]
        local isCurrent = (not isIntro) and (not isEnemyTurn) and (i == Battle.activeSlot) and (m.hp > 0)
        SetChildText(UI.Battle, "PartyName" .. i, m.name)
        SetChildVisible(UI.Battle, "PartyActiveBar" .. i, isCurrent)

        for _, hid in ipairs(HERO_PORTRAIT_IDS) do
            SetChildVisible(UI.Battle, "Portrait" .. i .. "_" .. hid, m.id == hid)
        end

        local statusStr
        if m.hp <= 0 then
            statusStr = "전투불능"
        elseif isIntro then
            statusStr = m.job
        elseif m.passive == "BERSERK" and m.hp < m.maxHp then
            local furyPct = math.floor((1.0 - m.hp / math.max(1, m.maxHp)) * 85 + 0.5)
            statusStr = string.format("광기 +%d%%", furyPct)
        elseif Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot == i then
            statusStr = "도발 집중"
        elseif isCurrent then
            statusStr = "현재 턴"
        elseif m.acted then
            statusStr = m.guarding and "방어 중" or "행동 완료"
        else
            statusStr = m.job
        end
        SetChildText(UI.Battle, "PartyStatus" .. i, statusStr)
        SetChildText(UI.Battle, "PartyHpText" .. i, string.format("%d/%d", m.hp, m.maxHp))
        SetChildSlider(UI.Battle, "PartyHpBar" .. i, m.hp / math.max(1, m.maxHp))
        SetChildText(UI.Battle, "PartyMpText" .. i, string.format("%d/%d", m.mp, m.maxMp))

        local skillCost = math.max(1, m.skillCost or 15)
        local apCharges = math.min(5, math.max(0, math.floor(m.mp / skillCost)))
        if m.hp <= 0 then apCharges = 0 end
        SetChildText(UI.Battle, "PartyApNum" .. i, tostring(apCharges))
        for p = 1, 5 do
            SetChildVisible(UI.Battle, string.format("PartyPip%d_%d_On", i, p), p <= apCharges)
        end
    end

    -- 5. Bottom-Left Minimalist Command Menu tailored to Active Hero
    if active then
        local effAtk = GetHeroEffectiveAtk(active)
        local effSpd = GetHeroEffectiveSpd(active)
        if active.passive == "BERSERK" then
            SetChildText(UI.Battle, "CommandTitle",
                string.format("%s (%s) · ATK %d / SPD %d", active.name, active.job, effAtk, effSpd))
        else
            SetChildText(UI.Battle, "CommandTitle",
                string.format("%s (%s)  ·  COMMAND", active.name, active.job))
        end
        SetChildText(UI.Battle, "LblSkill",
            string.format("[2]  %s  (MP %d)", active.skillName, active.skillCost))

        -- 2nd Skill button (승현 코치님: [E] 상점 제출하세요 · 전체 힐!)
        if active.skill2Name then
            SetChildVisible(UI.Battle, "BtnSkill2", true)
            SetChildText(UI.Battle, "LblSkill2",
                string.format("[E]  %s  (MP %d)", active.skill2Name, active.skill2Cost or 16))
        else
            SetChildVisible(UI.Battle, "BtnSkill2", false)
        end

        SetChildText(UI.Battle, "LblPotion",
            string.format("[4]  포션  (남은 수량: %d)", Run.potions))
        SetChildText(UI.Battle, "LblSwitch",
            string.format("[5 / Q]  파티원 교체  (대기 %d인)", #Run.reserve))
    end
end

local function SetBattleBanner(txt, duration)
    if txt and txt ~= "" then
        SetChildText(UI.Battle, "BattleBanner", txt)
        SetChildVisible(UI.Battle, "BannerPanel", true)
        Battle.bannerTimer = duration or 1.4
    else
        SetChildVisible(UI.Battle, "BannerPanel", false)
        Battle.bannerTimer = 0
    end
end

local function BeginPlayerChoice(showCutIn)
    Battle.subState = "PLAYER_CHOICE"
    local active = GetActiveHero()
    if active then
        active.guarding = false
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", false)
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", false)
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsRunning", false)
    end
    SetChildVisible(UI.Battle, "CommandPanel", true)
    SetChildVisible(UI.Battle, "TimingPanel", false)
    SetChildVisible(UI.Battle, "QtePanel", false)
    SetChildVisible(UI.Battle, "SwapPanel", false)
    PositionBattleTurnMarker(false, false)
    local camPos, camTgt = GetBattleChoiceCam(Battle.activeSlot)
    AimCamera(Actors.BattleCamera, camPos, camTgt)
    if showCutIn and active then
        SetBattleBanner(active.display .. "의 턴", 0.85)
    end
    RefreshBattleUI()
end

local function OpenReserveSwapMenu()
    if State ~= "BATTLE" or Battle.subState ~= "PLAYER_CHOICE" or HelpOpen then return end
    Battle.subState = "SWAP_MENU"
    InputLock = 0.16
    SetChildVisible(UI.Battle, "CommandPanel", false)
    SetChildVisible(UI.Battle, "SwapPanel", true)
    RefreshSwapPanelUI()
    SafePlaySound(SOUNDS.step, 0.4, 1.2)
end

local function CloseReserveSwapMenu()
    if State ~= "BATTLE" or Battle.subState ~= "SWAP_MENU" then return end
    Battle.subState = "PLAYER_CHOICE"
    InputLock = 0.16
    SetChildVisible(UI.Battle, "SwapPanel", false)
    SetChildVisible(UI.Battle, "CommandPanel", true)
    SafePlaySound(SOUNDS.step, 0.35, 0.9)
end

-- Party Substitution WITH Exit (SWAP_OUT) & Entry (SWAP_IN) 3D Motions!
local function ConfirmReserveSwap(reserveIdx)
    if State ~= "BATTLE" or Battle.subState ~= "SWAP_MENU" or HelpOpen then return end
    local incoming = Run.reserve[reserveIdx]
    if not incoming then return end
    if incoming.hp <= 0 then
        SetBattleBanner(incoming.display .. "는 전투불능 상태라 출전할 수 없습니다!", 1.1)
        SafePlaySound(SOUNDS.step, 0.35, 0.7)
        return
    end

    local slotIdx = Battle.activeSlot
    local outgoing = Run.party[slotIdx]
    outgoing.guarding = false

    Battle.swapSlot = slotIdx
    Battle.swapReserveIdx = reserveIdx
    Battle.swapOutgoing = outgoing
    Battle.swapIncoming = incoming
    Battle.subState = "SWAP_OUT"
    Battle.swapDur = 0.42
    Battle.stateTimer = Battle.swapDur
    InputLock = 0.25

    SetChildVisible(UI.Battle, "SwapPanel", false)
    SetChildVisible(UI.Battle, "CommandPanel", false)

    -- Outgoing hero turns back and sprints off the battlefield!
    local heroActor = GetSlotActor(slotIdx)
    if heroActor and heroActor:IsValid() then
        heroActor.Rotation = FRotator(0, (SLOT_YAWS[slotIdx] or 0.0) + 180.0, 0)
        SetBattleAnim(heroActor, "IsGuarding", false)
        SetBattleAnim(heroActor, "IsRunning", true)
    end
    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slotIdx] + FVector(0, 0, 1.0), 1.3)
    SafePlaySound(SOUNDS.step, 0.7, 1.1)
    Battle.log1 = string.format("🔄 [%s] 전장 이탈 중... → 신규 [%s] 투입 준비!", outgoing.display, incoming.display)
    Battle.log2 = "파티원 교체 진행 중!"
    SetBattleBanner(string.format("🔄 %s 퇴장  →  %s 투입!", outgoing.name, incoming.name), 1.2)
    RefreshBattleUI()
end

-- Helper: Check Victory / Boss Phase 2 / Summon Follow-Up / Next Turn
local AdvanceAfterHeroAction, CheckPostDamageFlow

CheckPostDamageFlow = function(allowSummonFollowup)
    if Battle.enemyHp <= 0 then
        Battle.subState = "VICTORY"
        Battle.stateTimer = 1.75
        SetBattleAnim(Actors.BattleEnemy, "IsDead", true)
        for i = 1, 3 do
            if Run.party[i].hp > 0 then SetBattleAnim(GetSlotActor(i), "IsVictory", true) end
        end
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.6), 2.5)
        StartCameraShake(Battle.enemy.isBoss and 1.2 or 0.45)
        SafePlaySound(SOUNDS.heavy, 0.8, 1.1)
        Battle.log1 = Battle.enemy.name .. "를 물리쳤다!! VICTORY!!"
        Battle.log2 = string.format("파티 보상 획득: +%d Gold!", Battle.enemy.gold)
        SetBattleBanner(Battle.enemy.isBoss and "🏆 FINAL BOSS DEFEATED!! 🏆" or "✨ VICTORY!! ✨", 1.7)
        RefreshBattleUI()
        return
    end

    if Battle.enemy.isBoss and Battle.bossPhase == 1 and Battle.enemyHp <= math.floor(Battle.enemy.maxHp * 0.5) then
        Battle.bossPhase = 2
        Battle.subState = "BOSS_PHASE2"
        Battle.stateTimer = 1.75
        PositionBattleTurnMarker(true, false)
        SetBattleAnim(Actors.BattleEnemy, "DoSkill", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.8), 2.8)
        StartCameraShake(1.6)
        StartHitStop(0.16, 0.10)
        StartCameraFade(0.55, 0.0, 0.7, 0.85, 0.05, 0.08, false)
        SafePlaySound(SOUNDS.heavy, 0.95, 0.65)
        AimCamera(Actors.BattleCamera, FVector(-3.8, -36.2, 1.55), BattleEnemyBasePos + FVector(0.0, 0.0, 1.95))
        Battle.log1 = "심연의 군주가 분노로 포효한다! 🔥 BOSS PHASE 2 각성!!"
        Battle.log2 = "공격력 상승 + 전체 공격 메테오 패턴 해금!"
        SetBattleBanner("🔥 BOSS PHASE 2 · 심연 각성!! 🔥", 1.7)
        RefreshBattleUI()
        return
    end

    -- 정환 코치님 수호령 소환 중이면 매 공격 후 협동 추격타 발동!
    if allowSummonFollowup and Battle.summonTurns and Battle.summonTurns > 0 then
        Battle.subState = "SUMMON_FOLLOWUP"
        Battle.stateTimer = 0.72
        Battle.summonApplied = false
        Battle.summonDmg = 16 + (Battle.summonPower or 1) * 9 + math.random(-2, 3)
        SyncSummonActorVisual()
        SetBattleAnim(Actors.BattleSummon, "DoAttack", true)
        AimCamera(Actors.BattleCamera, FVector(-5.2, -38.4, 2.00), BattleEnemyBasePos + FVector(0.0, 0.0, 1.25))
        Battle.log1 = string.format("👻 그림자 수호령의 협동 추격!! %s에게 추가 %d 데미지!", Battle.enemy.name, Battle.summonDmg)
        Battle.log2 = string.format("수호령 유지 남은 턴: %d턴", Battle.summonTurns)
        SetBattleBanner(string.format("👻 수호령 협동 추격! (-%d)", Battle.summonDmg), 0.95)
        RefreshBattleUI()
        return
    end

    AdvanceAfterHeroAction()
end

AdvanceAfterHeroAction = function()
    local nextSlot = FindNextUnactedAliveSlot()
    if nextSlot then
        Battle.activeSlot = nextSlot
        local m = Run.party[nextSlot]
        Battle.log1 = string.format("다음 턴: %s! 명령을 선택하거나 [5/Q]로 대기 파티원 교체!", m.display)
        Battle.log2 = string.format("고유 스킬: %s (%s · MP %d)", m.skillName, m.skillDesc, m.skillCost)
        BeginPlayerChoice(true)
    else
        Battle.subState = "PRE_ENEMY"
        Battle.stateTimer = 0.65
        PositionBattleTurnMarker(true, false)
        SetBattleBanner("⚔ 적의 턴 :  " .. Battle.enemy.name .. " ⚔", 0.85)
        RefreshBattleUI()
    end
end

local function ExecutePlayerDamage(mult, gradeLabel, customBaseDmg, isRangedSpell)
    local active = GetActiveHero()
    local isSkill = (Battle.pendingAction == "SKILL")
    local effAtk = GetHeroEffectiveAtk(active)
    local baseDmg = customBaseDmg or (isSkill and math.floor(effAtk * active.skillMult) or effAtk)
    local variance = math.random(-2, 3)
    local finalDmg = math.max(1, math.floor((baseDmg + variance) * mult))

    Battle.subState = "PLAYER_ACTION"
    Battle.stateTimer = 0.90
    Battle.actionApplied = false
    Battle.pendingDamage = finalDmg
    Battle.pendingGrade = gradeLabel
    Battle.pendingIsSkill = isSkill
    Battle.pendingRanged = isRangedSpell or false
    active.acted = true

    SetChildVisible(UI.Battle, "TimingPanel", false)
    SetChildVisible(UI.Battle, "QtePanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), isSkill and "DoSkill" or "DoAttack", true)
    AimCamera(Actors.BattleCamera, FVector(-4.6, -38.8, 2.05), BattleEnemyBasePos + FVector(0.0, 0.0, 1.35))

    Battle.log1 = string.format("[%s] %s! %s에게 %d 데미지!",
        active.name, isSkill and active.skillName or "공격", Battle.enemy.name, finalDmg)
    Battle.log2 = string.format("판정: %s", gradeLabel)
    SetBattleBanner(active.name .. " · " .. gradeLabel .. string.format(" (-%d)", finalDmg), 1.15)
    RefreshBattleUI()
end

-- Mage QTE Helper: Pick next distinct key from QTE_KEY_POOL
local function PickNextQteKey()
    local prevKey = Battle.qteCurrent and Battle.qteCurrent.key or ""
    local choice = QTE_KEY_POOL[math.random(1, #QTE_KEY_POOL)]
    local tries = 0
    while choice.key == prevKey and tries < 6 do
        choice = QTE_KEY_POOL[math.random(1, #QTE_KEY_POOL)]
        tries = tries + 1
    end
    Battle.qteCurrent = choice
    SetChildText(UI.Battle, "QteKeyText", choice.label)
end

local function RefreshQteUI()
    local active = GetActiveHero()
    local hits = Battle.qteHits or 0
    local mult = 1.0 + hits * 0.28
    local estDmg = active and math.floor(GetHeroEffectiveAtk(active) * mult) or 0
    SetChildSlider(UI.Battle, "QteTimerBar", math.max(0, (Battle.qteTimer or 0) / math.max(0.1, Battle.qteDuration or 4.5)))
    SetChildText(UI.Battle, "QteTimerText", string.format("남은 시간 : %.1fs", math.max(0.0, Battle.qteTimer or 0.0)))
    SetChildText(UI.Battle, "QteComboText",
        string.format("영창 성공 : %d회   |   주문 배율 : x%.2f (예상 %d DMG)", hits, mult, estDmg))
end

local function ExecutePartyHealSkill(active, mult, skillTitle)
    active.acted = true
    Run.totalTurns = Run.totalTurns + 1
    SetChildVisible(UI.Battle, "CommandPanel", false)
    SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
    local revivedAny = false
    for i = 1, 3 do
        local m = Run.party[i]
        if m.hp <= 0 then
            m.hp = math.floor(m.maxHp * 0.40)
            SetBattleAnim(GetSlotActor(i), "IsDead", false)
            revivedAny = true
        else
            m.hp = math.min(m.maxHp, m.hp + math.floor(m.maxHp * (mult or 0.45)))
        end
        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.4), 1.6)
    end
    SafePlaySound(SOUNDS.chime, 0.85, 1.35)
    Battle.log1 = string.format("[%s] %s 발동! 파티 전원 회복! %s",
        active.name, skillTitle, revivedAny and "(쓰러진 동료 부활!)" or "")
    Battle.log2 = "다음 캐릭터의 턴으로 넘어갑니다..."
    SetBattleBanner(string.format("💚 %s · %s (전체 회복!) 💚", active.name, skillTitle), 1.25)
    RefreshBattleUI()
    Battle.subState = "POST_SUPPORT"
    Battle.stateTimer = 0.90
end

local function TriggerBattleCommand(cmd)
    if State ~= "BATTLE" or Battle.subState ~= "PLAYER_CHOICE" or HelpOpen then return end
    local active = GetActiveHero()
    if not active then return end

    if cmd == "SWITCH" then
        OpenReserveSwapMenu()
        return
    end

    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)

    if cmd == "ATTACK" then
        Battle.pendingAction = "ATTACK"
        Battle.subState = "TIMING_INPUT"
        Battle.timingPos = 0.05
        Battle.timingDir = 1
        Battle.timingSpeed = (Battle.enemy.isBoss and 1.35 or 1.15) * (hasSoftSkill and 0.86 or 1.0)
        Battle.timingElapsed = 0.0
        InputLock = 0.16
        SetChildVisible(UI.Battle, "CommandPanel", false)
        SetChildVisible(UI.Battle, "TimingPanel", true)
        SetTimingZoneVisual(hasSoftSkill)
        SetChildText(UI.Battle, "TimingPrompt",
            string.format("⚡ [%s] 일반 공격 타이밍! 황금 구간에서 [SPACE / ENTER / 클릭]!%s",
                active.name, hasSoftSkill and " (소프트 스킬 완화!)" or ""))
        SetChildText(UI.Battle, "TimingResult", "GOOD x1.0  |  GREAT x1.25  |  ★ PERFECT x1.5 ★")
        SafePlaySound(SOUNDS.step, 0.4, 1.2)

    elseif cmd == "SKILL2" then
        if not active.skill2Name then return end
        local cost = active.skill2Cost or 16
        if active.mp < cost then
            SetBattleBanner(string.format("%s의 MP가 부족합니다! (필요 MP: %d)", active.name, cost), 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        active.mp = active.mp - cost
        ExecutePartyHealSkill(active, active.skill2Mult or 0.48, active.skill2Name)

    elseif cmd == "SKILL" then
        if active.mp < active.skillCost then
            SetBattleBanner(string.format("%s의 MP가 부족합니다! (필요 MP: %d)", active.name, active.skillCost), 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        active.mp = active.mp - active.skillCost

        -- [성민 · 회피 탱커] 도발: 2턴 어그로 집중 + 회피·방어 태세
        if active.skillType == "TAUNT" then
            active.acted = true
            active.guarding = true
            Run.totalTurns = Run.totalTurns + 1
            Battle.tauntSlot = Battle.activeSlot
            Battle.tauntTurns = 2
            SetChildVisible(UI.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", true)
            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(0, 0, 1.5), 2.0)
            SafePlaySound(SOUNDS.heavy, 0.65, 1.25)
            StartCameraShake(0.32)
            Battle.log1 = string.format("🛡 [%s] 도발 발동!! 2턴 동안 적의 단일 공격을 자신에게 집중!", active.name)
            Battle.log2 = "회피 타이밍 대폭 유리 + 방어 태세 활성화!"
            SetBattleBanner("🛡 성민 · 도발!! (2턴 어그로 집중 + 회피 태세)", 1.25)
            RefreshBattleUI()
            Battle.subState = "POST_SUPPORT"
            Battle.stateTimer = 0.85
            return
        end

        -- [승현 코치님 · 소프트 스킬 서포터] 소프트 스킬: 2턴 동안 팀 전체 타이밍 판정 대폭 완화!
        if active.skillType == "SOFT_SKILL" then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            Battle.softSkillTurns = 2
            SetChildVisible(UI.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            for i = 1, 3 do
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.5), 1.7)
            end
            SafePlaySound(SOUNDS.chime, 0.85, 1.45)
            Battle.log1 = string.format("✨ [%s] 소프트 스킬 발동!! 팀원의 사기가 크게 올랐습니다!", active.name)
            Battle.log2 = "2턴 동안 모든 공격·속사·회피 타이밍 판정 칸이 훨씬 널널해집니다!"
            SetBattleBanner("✨ 소프트 스킬 발동! 2턴 간 타이밍 판정 대폭 완화!! ✨", 1.4)
            RefreshBattleUI()
            Battle.subState = "POST_SUPPORT"
            Battle.stateTimer = 0.95
            return
        end

        -- [정환 코치님 · 소환사] 수호령 소환: 3턴 간 전장 소환 + 즉시 협동 일격!
        if active.skillType == "SUMMON" then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            local wasActive = (Battle.summonTurns and Battle.summonTurns > 0)
            Battle.summonTurns = 3
            Battle.summonPower = math.min(3, (Battle.summonPower or 0) + 1)
            SetChildVisible(UI.Battle, "CommandPanel", false)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoSupport", true)
            SyncSummonActorVisual()
            SafePlayVFX(Actors.BattleVFX_Hero, SUMMON_POS + FVector(0, 0, 1.3), 2.4)
            SafePlaySound(SOUNDS.chime, 0.85, 0.9)
            StartCameraShake(0.40)

            -- Summon immediately launches an opening strike!
            Battle.subState = "SUMMON_FOLLOWUP"
            Battle.stateTimer = 0.85
            Battle.summonApplied = false
            Battle.summonDmg = math.floor(GetHeroEffectiveAtk(active) * active.skillMult) + Battle.summonPower * 8
            SetBattleAnim(Actors.BattleSummon, "DoAttack", true)
            AimCamera(Actors.BattleCamera, FVector(-5.2, -38.4, 2.05), BattleEnemyBasePos + FVector(0, 0, 1.3))
            Battle.log1 = string.format("👻 [%s] %s! (Lv.%d · 3턴 유지 + 매 공격 후 추가 협동타!)",
                active.name, wasActive and "수호령 각성 강화" or "그림자 수호령 소환", Battle.summonPower)
            Battle.log2 = string.format("소환 즉시 적에게 %d 데미지 돌격!", Battle.summonDmg)
            SetBattleBanner(string.format("👻 수호령 소환 Lv.%d!! (-%d)", Battle.summonPower, Battle.summonDmg), 1.3)
            RefreshBattleUI()
            return
        end

        -- [종곤 · 활 딜러] 속사: 타이밍 맞추면 실패할 때까지 무한 연속 사격!
        if active.skillType == "RAPID_FIRE" then
            Battle.pendingAction = "SKILL"
            Battle.subState = "RAPID_FIRE_INPUT"
            Battle.rapidHits = 0
            Battle.rapidTotalDmg = 0
            Battle.timingPos = 0.06
            Battle.timingDir = 1
            Battle.timingSpeed = hasSoftSkill and 1.05 or 1.22
            Battle.timingElapsed = 0.0
            InputLock = 0.16
            SetChildVisible(UI.Battle, "CommandPanel", false)
            SetChildVisible(UI.Battle, "TimingPanel", true)
            SetTimingZoneVisual(hasSoftSkill)
            SetChildText(UI.Battle, "TimingPrompt",
                string.format("🏹 [%s] 속사! 구간을 맞추면 실패할 때까지 계속 발사! [SPACE / 클릭]", active.name))
            SetChildText(UI.Battle, "TimingResult", "연속 사격 : 0연타  |  누적 데미지 : 0  (실패 시 즉시 종료!)")
            AimCamera(Actors.BattleCamera, FVector(-5.5, -35.8, 2.05), BattleEnemyBasePos + FVector(0, 0, 1.35))
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.55, 1.3)
            return
        end

        -- [석원 · 마법사 딜러] 주문: 제한시간 내 연속 QTE! 입력할 때마다 새 QTE 등장!
        if active.skillType == "MAGE_QTE" then
            Battle.pendingAction = "SKILL"
            Battle.subState = "MAGE_QTE"
            Battle.qteDuration = hasSoftSkill and 5.5 or 4.5
            Battle.qteTimer = Battle.qteDuration
            Battle.qteHits = 0
            Battle.qteCurrent = nil
            InputLock = 0.15
            SetChildVisible(UI.Battle, "CommandPanel", false)
            SetChildVisible(UI.Battle, "QtePanel", true)
            SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsCasting", true)
            AimCamera(Actors.BattleCamera, FVector(-6.2, -37.5, 2.00), BattleEnemyBasePos + FVector(0, 0, 1.35))
            PickNextQteKey()
            SetChildText(UI.Battle, "QteTitle",
                string.format("[QTE] [%s] 주문 영창! 제한시간 내 키를 연속 입력!", active.name))
            SetChildText(UI.Battle, "QteFeedbackText",
                "표시된 키를 입력하면 즉시 새 QTE 등장! 많이 누를수록 데미지 폭증!")
            RefreshQteUI()
            RefreshBattleUI()
            SafePlaySound(SOUNDS.chime, 0.65, 1.25)
            return
        end

        -- [준원 · 바바리안] 광폭 일격 및 일반 공격형 스킬
        Battle.pendingAction = "SKILL"
        Battle.subState = "TIMING_INPUT"
        Battle.timingPos = 0.05
        Battle.timingDir = 1
        Battle.timingSpeed = (Battle.enemy.isBoss and 1.45 or 1.25) * (hasSoftSkill and 0.86 or 1.0)
        Battle.timingElapsed = 0.0
        InputLock = 0.16
        SetChildVisible(UI.Battle, "CommandPanel", false)
        SetChildVisible(UI.Battle, "TimingPanel", true)
        SetTimingZoneVisual(hasSoftSkill)
        SetChildText(UI.Battle, "TimingPrompt",
            string.format("🔥 [%s] %s! 황금 구간에서 [SPACE / ENTER / 클릭]!%s",
                active.name, active.skillName, hasSoftSkill and " (소프트 스킬 완화!)" or ""))
        SetChildText(UI.Battle, "TimingResult",
            string.format("%s (현재 ATK %d · %.2f배 × 타이밍!)", active.skillDesc, GetHeroEffectiveAtk(active), active.skillMult))
        RefreshBattleUI()
        SafePlaySound(SOUNDS.chime, 0.5, 1.25)

    elseif cmd == "GUARD" then
        active.guarding = true
        active.acted = true
        active.mp = math.min(active.maxMp, active.mp + 10)
        Run.totalTurns = Run.totalTurns + 1
        SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", true)
        SetChildVisible(UI.Battle, "CommandPanel", false)
        local guardDir = Dir2DToEnemy(SLOT_POSITIONS[Battle.activeSlot])
        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(guardDir.x * 0.55, guardDir.y * 0.55, 1.3), 1.0)
        SafePlaySound(SOUNDS.chime, 0.5, 0.95)
        Battle.log1 = string.format("[%s] 방어 태세! (받는 피해 55%% 감소, MP +10)", active.name)
        Battle.log2 = "다음 턴으로 넘어갑니다..."
        SetBattleBanner("🛡 " .. active.name .. " 방어 태세! (MP +10)", 0.95)
        RefreshBattleUI()
        Battle.subState = "POST_SUPPORT"
        Battle.stateTimer = 0.70

    elseif cmd == "POTION" then
        if Run.potions <= 0 then
            SetBattleBanner("남은 포션이 없습니다!", 1.1)
            SafePlaySound(SOUNDS.step, 0.35, 0.7)
            return
        end
        Run.potions = Run.potions - 1
        active.acted = true
        Run.totalTurns = Run.totalTurns + 1
        local targetSlot = Battle.activeSlot
        local target = active
        for i = 1, 3 do
            local m = Run.party[i]
            if m.hp > 0 and (m.hp / m.maxHp) < (target.hp / target.maxHp) then
                target = m
                targetSlot = i
            end
        end
        local heal = math.floor(target.maxHp * 0.60)
        target.hp = math.min(target.maxHp, target.hp + heal)
        SetChildVisible(UI.Battle, "CommandPanel", false)
        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[targetSlot] + FVector(0, 0, 1.3), 1.5)
        SafePlaySound(SOUNDS.chime, 0.65, 1.4)
        Battle.log1 = string.format("[%s] 포션 사용! %s의 HP +%d 회복!", active.name, target.name, heal)
        Battle.log2 = "다음 턴으로 넘어갑니다..."
        SetBattleBanner(string.format("💚 %s HP +%d 회복!", target.name, heal), 1.0)
        RefreshBattleUI()
        Battle.subState = "POST_SUPPORT"
        Battle.stateTimer = 0.75
    end
end

local function ConfirmTimingInput()
    if State ~= "BATTLE" or Battle.subState ~= "TIMING_INPUT" then return end
    local dist = math.abs(Battle.timingPos - 0.5)
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local perfHalf = hasSoftSkill and 0.165 or 0.085
    local greatHalf = hasSoftSkill and 0.280 or 0.185

    local mult, label
    if dist <= perfHalf then
        mult = 1.5
        label = "★ PERFECT!! (x1.5) ★"
        Run.perfectHits = Run.perfectHits + 1
    elseif dist <= greatHalf then
        mult = 1.25
        label = "GREAT! (x1.25)"
        Run.greatHits = Run.greatHits + 1
    else
        mult = 1.0
        label = "GOOD (x1.0)"
    end
    Run.totalTurns = Run.totalTurns + 1
    ExecutePlayerDamage(mult, label)
end

-- [종곤 · 활 딜러] 속사 연속 타이밍 판정: 성공 시 즉시 발사 & 계속 연사, 실패 시 종료!
local function ConfirmRapidFireShot(timedOut)
    if State ~= "BATTLE" or Battle.subState ~= "RAPID_FIRE_INPUT" then return end
    local active = GetActiveHero()
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local hitHalf = hasSoftSkill and 0.245 or 0.165
    local perfHalf = hasSoftSkill and 0.125 or 0.070
    local dist = math.abs(Battle.timingPos - 0.5)

    if (not timedOut) and dist <= hitHalf then
        Battle.rapidHits = (Battle.rapidHits or 0) + 1
        local isPerf = dist <= perfHalf
        if isPerf then Run.perfectHits = Run.perfectHits + 1 else Run.greatHits = Run.greatHits + 1 end
        local shotDmg = math.max(5, math.floor(GetHeroEffectiveAtk(active) * (active.skillMult or 0.68) * (isPerf and 1.35 or 1.05)) + math.random(-1, 2))
        Battle.rapidTotalDmg = (Battle.rapidTotalDmg or 0) + shotDmg
        Battle.enemyHp = math.max(0, Battle.enemyHp - shotDmg)

        SetBattleAnim(GetSlotActor(Battle.activeSlot), "DoShoot", true)
        SetBattleAnim(Actors.BattleEnemy, "DoHit", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.45), isPerf and 1.7 or 1.2)
        SafePlaySound(isPerf and SOUNDS.heavy or SOUNDS.hit, 0.72, math.min(1.8, 1.0 + Battle.rapidHits * 0.08))
        StartCameraShake(isPerf and 0.45 or 0.25)

        SetBattleBanner(string.format("🏹 속사 %d연타!! (-%d DMG%s)",
            Battle.rapidHits, shotDmg, isPerf and " ★CRITICAL!" or ""), 0.85)
        Battle.log1 = string.format("[%s] 속사 %d연타 명중! (누적 %d DMG)", active.name, Battle.rapidHits, Battle.rapidTotalDmg)
        Battle.log2 = "계속 타이밍을 맞추면 멈추지 않고 연사합니다!"
        RefreshBattleUI()

        if Battle.enemyHp <= 0 then
            active.acted = true
            Run.totalTurns = Run.totalTurns + 1
            SetChildVisible(UI.Battle, "TimingPanel", false)
            CheckPostDamageFlow(false)
            return
        end

        -- Speed up slightly each hit and bounce back for next shot!
        Battle.timingSpeed = math.min(2.65, Battle.timingSpeed * 1.13)
        Battle.timingDir = -Battle.timingDir
        Battle.timingPos = (Battle.timingDir > 0) and 0.04 or 0.96
        Battle.timingElapsed = 0.0
        InputLock = 0.12
        SetChildText(UI.Battle, "TimingResult",
            string.format("🔥 연속 사격 : %d연타  |  누적 데미지 : %d  (속도 UP! MISS 시 종료)",
                Battle.rapidHits, Battle.rapidTotalDmg))
    else
        -- MISS -> Rapid Fire ends immediately!
        active.acted = true
        Run.totalTurns = Run.totalTurns + 1
        SetChildVisible(UI.Battle, "TimingPanel", false)
        SafePlaySound(SOUNDS.step, 0.55, 0.75)
        if (Battle.rapidHits or 0) > 0 then
            Battle.log1 = string.format("[%s] 속사 종료! 총 %d연타 · 합계 %d 데미지!",
                active.name, Battle.rapidHits, Battle.rapidTotalDmg)
            Battle.log2 = "타이밍 미스로 연사가 종료되었습니다."
            SetBattleBanner(string.format("🏹 속사 완료! 총 %d연타 (-%d DMG)", Battle.rapidHits, Battle.rapidTotalDmg), 1.15)
        else
            Battle.log1 = string.format("[%s] 속사 첫 발 타이밍 미스! 공격 종료!", active.name)
            Battle.log2 = "다음 턴에는 중앙 구간에 맞춰 연사를 이어가세요."
            SetBattleBanner("🏹 속사 MISS... 공격 종료!", 1.0)
        end
        RefreshBattleUI()
        CheckPostDamageFlow((Battle.rapidHits or 0) > 0)
    end
end

-- [적 턴 실시간 회피 판정] 성민(회피 탱커)은 회피 구간이 훨씬 널널함!
local function LaunchEnemyStrike(evaded)
    local e = Battle.enemy
    local targetSlot = Battle.pendingEnemyTargetSlot or 1
    Battle.enemyEvaded = evaded
    Battle.subState = "ENEMY_ACTION"
    Battle.stateTimer = 1.10
    Battle.enemyApplied = false
    SetChildVisible(UI.Battle, "TimingPanel", false)
    SetBattleAnim(Actors.BattleEnemy, Battle.pendingEnemyAoe and "DoSkill" or "DoAttack", true)
    AimCamera(Actors.BattleCamera, FVector(-6.8, -37.2, 2.25), SLOT_POSITIONS[targetSlot] + FVector(0.8, 0.2, 1.15))
    if evaded then
        SafePlaySound(SOUNDS.chime, 0.8, 1.55)
        Run.perfectHits = Run.perfectHits + 1
    end
    RefreshBattleUI()
end

local function ConfirmEvadeInput(timedOut)
    if State ~= "BATTLE" or Battle.subState ~= "ENEMY_EVADE_INPUT" then return end
    local dist = math.abs(Battle.timingPos - 0.5)
    local half = Battle.evadeWindowHalf or 0.11
    local success = (not timedOut) and (dist <= half)
    LaunchEnemyStrike(success)
end

local function HandleTimingClick()
    if State ~= "BATTLE" or InputLock > 0 then return end
    if Battle.subState == "TIMING_INPUT" then
        ConfirmTimingInput()
    elseif Battle.subState == "RAPID_FIRE_INPUT" then
        ConfirmRapidFireShot(false)
    elseif Battle.subState == "ENEMY_EVADE_INPUT" then
        ConfirmEvadeInput(false)
    end
end

StartBattle = function(enemyId)
    local template = ENEMY_DB[enemyId] or ENEMY_DB.goblin
    State = "BATTLE"
    InputLock = 0.25
    Run.lastBattleId = enemyId

    if Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        LockedPlayerPos = Actors.Player.Location
    end

    for i = 1, 3 do
        local m = Run.party[i]
        m.acted = false
        m.guarding = false
        local a = GetSlotActor(i)
        if a and a:IsValid() then
            a.Location = SLOT_POSITIONS[i]
            a.Rotation = FRotator(0, SLOT_YAWS[i] or 0.0, 0)
            SetBattleAnim(a, "IsVictory", false)
            SetBattleAnim(a, "IsGuarding", false)
            SetBattleAnim(a, "IsRunning", false)
            SetBattleAnim(a, "IsCasting", false)
        end
        SyncBattleSlotActorScale(i)
    end

    local firstSlot = FindNextUnactedAliveSlot() or 1

    Battle = {
        enemy = template,
        enemyHp = template.maxHp,
        bossPhase = 1,
        enemyCharged = false,
        round = 1,
        activeSlot = firstSlot,
        subState = "INTRO",
        introDuration = 1.65,
        stateTimer = 1.65,
        bannerTimer = 0.0,
        timingPos = 0.5,
        timingDir = 1,
        timingSpeed = 1.2,
        timingElapsed = 0.0,
        softSkillTurns = 0,
        tauntSlot = nil,
        tauntTurns = 0,
        summonTurns = 0,
        summonPower = 0,
        enemyEvaded = false,
        log1 = template.introMsg,
        log2 = "[5/Q]로 대기 멤버(석원·승현 코치님·정환 코치님) 교체 출전 가능!",
    }

    if Actors.BattleEnemy and Actors.BattleEnemy:IsValid() then
        Actors.BattleEnemy.Location = BattleEnemyBasePos
        Actors.BattleEnemy.Rotation = FRotator(0, BattleEnemyBaseYaw, 0)
        local s = 0.01 * template.scale
        Actors.BattleEnemy:SetComponentRelativeScale("USkeletalMeshComponent", FVector(s, s, s))
        SetBattleAnim(Actors.BattleEnemy, "IsDead", false)
        SetBattleAnim(Actors.BattleEnemy, "IsVictory", false)
        SetBattleAnim(Actors.BattleEnemy, "IsGuarding", false)
    end
    SyncSummonActorVisual()

    ShowOnlyScreen(UI.Battle, 12)
    SetChildVisible(UI.Battle, "CommandPanel", false)
    SetChildVisible(UI.Battle, "TimingPanel", false)
    SetChildVisible(UI.Battle, "QtePanel", false)
    SetChildVisible(UI.Battle, "SwapPanel", false)
    SetChildVisible(UI.Battle, "BannerPanel", false)
    PositionBattleTurnMarker(false, true)
    RefreshBattleUI()

    AimCamera(Actors.BattleCamera, BattleCamIntroStartPos, BattleCamIntroStartTarget)
    SetViewTargetWithBlend(Actors.BattleCamera, 0.50, "EaseInOut", 2.0)
    StartCameraFade(0.85, 0.0, 0.50, 0.0, 0.0, 0.0, false)
    StartCameraShake(template.isBoss and 0.45 or 0.18)
    SafePlaySound(template.isBoss and SOUNDS.heavy or SOUNDS.hit, 0.7, template.isBoss and 0.85 or 1.0)
end

local function BeginEnemyTurn()
    local e = Battle.enemy
    PositionBattleTurnMarker(true, false)

    if e.isBoss and Battle.bossPhase == 2 and not Battle.enemyCharged and (Battle.round % 2 == 0) then
        Battle.subState = "ENEMY_ACTION"
        Battle.stateTimer = 1.15
        Battle.enemyApplied = false
        Battle.enemyCharged = true
        Battle.enemyWillChargeOnly = true
        SetBattleAnim(Actors.BattleEnemy, "DoSkill", true)
        SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.8), 2.3)
        StartCameraShake(0.6)
        SafePlaySound(SOUNDS.heavy, 0.7, 0.75)
        Battle.log1 = e.name .. "가 심연의 마력을 응축하고 있다!!"
        Battle.log2 = "다음 라운드 파티 전체 강공격 예고! 회피 타이밍 또는 방어를 준비하세요!"
        SetBattleBanner("⚠ 보스 전체 강공격 예고! 회피/방어 준비!", 1.35)
        RefreshBattleUI()
        return
    end

    Battle.enemyWillChargeOnly = false
    local alive = GetAliveActiveSlots()
    local isAoe = Battle.enemyCharged
    Battle.enemyCharged = false

    -- 성민의 도발이 활성화되어 있으면 단일 공격은 무조건 성민에게 집중!
    local targetSlot = alive[math.random(1, #alive)] or 1
    if (not isAoe) and Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot then
        local tm = Run.party[Battle.tauntSlot]
        if tm and tm.hp > 0 then
            targetSlot = Battle.tauntSlot
        end
    end

    Battle.pendingEnemyAoe = isAoe
    Battle.pendingEnemyTargetSlot = targetSlot

    local rawAtk = e.atk
    if e.isBoss and Battle.bossPhase == 2 then rawAtk = math.floor(rawAtk * 1.25) end
    if isAoe then rawAtk = math.floor(rawAtk * 1.35) end
    Battle.pendingEnemyRawDmg = rawAtk

    -- Compute Evade Timing Window (성민 회피 탱커는 회피 구간 대폭 확장 + 승현 코치님 소프트 스킬 중첩!)
    local targetHero = Run.party[targetSlot]
    local hasSoftSkill = (Battle.softSkillTurns and Battle.softSkillTurns > 0)
    local isEvadeTank = (not isAoe) and targetHero and (targetHero.evadeBonus or 0) >= 0.08
    local evadeHalf = 0.105 + ((not isAoe and targetHero) and (targetHero.evadeBonus or 0.0) or 0.0)
    if hasSoftSkill then evadeHalf = evadeHalf + 0.075 end
    Battle.evadeWindowHalf = math.min(0.32, evadeHalf)

    Battle.subState = "ENEMY_EVADE_INPUT"
    Battle.timingPos = 0.04
    Battle.timingDir = 1
    Battle.timingSpeed = (isEvadeTank and 0.98 or 1.18) * (hasSoftSkill and 0.86 or 1.0)
    Battle.timingElapsed = 0.0
    InputLock = 0.14

    SetChildVisible(UI.Battle, "TimingPanel", true)
    SetTimingZoneVisual(isEvadeTank or hasSoftSkill)
    local targetName = isAoe and "파티 전원" or (targetHero and targetHero.name or "아군")
    local bonusNote = isEvadeTank and " [회피 탱커: 판정 대폭 완화!]" or (hasSoftSkill and " [소프트 스킬 완화!]" or "")
    SetChildText(UI.Battle, "TimingPrompt",
        string.format("⚡ %s의 공격 → [%s]! 구간에서 [SPACE / 클릭]으로 회피!%s", e.name, targetName, bonusNote))
    SetChildText(UI.Battle, "TimingResult", "성공 시 완벽 회피 (0 DMG + 구르기!)  |  실패 시 피격")

    AimCamera(Actors.BattleCamera, FVector(-6.9, -37.1, 2.30), BattleEnemyBasePos + FVector(0, 0, 1.3))
    Battle.log1 = string.format("%s가 %s에게 공격을 준비한다! 타이밍에 맞춰 회피하세요!", e.name, targetName)
    Battle.log2 = bonusNote ~= "" and bonusNote or "황금 구간에 맞춰 [SPACE / ENTER / 클릭]!"
    RefreshBattleUI()
end

local function EmergencyTagInReservesIfWiped()
    if #GetAliveActiveSlots() > 0 then return false end
    local subbedNames = {}
    local slotIdx = 1
    for r = 1, #Run.reserve do
        if slotIdx <= 3 and Run.reserve[r] and Run.reserve[r].hp > 0 then
            local outgoing = Run.party[slotIdx]
            Run.party[slotIdx] = Run.reserve[r]
            Run.reserve[r] = outgoing
            SyncBattleSlotActorScale(slotIdx)
            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[slotIdx] + FVector(0, 0, 1.5), 2.0)
            table.insert(subbedNames, Run.party[slotIdx].display)
            slotIdx = slotIdx + 1
        end
    end
    if #subbedNames > 0 then
        SafePlaySound(SOUNDS.chime, 0.85, 1.3)
        Battle.log1 = "⚡ 전열 붕괴! 대기 파티원 긴급 출전: " .. table.concat(subbedNames, ", ")
        Battle.log2 = "새로 투입된 동료들이 전선을 이어받습니다!"
        SetBattleBanner("⚡ 대기 파티원 긴급 출전!! ⚡", 1.4)
        return true
    end
    return false
end

local function StartNewRound()
    Battle.round = Battle.round + 1
    if Battle.softSkillTurns and Battle.softSkillTurns > 0 then
        Battle.softSkillTurns = Battle.softSkillTurns - 1
    end
    if Battle.tauntTurns and Battle.tauntTurns > 0 then
        Battle.tauntTurns = Battle.tauntTurns - 1
        if Battle.tauntTurns <= 0 then Battle.tauntSlot = nil end
    end
    if Battle.summonTurns and Battle.summonTurns > 0 then
        Battle.summonTurns = Battle.summonTurns - 1
        if Battle.summonTurns <= 0 then
            Battle.summonPower = 0
            SyncSummonActorVisual()
        end
    end

    for i = 1, 3 do
        local m = Run.party[i]
        m.acted = false
        m.guarding = false
        SetBattleAnim(GetSlotActor(i), "IsGuarding", false)
    end
    local nextSlot = FindNextUnactedAliveSlot() or 1
    Battle.activeSlot = nextSlot
    Battle.log1 = string.format("ROUND %d 시작! 속도 순 첫 턴: %s", Battle.round, Run.party[nextSlot].display)
    Battle.log2 = "명령을 선택하거나 [5 / Q]로 대기 파티원 교체 투입!"
    BeginPlayerChoice(true)
end

local function FinishBattleVictory()
    local e = Battle.enemy
    Battle.summonTurns = 0
    SyncSummonActorVisual()
    Run.gold = Run.gold + e.gold
    if e.id == "tutorial" then
        Run.tutorialDone = true
        Run.potions = Run.potions + 1
    else
        Run.enemiesDefeated = Run.enemiesDefeated + 1
        Run.defeated[e.id] = true
        if e.actorName and Actors[e.actorName] and Actors[e.actorName]:IsValid() then
            local g = Actors[e.actorName]:GetAnimGraph()
            if g then g:SetBool("IsDefeated", true) end
            Actors[e.actorName].Location = FVector(0, 0, -50.0)
        end
    end

    if not e.isBoss and Run.level < 4 then
        Run.level = Run.level + 1
        ForEachAllHeroes(function(m)
            m.maxHp = m.maxHp + 18
            m.maxMp = m.maxMp + 8
            m.atk = m.atk + 4
            if m.hp <= 0 then
                m.hp = math.floor(m.maxHp * 0.45)
            else
                m.hp = math.min(m.maxHp, m.hp + 25)
            end
            m.mp = math.min(m.maxMp, m.mp + 15)
        end)
    end

    if e.isBoss then
        EnterEndingCutscene()
    else
        EnterField(false)
        if e.id == "tutorial" then
            ShowToast("튜토리얼 승리! 6인 전원 Lv UP + 포션 획득! 동쪽 안개의 초원으로!", 4.5)
        else
            ShowToast(string.format("%s 격파! +%d G, 원정대 전원 Lv.%d 달성!", e.name, e.gold, Run.level), 4.0)
        end
        Run.encounterCooldown = 1.5
    end
end

local function TickBattle(dt, pressed)
    if Battle.bannerTimer and Battle.bannerTimer > 0 then
        Battle.bannerTimer = Battle.bannerTimer - dt
        if Battle.bannerTimer <= 0 then
            SetChildVisible(UI.Battle, "BannerPanel", false)
        end
    end

    if Battle.subState == "INTRO" then
        Battle.stateTimer = Battle.stateTimer - dt
        local dur = Battle.introDuration or 1.65
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / dur))
        local t = 1.0 - (1.0 - rawT) * (1.0 - rawT) * (1.0 - rawT)
        local cPos = FVector(
            BattleCamIntroStartPos.x + (BattleCamDefaultPos.x - BattleCamIntroStartPos.x) * t,
            BattleCamIntroStartPos.y + (BattleCamDefaultPos.y - BattleCamIntroStartPos.y) * t,
            BattleCamIntroStartPos.z + (BattleCamDefaultPos.z - BattleCamIntroStartPos.z) * t
        )
        local cTgt = FVector(
            BattleCamIntroStartTarget.x + (BattleCamDefaultTarget.x - BattleCamIntroStartTarget.x) * t,
            BattleCamIntroStartTarget.y + (BattleCamDefaultTarget.y - BattleCamIntroStartTarget.y) * t,
            BattleCamIntroStartTarget.z + (BattleCamDefaultTarget.z - BattleCamIntroStartTarget.z) * t
        )
        AimCamera(Actors.BattleCamera, cPos, cTgt)
        if Battle.stateTimer <= 0 then
            BeginPlayerChoice(false)
        end

    elseif Battle.subState == "PLAYER_CHOICE" then
        if InputLock <= 0 then
            if pressed["1"] then TriggerBattleCommand("ATTACK")
            elseif pressed["2"] then TriggerBattleCommand("SKILL")
            elseif pressed["E"] then TriggerBattleCommand("SKILL2")
            elseif pressed["3"] then TriggerBattleCommand("GUARD")
            elseif pressed["4"] then TriggerBattleCommand("POTION")
            elseif pressed["5"] or pressed["Q"] then TriggerBattleCommand("SWITCH")
            end
        end

    elseif Battle.subState == "SWAP_MENU" then
        if InputLock <= 0 then
            if pressed["1"] then ConfirmReserveSwap(1)
            elseif pressed["2"] then ConfirmReserveSwap(2)
            elseif pressed["3"] then ConfirmReserveSwap(3)
            elseif pressed["Backspace"] or pressed["Q"] then CloseReserveSwapMenu()
            end
        end

    -- Party Swap Phase 1: Outgoing hero sprints backward off-camera!
    elseif Battle.subState == "SWAP_OUT" then
        Battle.stateTimer = Battle.stateTimer - dt
        local slotIdx = Battle.swapSlot or Battle.activeSlot
        local base = SLOT_POSITIONS[slotIdx]
        local dir = Dir2DToEnemy(base)
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / math.max(0.05, Battle.swapDur or 0.42)))
        local easeIn = rawT * rawT
        local backDist = 0.55 - easeIn * 7.2
        local heroActor = GetSlotActor(slotIdx)
        if heroActor and heroActor:IsValid() then
            heroActor.Location = base + FVector(dir.x * backDist, dir.y * backDist, 0.0)
            heroActor.Rotation = FRotator(0, (SLOT_YAWS[slotIdx] or 0.0) + 180.0, 0)
        end

        if Battle.stateTimer <= 0 then
            -- Perform actual roster swap at the off-screen transition!
            local outgoing = Battle.swapOutgoing
            local incoming = Battle.swapIncoming
            local resIdx = Battle.swapReserveIdx
            if Battle.tauntSlot == slotIdx then
                Battle.tauntSlot = nil
                Battle.tauntTurns = 0
            end
            Run.party[slotIdx] = incoming
            Run.reserve[resIdx] = outgoing
            incoming.acted = false
            incoming.guarding = false

            SyncBattleSlotActorScale(slotIdx)
            if heroActor and heroActor:IsValid() then
                heroActor.Location = base - FVector(dir.x * 6.8, dir.y * 6.8, 0.0)
                heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
                SetBattleAnim(heroActor, "IsRunning", true)
            end
            SafePlaySound(SOUNDS.step, 0.75, 1.35)
            Battle.subState = "SWAP_IN"
            Battle.swapDur = 0.48
            Battle.stateTimer = Battle.swapDur
            RefreshBattleUI()
        end

    -- Party Swap Phase 2: Incoming hero dashes IN from behind with landing pose!
    elseif Battle.subState == "SWAP_IN" then
        Battle.stateTimer = Battle.stateTimer - dt
        local slotIdx = Battle.swapSlot or Battle.activeSlot
        local base = SLOT_POSITIONS[slotIdx]
        local dir = Dir2DToEnemy(base)
        local rawT = math.max(0.0, math.min(1.0, 1.0 - Battle.stateTimer / math.max(0.05, Battle.swapDur or 0.48)))
        local easeOut = 1.0 - (1.0 - rawT) * (1.0 - rawT) * (1.0 - rawT)
        local posDist = -6.8 + easeOut * (6.8 + 0.55)
        -- Subtle heroic hop arc on entry!
        local hopZ = math.sin(rawT * math.pi) * 0.45
        local heroActor = GetSlotActor(slotIdx)
        if heroActor and heroActor:IsValid() then
            heroActor.Location = base + FVector(dir.x * posDist, dir.y * posDist, hopZ)
            heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
        end

        if Battle.stateTimer <= 0 then
            local incoming = Battle.swapIncoming
            local outgoing = Battle.swapOutgoing
            if heroActor and heroActor:IsValid() then
                heroActor.Location = base + FVector(dir.x * 0.55, dir.y * 0.55, 0.0)
                heroActor.Rotation = FRotator(0, SLOT_YAWS[slotIdx] or 0.0, 0)
                SetBattleAnim(heroActor, "IsRunning", false)
                SetBattleAnim(heroActor, "DoLand", true)
            end
            SafePlayVFX(Actors.BattleVFX_Hero, base + FVector(dir.x * 0.55, dir.y * 0.55, 1.2), 2.1)
            SafePlaySound(SOUNDS.chime, 0.85, 1.35)
            StartCameraShake(0.30)

            Battle.log1 = string.format("🔄 교체 완료! [%s] 퇴장  /  신규 [%s] 전장 투입!!", outgoing.display, incoming.display)
            Battle.log2 = string.format("%s의 턴! 고유 스킬: %s (%s)", incoming.display, incoming.skillName, incoming.skillDesc)
            SetBattleBanner("🔄 전장 투입 :  " .. incoming.display .. "!!", 1.25)
            InputLock = 0.16
            BeginPlayerChoice(false)
        end

    elseif Battle.subState == "TIMING_INPUT" then
        Battle.timingElapsed = Battle.timingElapsed + dt
        Battle.timingPos = Battle.timingPos + Battle.timingDir * Battle.timingSpeed * dt
        if Battle.timingPos >= 0.98 then
            Battle.timingPos = 0.98
            Battle.timingDir = -1
        elseif Battle.timingPos <= 0.02 then
            Battle.timingPos = 0.02
            Battle.timingDir = 1
        end
        SetChildSlider(UI.Battle, "TimingSlider", Battle.timingPos)

        if InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmTimingInput()
        elseif Battle.timingElapsed >= 2.8 then
            ConfirmTimingInput()
        end

    -- [종곤 · 활 딜러] 속사 연속 타이밍 입력
    elseif Battle.subState == "RAPID_FIRE_INPUT" then
        Battle.timingElapsed = Battle.timingElapsed + dt
        Battle.timingPos = Battle.timingPos + Battle.timingDir * Battle.timingSpeed * dt
        if Battle.timingPos >= 0.98 then
            Battle.timingPos = 0.98
            Battle.timingDir = -1
        elseif Battle.timingPos <= 0.02 then
            Battle.timingPos = 0.02
            Battle.timingDir = 1
        end
        SetChildSlider(UI.Battle, "TimingSlider", Battle.timingPos)

        if InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmRapidFireShot(false)
        elseif Battle.timingElapsed >= 2.3 then
            ConfirmRapidFireShot(true)
        end

    -- [석원 · 마법사 딜러] 제한시간 연속 QTE 마법 캐스팅!
    elseif Battle.subState == "MAGE_QTE" then
        Battle.qteTimer = Battle.qteTimer - dt
        RefreshQteUI()

        if InputLock <= 0 and Battle.qteCurrent then
            local targetKey = Battle.qteCurrent.key
            if pressed[targetKey] then
                Battle.qteHits = (Battle.qteHits or 0) + 1
                Run.perfectHits = Run.perfectHits + 1
                SafePlaySound(SOUNDS.chime, 0.72, math.min(1.9, 1.0 + Battle.qteHits * 0.09))
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[Battle.activeSlot] + FVector(0, 0, 1.5), 1.0 + math.min(1.2, Battle.qteHits * 0.12))
                SetChildText(UI.Battle, "QteFeedbackText",
                    string.format("⚡ 영창 성공 +%d! 계속 다음 키를 빠르게 입력하세요!", Battle.qteHits))
                PickNextQteKey()
                RefreshQteUI()
            else
                -- Check if a wrong QTE key was pressed
                for _, item in ipairs(QTE_KEY_POOL) do
                    if item.key ~= targetKey and pressed[item.key] then
                        SafePlaySound(SOUNDS.step, 0.45, 0.65)
                        SetChildText(UI.Battle, "QteFeedbackText",
                            string.format("⚠ 오입력! 표시된 키 %s 를 누르세요!", Battle.qteCurrent.label))
                        break
                    end
                end
            end
        end

        if Battle.qteTimer <= 0 then
            local hits = Battle.qteHits or 0
            local mult = 1.0 + hits * 0.28
            local active = GetActiveHero()
            Run.totalTurns = Run.totalTurns + 1
            ExecutePlayerDamage(mult, string.format("✨ 주문 QTE %d연타 (x%.2f) ✨", hits, mult), GetHeroEffectiveAtk(active), true)
        end

    elseif Battle.subState == "PLAYER_ACTION" then
        Battle.stateTimer = Battle.stateTimer - dt
        local heroActor = GetSlotActor(Battle.activeSlot)
        if heroActor and heroActor:IsValid() and not Battle.pendingRanged then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 0.90)
            local lunge = 0.55 + math.sin(progress * math.pi) * 2.4
            local dir = Dir2DToEnemy(SLOT_POSITIONS[Battle.activeSlot])
            heroActor.Location = SLOT_POSITIONS[Battle.activeSlot] + FVector(dir.x * lunge, dir.y * lunge, 0.0)
        end

        if not Battle.actionApplied and Battle.stateTimer <= 0.52 then
            Battle.actionApplied = true
            Battle.enemyHp = math.max(0, Battle.enemyHp - Battle.pendingDamage)
            SetBattleAnim(Actors.BattleEnemy, "DoHit", true)

            local isBig = (string.find(Battle.pendingGrade or "", "PERFECT") ~= nil) or (string.find(Battle.pendingGrade or "", "QTE") ~= nil)
            local vfxScale = isBig and 2.3 or (Battle.pendingIsSkill and 1.85 or 1.25)
            SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.5), vfxScale)
            SafePlaySound(isBig and SOUNDS.heavy or SOUNDS.hit, isBig and 0.85 or 0.7, isBig and 1.15 or 1.0)
            StartCameraShake(isBig and 0.95 or (Battle.pendingIsSkill and 0.6 or 0.35))
            if isBig or Battle.pendingIsSkill then
                StartHitStop(isBig and 0.10 or 0.06, 0.12)
            end
            RefreshBattleUI()
        end

        if Battle.stateTimer <= 0 then
            local active = GetActiveHero()
            if active and active.guarding then
                SetBattleAnim(GetSlotActor(Battle.activeSlot), "IsGuarding", true)
            end
            CheckPostDamageFlow(true)
        end

    -- [정환 코치님 · 소환사] 그림자 수호령 3D 협동 추격!
    elseif Battle.subState == "SUMMON_FOLLOWUP" then
        Battle.stateTimer = Battle.stateTimer - dt
        local sActor = Actors.BattleSummon
        if sActor and sActor:IsValid() then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 0.72)
            local lunge = math.sin(progress * math.pi) * 2.2
            local dir = Dir2DToEnemy(SUMMON_POS)
            sActor.Location = SUMMON_POS + FVector(dir.x * lunge, dir.y * lunge, math.sin(progress * math.pi) * 0.35)
        end
        if not Battle.summonApplied and Battle.stateTimer <= 0.36 then
            Battle.summonApplied = true
            local dmg = Battle.summonDmg or 24
            Battle.enemyHp = math.max(0, Battle.enemyHp - dmg)
            SetBattleAnim(Actors.BattleEnemy, "DoHit", true)
            SafePlayVFX(Actors.BattleVFX_Enemy, BattleEnemyBasePos + FVector(0, 0, 1.4), 1.8)
            SafePlaySound(SOUNDS.hit, 0.8, 1.3)
            StartCameraShake(0.45)
            RefreshBattleUI()
        end
        if Battle.stateTimer <= 0 then
            SyncSummonActorVisual()
            CheckPostDamageFlow(false)
        end

    elseif Battle.subState == "POST_SUPPORT" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            AdvanceAfterHeroAction()
        end

    elseif Battle.subState == "BOSS_PHASE2" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            AdvanceAfterHeroAction()
        end

    elseif Battle.subState == "PRE_ENEMY" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            BeginEnemyTurn()
        end

    -- 적 공격 직전 실시간 회피(EVADE) 타이밍!
    elseif Battle.subState == "ENEMY_EVADE_INPUT" then
        Battle.timingElapsed = Battle.timingElapsed + dt
        Battle.timingPos = Battle.timingPos + Battle.timingDir * Battle.timingSpeed * dt
        SetChildSlider(UI.Battle, "TimingSlider", math.min(0.98, Battle.timingPos))

        if InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"]) then
            ConfirmEvadeInput(false)
        elseif Battle.timingPos >= 0.98 or Battle.timingElapsed >= 1.65 then
            ConfirmEvadeInput(true)
        end

    elseif Battle.subState == "ENEMY_ACTION" then
        Battle.stateTimer = Battle.stateTimer - dt
        if not Battle.enemyWillChargeOnly and Actors.BattleEnemy and Actors.BattleEnemy:IsValid() then
            local progress = 1.0 - math.max(0, Battle.stateTimer / 1.10)
            local lunge = math.sin(progress * math.pi) * 2.3
            local tgtPos = SLOT_POSITIONS[Battle.pendingEnemyTargetSlot or 1] or SLOT_POSITIONS[1]
            local dir = Dir2DToEnemy(tgtPos)
            Actors.BattleEnemy.Location = BattleEnemyBasePos + FVector(-dir.x * lunge, -dir.y * lunge, 0.0)
        end

        if not Battle.enemyApplied and not Battle.enemyWillChargeOnly and Battle.stateTimer <= 0.60 then
            Battle.enemyApplied = true
            local raw = Battle.pendingEnemyRawDmg or 14

            if Battle.enemyEvaded then
                -- Perfect Evade! Dodge Roll animation + 0 damage!
                if Battle.pendingEnemyAoe then
                    for i = 1, 3 do
                        if Run.party[i].hp > 0 then
                            SetBattleAnim(GetSlotActor(i), "DoEvade", true)
                            SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.2), 1.3)
                        end
                    end
                    Battle.log1 = "✨ 파티 전원 완벽 회피!! 메테오 데미지 0!!"
                    SetBattleBanner("✨ PERFECT EVADE!! 파티 전원 회피! (0 DMG) ✨", 1.2)
                else
                    local idx = Battle.pendingEnemyTargetSlot or 1
                    local target = Run.party[idx]
                    SetBattleAnim(GetSlotActor(idx), "DoEvade", true)
                    SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[idx] + FVector(0, 0, 1.2), 1.5)
                    Battle.log1 = string.format("✨ [%s] 화려한 회피 성공!! 적의 공격을 완벽히 흘려냈습니다! (0 DMG)", target.name)
                    SetBattleBanner(string.format("✨ EVADE!! %s 완벽 회피! (0 DMG) ✨", target.name), 1.15)
                end
                Battle.log2 = "반격의 기회가 열렸습니다!"
                StartCameraShake(0.22)
            elseif Battle.pendingEnemyAoe then
                local totalDealt = 0
                for i = 1, 3 do
                    local m = Run.party[i]
                    if m.hp > 0 then
                        local dmg = math.max(2, raw + math.random(-2, 3))
                        if m.guarding then dmg = math.max(1, math.floor(dmg * 0.45)) end
                        m.hp = math.max(0, m.hp - dmg)
                        Run.totalDamageTaken = Run.totalDamageTaken + dmg
                        totalDealt = totalDealt + dmg
                        SetBattleAnim(GetSlotActor(i), m.hp <= 0 and "IsDead" or "DoHit", true)
                        SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[i] + FVector(0, 0, 1.3), 1.7)
                    end
                end
                SafePlaySound(SOUNDS.heavy, 0.85, 0.85)
                StartCameraShake(1.1)
                SetBattleBanner(string.format("☄ 심연 메테오! 파티 합계 -%d HP!", totalDealt), 1.1)
            else
                local idx = Battle.pendingEnemyTargetSlot or 1
                local target = Run.party[idx]
                local dmg = math.max(2, raw + math.random(-2, 3))
                if target.guarding then dmg = math.max(1, math.floor(dmg * 0.45)) end
                target.hp = math.max(0, target.hp - dmg)
                Run.totalDamageTaken = Run.totalDamageTaken + dmg
                SetBattleAnim(GetSlotActor(idx), target.hp <= 0 and "IsDead" or "DoHit", true)
                SafePlayVFX(Actors.BattleVFX_Hero, SLOT_POSITIONS[idx] + FVector(0, 0, 1.3), target.guarding and 0.9 or 1.5)
                SafePlaySound(SOUNDS.hit, 0.75, 0.85)
                StartCameraShake(target.guarding and 0.25 or 0.75)
                local berserkMsg = (target.passive == "BERSERK" and target.hp > 0) and " · 🔥 광기 ATK/SPD UP!!" or ""
                SetBattleBanner(
                    string.format("%s %s -%d HP%s", target.guarding and "🛡 방어!" or "💥 피격!", target.name, dmg, berserkMsg),
                    1.1
                )
            end
            RefreshBattleUI()
        end

        if Battle.stateTimer <= 0 then
            if Actors.BattleEnemy and Actors.BattleEnemy:IsValid() then
                Actors.BattleEnemy.Location = BattleEnemyBasePos
            end
            if #GetAliveActiveSlots() == 0 then
                if HasAnyAliveReserve() and EmergencyTagInReservesIfWiped() then
                    StartNewRound()
                else
                    Battle.subState = "DEFEAT"
                    Battle.stateTimer = 1.35
                    StartCameraFade(0.0, 0.75, 1.1, 0.35, 0.02, 0.04, true)
                    Battle.log1 = "출전·대기 원정대원 전원이 쓰러지고 말았다..."
                    Battle.log2 = "체크포인트에서 다시 도전할 수 있습니다."
                    SetBattleBanner("DEFEAT...", 1.3)
                    RefreshBattleUI()
                end
            else
                StartNewRound()
            end
        end

    elseif Battle.subState == "VICTORY" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            FinishBattleVictory()
        end

    elseif Battle.subState == "DEFEAT" then
        Battle.stateTimer = Battle.stateTimer - dt
        if Battle.stateTimer <= 0 then
            EnterGameOver()
        end
    end
end

-- ============================================================================
-- 7. GAME OVER, STAFF ROLL, RESULT & RANK
-- ============================================================================
EnterGameOver = function()
    State = "GAME_OVER"
    InputLock = 0.25
    ShowOnlyScreen(UI.GameOver, 25)
    local retryLabel = (Run.lastBattleId == "boss")
        and "▶  보스전부터 바로 재도전  [R / Enter]"
        or  "▶  직전 체크포인트에서 재도전  [R / Enter]"
    SetChildText(UI.GameOver, "LblRetryBoss", retryLabel)
end

local function RetryFromGameOver()
    ForEachAllHeroes(function(m)
        m.hp = m.maxHp
        m.mp = m.maxMp
    end)
    Run.potions = math.max(Run.potions, 3)
    StartCameraFade(0.8, 0.0, 0.45, 0.0, 0.0, 0.0, false)
    if Run.lastBattleId == "boss" then
        StartBattle("boss")
    else
        if Actors.Player and Actors.Player:IsValid() then
            Actors.Player:StopPathFollowing()
            Actors.Player.Location = Run.checkpointPos
            LockedPlayerPos = Run.checkpointPos
        end
        EnterField(false)
        ShowToast("체크포인트(" .. Run.checkpointName .. ")에서 원정대 전원 회복 후 복귀!", 3.5)
    end
end

local function RefreshCreditsPage()
    local page = STAFF_ROLL_PAGES[CreditsPageIndex]
    if not page then return end
    SetChildText(UI.Credits, "CreditsHeader", page.header)
    SetChildText(UI.Credits, "CreditsPage", string.format("%d / %d", CreditsPageIndex, #STAFF_ROLL_PAGES))
    for i = 1, 7 do
        SetChildText(UI.Credits, "CreditLine" .. i, page.lines[i] or "")
    end
    local isLast = (CreditsPageIndex >= #STAFF_ROLL_PAGES)
    local btnTxt = isLast
        and ((CreditsReturnState == "RESULT_RANK") and "최종 결과 & 랭크 보기  [Space / Enter / 클릭]" or "타이틀로 돌아가기  [Space / Enter / 클릭]")
        or  "다음 크레딧 페이지  [Space / Enter / 클릭]  |  [Tab] 건너뛰기"
    SetChildText(UI.Credits, "LblCreditsNext", btnTxt)
end

EnterStaffRoll = function(returnState)
    State = "STAFF_ROLL"
    CreditsReturnState = returnState or "RESULT_RANK"
    CreditsPageIndex = 1
    CreditsPageTimer = 0.0
    InputLock = 0.25
    ShowOnlyScreen(UI.Credits, 25)
    RefreshCreditsPage()
    if Actors.TitleCamera then
        SetViewTargetWithBlend(Actors.TitleCamera, 0.8, "EaseInOut", 2.0)
    end
    StartCameraFade(0.7, 0.0, 0.5, 0.0, 0.0, 0.0, false)
end

local function AdvanceCredits(skipAll)
    if skipAll or CreditsPageIndex >= #STAFF_ROLL_PAGES then
        if CreditsReturnState == "RESULT_RANK" then
            EnterResultScreen()
        else
            EnterTitle()
        end
    else
        CreditsPageIndex = CreditsPageIndex + 1
        CreditsPageTimer = 0.0
        InputLock = 0.18
        RefreshCreditsPage()
        SafePlaySound(SOUNDS.step, 0.35, 1.2)
    end
end

EnterResultScreen = function()
    State = "RESULT_RANK"
    InputLock = 0.25
    ShowOnlyScreen(UI.Result, 25)

    local s = ComputeScoreBreakdown()
    local prevBest = GetGameValue("JRPG_BestScore", 0)
    if s.total > prevBest then
        SetGameValue("JRPG_BestScore", s.total)
    end

    SetChildText(UI.Result, "StatTime",
        string.format("클리어 타임:  %s   (+%d pts)", FormatTime(Run.elapsedTime), s.timeScore))
    SetChildText(UI.Result, "StatTurns",
        string.format("총 전투 행동 수:  %d회   (+%d pts)", Run.totalTurns, s.turnScore))
    SetChildText(UI.Result, "StatDamage",
        string.format("받은 누적 데미지:  %d DMG   (-%d pts)", Run.totalDamageTaken, s.dmgPenalty))
    SetChildText(UI.Result, "StatPerfect",
        string.format("타이밍 PERFECT:  %d회   (+%d pts)", Run.perfectHits, s.perfectBonus))
    SetChildText(UI.Result, "StatGold",
        string.format("획득 골드:  %d G   (+%d pts)", Run.gold, s.goldBonus))
    SetChildText(UI.Result, "TotalScore",
        string.format("FINAL SCORE :  %d pts", s.total))
    SetChildText(UI.Result, "RankLetter", s.rank)
    SetChildText(UI.Result, "RankTitle", s.rankTitle)

    SafePlaySound(SOUNDS.chime, 0.7, 1.25)
    StartCameraFade(0.6, 0.0, 0.45, 0.0, 0.0, 0.0, false)
end

-- ============================================================================
-- 8. FIELD EXPLORATION, NPCs, PROPS & ENCOUNTERS
-- ============================================================================
local CurrentInteractTarget = nil

local function ExecuteFieldInteraction(target)
    if not target or State ~= "FIELD" then return end

    if target.kind == "INSTRUCTOR" then
        State = "NPC_DIALOGUE"
        local lines = {
            {
                banner = "정글 마을 · 전투 교관",
                speaker = "전투 교관 · 제4원정대 훈련소",
                line1 = Run.tutorialDone
                    and "훌륭한 파티 교체 연계였네! 다시 한 번 훈련 전투를 해볼 텐가?"
                    or  "환영하네! 전투 중 [5 / Q] 파티원 교체로 대기 중인 리나(암살자)나 브람(버서커)을 투입해 보게!",
                line2 = "공격/스킬 시 황금 구간에서 [SPACE / ENTER / 클릭]으로 1.5배 타격을 노려보게!",
            },
        }
        StartDialogue(lines, false, function()
            StartBattle("tutorial")
        end)

    elseif target.kind == "MEMBER1" then
        State = "NPC_DIALOGUE"
        StartDialogue({
            {
                banner = "정글 마을 · 파티 교체 팁",
                speaker = "암살자 · 리나",
                line1 = "제 '그림자 일섬'은 2.4배 치명타 데미지를 넣을 수 있어요! 보스전 마무리 때 교체 투입해 주세요!",
                line2 = "필드에서도 [Q]를 누르거나 파티원 카드를 두 번 클릭하면 대기 멤버와 바로 교체됩니다.",
            },
        }, false, function() EnterField(false) end)

    elseif target.kind == "MEMBER2" then
        State = "NPC_DIALOGUE"
        StartDialogue({
            {
                banner = "정글 마을 · 보스전 공략",
                speaker = "버서커 · 브람",
                line1 = "보스가 페이즈 2에서 전체 공격을 예고할 때 나를 투입해서 '대지 분쇄'를 쓰면 공격+방어가 동시에 된다!",
                line2 = "동쪽 안개의 초원에서 보물 상자·회복의 샘·세이브 크리스탈을 꼭 챙기고 보스방으로 가자!",
            },
        }, false, function() EnterField(false) end)

    elseif target.kind == "CHEST" then
        if Run.chestOpened then
            ShowToast("이미 열어본 보물 상자입니다.", 2.2)
            return
        end
        Run.chestOpened = true
        Run.gold = Run.gold + 150
        Run.potions = Run.potions + 2
        ForEachAllHeroes(function(m) m.atk = m.atk + 5 end)
        if Actors.Prop_ChestBeacon and Actors.Prop_ChestBeacon:IsValid() then
            Actors.Prop_ChestBeacon.Location = FVector(4.5, 6.5, -20.0)
        end
        SafePlayVFX(Actors.FieldVFX, FVector(4.5, 6.5, 1.5), 1.8)
        SafePlaySound(SOUNDS.chime, 0.7, 1.4)
        ShowToast("보물 상자 획득! 출전+대기 5인 전원 ATK +5, 포션 +2, +150 Gold!", 4.2)

    elseif target.kind == "HEAL" then
        ForEachAllHeroes(function(m) m.hp = m.maxHp; m.mp = m.maxMp end)
        SafePlayVFX(Actors.FieldVFX, FVector(8.5, -6.5, 1.6), 2.0)
        SafePlaySound(SOUNDS.chime, 0.7, 1.2)
        ShowToast("회복의 샘의 축복! 5인 원정대 전원 HP·MP 100% 완전 회복!", 3.5)

    elseif target.kind == "SAVE" then
        Run.saveActivated = true
        ForEachAllHeroes(function(m) m.hp = m.maxHp; m.mp = m.maxMp end)
        Run.checkpointName = "보스방 앞 세이브 크리스탈"
        Run.checkpointPos = BossGateCheckpointPos
        SafePlayVFX(Actors.FieldVFX, FVector(15.8, -4.0, 1.8), 2.1)
        SafePlaySound(SOUNDS.chime, 0.75, 1.05)
        ShowToast("세이브 포인트 기록 완료! 5인 전원 완전 회복! 동쪽 '마왕의 제단'으로!", 4.0)
    end
end

local function UpdateFieldHUDAndTriggers(dt, pressed)
    local player = Actors.Player
    if not player or not player:IsValid() then return end

    Run.elapsedTime = Run.elapsedTime + dt
    if Run.encounterCooldown > 0 then
        Run.encounterCooldown = Run.encounterCooldown - dt
    end

    if InputLock <= 0 then
        if pressed["1"] then SelectFieldSlot(1)
        elseif pressed["2"] then SelectFieldSlot(2)
        elseif pressed["3"] then SelectFieldSlot(3)
        elseif pressed["Q"] then SwapFieldSlotWithReserve()
        elseif pressed["MouseClick"] then
            local nx, ny = GetNormalizedMouse()
            local slot = HitTestNormRects(FIELD_PARTY_RECTS, nx, ny)
            if slot then SelectFieldSlot(slot) end
        end
    end

    local pos = player.Location
    LockedPlayerPos = pos

    local zoneName = "정글 마을 · 제4원정대 전초기지"
    if pos.x >= 17.5 then
        zoneName = "마왕의 제단 · 최종 보스 구역"
    elseif pos.x >= -5.5 then
        zoneName = "안개의 초원 & 던전 회랑"
    end

    local objective = "목표: 동쪽 '마왕의 제단'으로 진입해 최종 보스를 격파하세요!"
    if not Run.tutorialDone then
        objective = "목표: 마을 교관 NPC와 대화해 튜토리얼 전투 완료 ([Q]로 대기 파티원 교체 가능)"
    elseif not Run.chestOpened then
        objective = "목표: 필드 적 격파 & 북쪽 보물 상자/남쪽 회복의 샘 탐색 후 보스방으로!"
    elseif not Run.saveActivated then
        objective = "목표: 보스방 앞 보라색 세이브 크리스탈 기록 후 마왕의 제단 진입!"
    end

    local liveScore = ComputeScoreBreakdown().total
    SetChildText(UI.FieldHUD, "ZoneTitle", zoneName)
    SetChildText(UI.FieldHUD, "ObjectiveText", objective)
    SetChildText(UI.FieldHUD, "TimerText",
        string.format("TIME  %s   |   예상 SCORE  %d", FormatTime(Run.elapsedTime), liveScore))
    SetChildText(UI.FieldHUD, "GoldKillsText",
        string.format("GOLD %d G  |  포션 x%d  |  처치 %d/3", Run.gold, Run.potions, Run.enemiesDefeated))
    SetChildText(UI.FieldHUD, "CheckpointText", "체크포인트: " .. Run.checkpointName)

    local resNames = {}
    for _, rm in ipairs(Run.reserve) do table.insert(resNames, rm.name) end
    SetChildText(UI.FieldHUD, "FieldPartyHeader",
        string.format("출전 3인 (Lv.%d)  |  대기 %d인: %s",
            Run.level, #Run.reserve, table.concat(resNames, ", ")))
    for i = 1, 3 do
        local m = Run.party[i]
        local prefix = (i == Run.leaderIndex) and "▶ " or string.format("[%d] ", i)
        SetChildText(UI.FieldHUD, "FieldCharTitle" .. i, prefix .. m.display)
        SetChildText(UI.FieldHUD, "FieldHpText" .. i, string.format("HP %d/%d", m.hp, m.maxHp))
        SetChildSlider(UI.FieldHUD, "FieldHpBar" .. i, m.hp / math.max(1, m.maxHp))
        SetChildText(UI.FieldHUD, "FieldMpText" .. i, string.format("MP %d/%d", m.mp, m.maxMp))
        SetChildSlider(UI.FieldHUD, "FieldMpBar" .. i, m.mp / math.max(1, m.maxMp))
    end

    if ToastTimer > 0 then
        ToastTimer = ToastTimer - dt
        if ToastTimer <= 0 then
            SetChildVisible(UI.FieldHUD, "ToastPanel", false)
        end
    end

    local candidates = {
        { kind = "INSTRUCTOR", actor = Actors.NPC_Instructor, radius = 3.2, label = "[E] 교관과 대화 (튜토리얼 전투)" },
        { kind = "MEMBER1",    actor = Actors.NPC_Member1,    radius = 3.0, label = "[E] 리나(대기 암살자)와 대화하기" },
        { kind = "MEMBER2",    actor = Actors.NPC_Member2,    radius = 3.0, label = "[E] 브람(대기 버서커)과 대화하기" },
        { kind = "CHEST",      actor = Actors.Prop_Chest,     radius = 3.0, label = Run.chestOpened and "[E] 빈 보물 상자" or "[E] 황금 보물 상자 열기" },
        { kind = "HEAL",       actor = Actors.Prop_HealFountain, radius = 3.2, label = "[E] 회복의 샘 마시기 (5인 전원 100%)" },
        { kind = "SAVE",       actor = Actors.Prop_SaveCrystal,  radius = 3.2, label = "[E] 세이브 크리스탈 기록 (보스전 대비)" },
    }

    local bestTarget, bestDist = nil, 999
    for _, c in ipairs(candidates) do
        if c.actor and c.actor:IsValid() then
            local d = Dist2D(pos, c.actor.Location)
            if d <= c.radius and d < bestDist then
                bestDist = d
                bestTarget = c
            end
        end
    end

    CurrentInteractTarget = bestTarget
    if bestTarget then
        SetChildText(UI.FieldHUD, "InteractLabel", bestTarget.label)
        SetChildVisible(UI.FieldHUD, "BtnInteract", true)
        if InputLock <= 0 and pressed["E"] then
            ExecuteFieldInteraction(bestTarget)
            return
        end
    else
        SetChildVisible(UI.FieldHUD, "BtnInteract", false)
    end

    if Run.encounterCooldown <= 0 then
        local encounters = {
            { id = "goblin", actor = Actors.Enemy_Goblin, radius = 2.8 },
            { id = "knight", actor = Actors.Enemy_Knight, radius = 2.8 },
            { id = "boss",   actor = Actors.Enemy_Boss,   radius = 5.2 },
        }
        for _, enc in ipairs(encounters) do
            if not Run.defeated[enc.id] and enc.actor and enc.actor:IsValid() then
                if Dist2D(pos, enc.actor.Location) <= enc.radius then
                    StartBattle(enc.id)
                    return
                end
            end
        end
    end

    if InputLock <= 0 and pressed["F9"] then
        WarpToBossArea()
    end
end

-- ============================================================================
-- 9. WIDGET CREATION & CLICK BINDINGS
-- ============================================================================
local function BindButton(root, btnName, fn)
    if not root or not root:IsValid() then return end
    local btn = root:Find(btnName)
    if btn then btn:BindClick(fn) end
end

local function InitWidgets()
    UI.Boot     = CreateWidget("Content/UI/JRPG/JRPG_Boot.widget")
    UI.Title    = CreateWidget("Content/UI/JRPG/JRPG_Title.widget")
    UI.Dialogue = CreateWidget("Content/UI/JRPG/JRPG_Dialogue.widget")
    UI.FieldHUD = CreateWidget("Content/UI/JRPG/JRPG_FieldHUD.widget")
    UI.Battle   = CreateWidget("Content/UI/JRPG/JRPG_Battle.widget")
    UI.Help     = CreateWidget("Content/UI/JRPG/JRPG_Help.widget")
    UI.Credits  = CreateWidget("Content/UI/JRPG/JRPG_Credits.widget")
    UI.Result   = CreateWidget("Content/UI/JRPG/JRPG_Result.widget")
    UI.GameOver = CreateWidget("Content/UI/JRPG/JRPG_GameOver.widget")

    -- Boot
    BindButton(UI.Boot, "BtnBootSkip", function()
        if State == "BOOT_SPLASH" and InputLock <= 0 then EnterTitle() end
    end)

    -- Title
    BindButton(UI.Title, "BtnNewGame",   function() ActivateTitleOption(1) end)
    BindButton(UI.Title, "BtnHowToPlay", function() ActivateTitleOption(2) end)
    BindButton(UI.Title, "BtnCredits",   function() ActivateTitleOption(3) end)
    BindButton(UI.Title, "BtnQuit",      function() ActivateTitleOption(4) end)

    -- Dialogue
    BindButton(UI.Dialogue, "BtnAdvance", function()
        if (State == "INTRO_CUTSCENE" or State == "NPC_DIALOGUE" or State == "ENDING_CUTSCENE")
           and not HelpOpen and InputLock <= 0 then
            AdvanceDialogue()
        end
    end)
    BindButton(UI.Dialogue, "BtnSkip", function()
        if (State == "INTRO_CUTSCENE" or State == "ENDING_CUTSCENE") and not HelpOpen and InputLock <= 0 then
            SkipDialogue()
        end
    end)

    -- Field HUD
    BindButton(UI.FieldHUD, "BtnFieldChar1", function() SelectFieldSlot(1) end)
    BindButton(UI.FieldHUD, "BtnFieldChar2", function() SelectFieldSlot(2) end)
    BindButton(UI.FieldHUD, "BtnFieldChar3", function() SelectFieldSlot(3) end)
    BindButton(UI.FieldHUD, "BtnInteract", function()
        if State == "FIELD" and not HelpOpen and CurrentInteractTarget then
            ExecuteFieldInteraction(CurrentInteractTarget)
        end
    end)
    BindButton(UI.FieldHUD, "BtnHelp", function()
        if State == "FIELD" and InputLock <= 0 then ToggleHelp() end
    end)
    BindButton(UI.FieldHUD, "BtnBossWarp", function()
        if State == "FIELD" and not HelpOpen and InputLock <= 0 then WarpToBossArea() end
    end)

    -- Battle Commands + Reserve Member Swap Panel (3 Reserve Slots)!
    BindButton(UI.Battle, "BtnAttack", function() TriggerBattleCommand("ATTACK") end)
    BindButton(UI.Battle, "BtnSkill",  function() TriggerBattleCommand("SKILL") end)
    BindButton(UI.Battle, "BtnSkill2", function() TriggerBattleCommand("SKILL2") end)
    BindButton(UI.Battle, "BtnGuard",  function() TriggerBattleCommand("GUARD") end)
    BindButton(UI.Battle, "BtnPotion", function() TriggerBattleCommand("POTION") end)
    BindButton(UI.Battle, "BtnSwitch", function() TriggerBattleCommand("SWITCH") end)
    -- Clicking the active turn party card also opens Reserve Member Swap!
    BindButton(UI.Battle, "BtnPartySlot1", function() if Battle.activeSlot == 1 then OpenReserveSwapMenu() end end)
    BindButton(UI.Battle, "BtnPartySlot2", function() if Battle.activeSlot == 2 then OpenReserveSwapMenu() end end)
    BindButton(UI.Battle, "BtnPartySlot3", function() if Battle.activeSlot == 3 then OpenReserveSwapMenu() end end)
    -- Reserve Substitution Modal Buttons (3 Reserve Members)
    BindButton(UI.Battle, "BtnSwapReserve1", function() ConfirmReserveSwap(1) end)
    BindButton(UI.Battle, "BtnSwapReserve2", function() ConfirmReserveSwap(2) end)
    BindButton(UI.Battle, "BtnSwapReserve3", function() ConfirmReserveSwap(3) end)
    BindButton(UI.Battle, "BtnSwapCancel",   function() CloseReserveSwapMenu() end)

    BindButton(UI.Battle, "BtnTimingHit", function()
        HandleTimingClick()
    end)

    -- Help / Credits / Result / GameOver
    BindButton(UI.Help, "BtnCloseHelp", function()
        if HelpOpen then ToggleHelp(false) end
    end)
    BindButton(UI.Credits, "BtnCreditsNext", function()
        if State == "STAFF_ROLL" and not HelpOpen and InputLock <= 0 then AdvanceCredits(false) end
    end)
    BindButton(UI.Result, "BtnReturnTitle", function()
        if State == "RESULT_RANK" and not HelpOpen and InputLock <= 0 then
            ResetRunState()
            EnterTitle()
        end
    end)
    BindButton(UI.GameOver, "BtnRetryBoss", function()
        if State == "GAME_OVER" and not HelpOpen and InputLock <= 0 then RetryFromGameOver() end
    end)
    BindButton(UI.GameOver, "BtnGameOverTitle", function()
        if State == "GAME_OVER" and not HelpOpen and InputLock <= 0 then
            ResetRunState()
            EnterTitle()
        end
    end)
end

-- ============================================================================
-- 10. LIFECYCLE (BeginPlay / Tick / EndPlay)
-- ============================================================================
function BeginPlay()
    local names = {
        "Player", "TitleCamera", "CutsceneCamera", "BattleCamera",
        "BattleHero_1", "BattleHero_2", "BattleHero_3", "BattleEnemy", "BattleSummon",
        "BattleTurnMarker", "BattleTurnLight",
        "BattleVFX_Enemy", "BattleVFX_Hero", "FieldVFX",
        "NPC_Instructor", "NPC_Member1", "NPC_Member2",
        "Enemy_Goblin", "Enemy_Knight", "Enemy_Boss",
        "Prop_Chest", "Prop_ChestBeacon", "Prop_HealFountain", "Prop_SaveCrystal",
    }
    for _, n in ipairs(names) do
        Actors[n] = GetActorByName(n)
    end
    if not Actors.Player then
        Actors.Player = GetPlayerPawn()
    end
    if Actors.Player and Actors.Player:IsValid() then
        PlayerStartPos = Actors.Player.Location
        LockedPlayerPos = PlayerStartPos
    end

    for _, k in ipairs({ "Enemy_Goblin", "Enemy_Knight", "Enemy_Boss" }) do
        if Actors[k] and Actors[k]:IsValid() then
            SavedEnemyPositions[k] = Actors[k].Location
        end
    end

    for _, vfxName in ipairs({ "BattleVFX_Enemy", "BattleVFX_Hero", "FieldVFX" }) do
        local a = Actors[vfxName]
        if a and a:IsValid() then
            pcall(function()
                a:SetParticleTexture("Engine/SubUV/StarParticle.png")
                a:SetSubUVSize(4, 4)
                a:SetParticleFrameRate(24.0)
            end)
        end
    end

    InitWidgets()
    ResetRunState()
    EnterBootSplash()
    print("[JRPG Prototype] 3-Active + 2-Reserve Substitution JRPG Ready!")
end

function EndPlay()
    for _, w in pairs(UI) do
        if w and w:IsValid() then
            w:Destroy()
        end
    end
    UI = {}
    ActiveScreenWidget = nil
    HelpAttached = false
    pcall(function() obj:StopAudio() end)
end

function Tick(dt)
    local safeDt = math.min(dt, 0.05)
    local pressed = UpdateInputEdges()

    if InputLock > 0 then
        InputLock = InputLock - safeDt
    end

    if (State ~= "FIELD" or HelpOpen) and Actors.Player and Actors.Player:IsValid() then
        Actors.Player:StopPathFollowing()
        Actors.Player.Location = LockedPlayerPos
    end

    if InputLock <= 0 and (pressed["F1"] or pressed["H"]) and State ~= "BOOT_SPLASH" then
        ToggleHelp()
        return
    end
    if HelpOpen then
        if InputLock <= 0 and (pressed["Enter"] or pressed["Space"] or pressed["Backspace"]) then
            ToggleHelp(false)
        end
        return
    end

    if (State == "BOOT_SPLASH" or State == "TITLE" or State == "STAFF_ROLL" or State == "RESULT_RANK")
       and Actors.TitleCamera and Actors.TitleCamera:IsValid() then
        TitleOrbitAngle = TitleOrbitAngle + safeDt * 0.14
        local cx = 2.0 + math.cos(TitleOrbitAngle) * 18.0
        local cy = -13.5 + math.sin(TitleOrbitAngle * 0.7) * 4.0
        AimCamera(Actors.TitleCamera, FVector(cx, cy, 8.8), FVector(2.0, 0.0, 1.4))
    end

    if State == "BOOT_SPLASH" then
        BootTimer = BootTimer + safeDt
        if BootTimer >= 2.6 or (InputLock <= 0 and (pressed["Space"] or pressed["Enter"] or pressed["MouseClick"])) then
            EnterTitle()
        end

    elseif State == "TITLE" then
        local nx, ny = GetNormalizedMouse()
        local hoveredIdx = HitTestNormRects(TITLE_BTN_RECTS, nx, ny)
        if hoveredIdx and hoveredIdx ~= TitleCursor then
            TitleCursor = hoveredIdx
            UpdateTitleMenuHighlights()
        end

        if InputLock <= 0 then
            if pressed["MouseClick"] and hoveredIdx then
                ActivateTitleOption(hoveredIdx)
            elseif pressed["W"] or pressed["Up"] then
                TitleCursor = ((TitleCursor - 2) % 4) + 1
                UpdateTitleMenuHighlights()
                SafePlaySound(SOUNDS.step, 0.35, 1.2)
            elseif pressed["S"] or pressed["Down"] then
                TitleCursor = (TitleCursor % 4) + 1
                UpdateTitleMenuHighlights()
                SafePlaySound(SOUNDS.step, 0.35, 1.0)
            elseif pressed["Enter"] or pressed["Space"] then
                ActivateTitleOption(TitleCursor)
            end
        end

    elseif State == "INTRO_CUTSCENE" or State == "NPC_DIALOGUE" or State == "ENDING_CUTSCENE" then
        if InputLock <= 0 then
            if pressed["Tab"] and DialogueSkippable then
                SkipDialogue()
            elseif pressed["Space"] or pressed["Enter"] then
                AdvanceDialogue()
            end
        end

    elseif State == "FIELD" then
        UpdateFieldHUDAndTriggers(safeDt, pressed)

    elseif State == "BATTLE" then
        TickBattle(safeDt, pressed)

    elseif State == "GAME_OVER" then
        if InputLock <= 0 then
            if pressed["R"] or pressed["Enter"] or pressed["Space"] then
                RetryFromGameOver()
            elseif pressed["T"] then
                ResetRunState()
                EnterTitle()
            end
        end

    elseif State == "STAFF_ROLL" then
        CreditsPageTimer = CreditsPageTimer + safeDt
        if CreditsPageTimer >= 5.2 then
            AdvanceCredits(false)
        elseif InputLock <= 0 then
            if pressed["Tab"] then
                AdvanceCredits(true)
            elseif pressed["Space"] or pressed["Enter"] then
                AdvanceCredits(false)
            end
        end

    elseif State == "RESULT_RANK" then
        if InputLock <= 0 and (pressed["Enter"] or pressed["Space"]) then
            ResetRunState()
            EnterTitle()
        end
    end
end
