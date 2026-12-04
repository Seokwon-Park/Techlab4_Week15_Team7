-- 화면 표시 (소유: D): 위젯 생성, 텍스트와 게이지 갱신, 대화창, 토스트
-- 규칙과 수치는 여기서 바꾸지 않는다. 버튼을 눌렀을 때 할 일은 jrpg_main.lua가 연결한다.

local S         = require("jrpg_session")
local Util      = require("jrpg_util")
local PartyData = require("jrpg_data_party")
local Text      = require("jrpg_text")

local M = { W = {} }             -- W: 이름 -> 위젯 (Boot, Title, Dialogue, FieldHUD, Battle, ...)
local W, Actors, Run = M.W, S.Actors, S.Run
local SOUNDS = Util.SOUNDS

-- 마우스 판정 영역 (화면 비율). 위젯에서 버튼을 옮기면 같이 고친다.
M.TITLE_BTN_RECTS = {
    { idx = 1, x0 = 0.11, y0 = 0.410, x1 = 0.44, y1 = 0.485 },
    { idx = 2, x0 = 0.11, y0 = 0.505, x1 = 0.44, y1 = 0.575 },
    { idx = 3, x0 = 0.11, y0 = 0.595, x1 = 0.44, y1 = 0.665 },
    { idx = 4, x0 = 0.11, y0 = 0.685, x1 = 0.44, y1 = 0.755 },
}

M.FIELD_PARTY_RECTS = {
    { idx = 1, x0 = 0.028, y0 = 0.785, x1 = 0.196, y1 = 0.970 },
    { idx = 2, x0 = 0.203, y0 = 0.785, x1 = 0.371, y1 = 0.970 },
    { idx = 3, x0 = 0.378, y0 = 0.785, x1 = 0.546, y1 = 0.970 },
}

local ActiveScreenWidget = nil
local HelpAttached = false
local ToastTimer = 0.0

local ActiveDialogue = nil
local DialogueIndex = 1
local DialogueOnFinish = nil
local DialogueSkippable = true

-- ============================================================================
-- 위젯 공통
-- ============================================================================
function M.CreateWidgets()
    W.Boot     = CreateWidget("Content/UI/JRPG/JRPG_Boot.widget")
    W.Title    = CreateWidget("Content/UI/JRPG/JRPG_Title.widget")
    W.Dialogue = CreateWidget("Content/UI/JRPG/JRPG_Dialogue.widget")
    W.FieldHUD = CreateWidget("Content/UI/JRPG/JRPG_FieldHUD.widget")
    W.Battle   = CreateWidget("Content/UI/JRPG/JRPG_Battle.widget")
    W.Help     = CreateWidget("Content/UI/JRPG/JRPG_Help.widget")
    W.Credits  = CreateWidget("Content/UI/JRPG/JRPG_Credits.widget")
    W.Result   = CreateWidget("Content/UI/JRPG/JRPG_Result.widget")
    W.GameOver = CreateWidget("Content/UI/JRPG/JRPG_GameOver.widget")
end

function M.DestroyWidgets()
    for _, w in pairs(W) do
        if w and w:IsValid() then
            w:Destroy()
        end
    end
    for k in pairs(W) do W[k] = nil end
    ActiveScreenWidget = nil
    HelpAttached = false
end

function M.BindButton(root, btnName, fn)
    if not root or not root:IsValid() then return end
    local btn = root:Find(btnName)
    if btn then btn:BindClick(fn) end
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

M.SetChildText = SetChildText
M.SetChildVisible = SetChildVisible
M.SetChildSlider = SetChildSlider

function M.ShowOnlyScreen(widget, zOrder)
    if ActiveScreenWidget and ActiveScreenWidget:IsValid() and ActiveScreenWidget ~= widget then
        ActiveScreenWidget:RemoveFromViewport()
    end
    ActiveScreenWidget = widget
    if widget and widget:IsValid() then
        widget:AddToViewport(zOrder or 15)
        widget.Visible = true
    end
end

function M.ShowToast(msg, duration)
    ToastTimer = duration or 3.4
    SetChildText(W.FieldHUD, "ToastText", msg)
    SetChildVisible(W.FieldHUD, "ToastPanel", true)
end

function M.TickToast(dt)
    if ToastTimer > 0 then
        ToastTimer = ToastTimer - dt
        if ToastTimer <= 0 then
            SetChildVisible(W.FieldHUD, "ToastPanel", false)
        end
    end
end

function M.ToggleHelp(forceState)
    local nextOpen = (forceState ~= nil) and forceState or (not S.HelpOpen)
    S.HelpOpen = nextOpen
    if W.Help and W.Help:IsValid() then
        if S.HelpOpen and not HelpAttached then
            W.Help:AddToViewport(50)
            W.Help.Visible = true
            HelpAttached = true
        elseif not S.HelpOpen and HelpAttached then
            W.Help:RemoveFromViewport()
            HelpAttached = false
        end
    end
    S.InputLock = 0.18
    Util.SafePlaySound(SOUNDS.step, 0.35, S.HelpOpen and 1.25 or 0.9)
end

-- ============================================================================
-- 타이틀, 결과, 크레딧
-- ============================================================================
function M.RefreshTitleMenu(cursor)
    local labels = {
        { "LblNewGame",   "새 게임 시작  (New Game)" },
        { "LblHowToPlay", "조작 방법  (How to Play · F1)" },
        { "LblCredits",   "제작진  (Credits)" },
        { "LblQuit",      "부트 화면 / 종료 안내  (ESC 종료)" },
    }
    for i, item in ipairs(labels) do
        local prefix = (i == cursor) and "▶  " or "   "
        SetChildText(W.Title, item[1], prefix .. item[2])
    end

    local best = math.floor(GetGameValue("JRPG_BestScore", 0))
    if best > 0 then
        SetChildText(W.Title, "TitleBestScore", string.format("최고 원정 스코어:  %d pts", best))
    else
        SetChildText(W.Title, "TitleBestScore", "최고 원정 스코어:  기록 없음 (첫 도전을 시작하세요!)")
    end
end

function M.RefreshCreditsPage(pageIndex, returnState)
    local page = Text.STAFF_ROLL_PAGES[pageIndex]
    if not page then return end
    SetChildText(W.Credits, "CreditsHeader", page.header)
    SetChildText(W.Credits, "CreditsPage", string.format("%d / %d", pageIndex, #Text.STAFF_ROLL_PAGES))
    for i = 1, 7 do
        SetChildText(W.Credits, "CreditLine" .. i, page.lines[i] or "")
    end
    local isLast = (pageIndex >= #Text.STAFF_ROLL_PAGES)
    local btnTxt = isLast
        and ((returnState == "RESULT_RANK") and "최종 결과 & 랭크 보기  [Space / Enter / 클릭]" or "타이틀로 돌아가기  [Space / Enter / 클릭]")
        or  "다음 크레딧 페이지  [Space / Enter / 클릭]  |  [Tab] 건너뛰기"
    SetChildText(W.Credits, "LblCreditsNext", btnTxt)
end

function M.RefreshResult(s)
    SetChildText(W.Result, "StatTime",
        string.format("클리어 타임:  %s   (+%d pts)", Util.FormatTime(Run.elapsedTime), s.timeScore))
    SetChildText(W.Result, "StatTurns",
        string.format("총 전투 행동 수:  %d회   (+%d pts)", Run.totalTurns, s.turnScore))
    SetChildText(W.Result, "StatDamage",
        string.format("받은 누적 데미지:  %d DMG   (-%d pts)", Run.totalDamageTaken, s.dmgPenalty))
    SetChildText(W.Result, "StatPerfect",
        string.format("타이밍 PERFECT:  %d회   (+%d pts)", Run.perfectHits, s.perfectBonus))
    SetChildText(W.Result, "StatGold",
        string.format("획득 골드:  %d G   (+%d pts)", Run.gold, s.goldBonus))
    SetChildText(W.Result, "TotalScore",
        string.format("FINAL SCORE :  %d pts", s.total))
    SetChildText(W.Result, "RankLetter", s.rank)
    SetChildText(W.Result, "RankTitle", s.rankTitle)
end

-- ============================================================================
-- 대화창
-- ============================================================================
local function ShowCurrentDialogueBeat()
    local beat = ActiveDialogue and ActiveDialogue[DialogueIndex]
    if not beat then
        if DialogueOnFinish then DialogueOnFinish() end
        return
    end
    SetChildText(W.Dialogue, "SceneBanner", beat.banner or "DIALOGUE")
    SetChildText(W.Dialogue, "SpeakerName", beat.speaker or "원정대")
    SetChildText(W.Dialogue, "DialogueLine1", beat.line1 or "")
    SetChildText(W.Dialogue, "DialogueLine2", beat.line2 or "")
    local more = DialogueIndex < #ActiveDialogue
    SetChildText(W.Dialogue, "NextPrompt",
        more and string.format("(%d/%d) [Space / Enter / 클릭] 다음 ▶", DialogueIndex, #ActiveDialogue)
             or  string.format("(%d/%d) [Space / Enter / 클릭] 완료 ▶", DialogueIndex, #ActiveDialogue))
    if beat.camPos and beat.camTarget and Actors.CutsceneCamera then
        Util.AimCamera(Actors.CutsceneCamera, beat.camPos, beat.camTarget)
        SetViewTargetWithBlend(Actors.CutsceneCamera, 0.55, "EaseInOut", 2.0)
    end
end

function M.StartDialogue(lines, skippable, onFinish)
    ActiveDialogue = lines
    DialogueIndex = 1
    DialogueSkippable = skippable
    DialogueOnFinish = onFinish
    S.InputLock = 0.22
    M.ShowOnlyScreen(W.Dialogue, 20)
    SetChildVisible(W.Dialogue, "BtnSkip", skippable)
    ShowCurrentDialogueBeat()
end

function M.AdvanceDialogue()
    if not ActiveDialogue then return end
    Util.SafePlaySound(SOUNDS.step, 0.35, 1.35)
    DialogueIndex = DialogueIndex + 1
    if DialogueIndex > #ActiveDialogue then
        local cb = DialogueOnFinish
        ActiveDialogue = nil
        DialogueOnFinish = nil
        if cb then cb() end
    else
        ShowCurrentDialogueBeat()
        S.InputLock = 0.18
    end
end

function M.SkipDialogue()
    if not DialogueSkippable or not ActiveDialogue then return end
    local cb = DialogueOnFinish
    ActiveDialogue = nil
    DialogueOnFinish = nil
    Util.SafePlaySound(SOUNDS.chime, 0.45, 1.2)
    if cb then cb() end
end

function M.IsDialogueSkippable()
    return DialogueSkippable
end

-- ============================================================================
-- 필드 HUD
-- ============================================================================
function M.RefreshFieldHUD(pos)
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

    local liveScore = S.ComputeScoreBreakdown().total
    SetChildText(W.FieldHUD, "ZoneTitle", zoneName)
    SetChildText(W.FieldHUD, "ObjectiveText", objective)
    SetChildText(W.FieldHUD, "TimerText",
        string.format("TIME  %s   |   예상 SCORE  %d", Util.FormatTime(Run.elapsedTime), liveScore))
    SetChildText(W.FieldHUD, "GoldKillsText",
        string.format("GOLD %d G  |  포션 x%d  |  처치 %d/3", Run.gold, Run.potions, Run.enemiesDefeated))
    SetChildText(W.FieldHUD, "CheckpointText", "체크포인트: " .. Run.checkpointName)

    local resNames = {}
    for _, rm in ipairs(Run.reserve) do table.insert(resNames, rm.name) end
    SetChildText(W.FieldHUD, "FieldPartyHeader",
        string.format("출전 3인 (Lv.%d)  |  대기 %d인: %s",
            Run.level, #Run.reserve, table.concat(resNames, ", ")))
    for i = 1, 3 do
        local m = Run.party[i]
        local prefix = (i == Run.leaderIndex) and "▶ " or string.format("[%d] ", i)
        SetChildText(W.FieldHUD, "FieldCharTitle" .. i, prefix .. m.display)
        SetChildText(W.FieldHUD, "FieldHpText" .. i, string.format("HP %d/%d", m.hp, m.maxHp))
        SetChildSlider(W.FieldHUD, "FieldHpBar" .. i, m.hp / math.max(1, m.maxHp))
        SetChildText(W.FieldHUD, "FieldMpText" .. i, string.format("MP %d/%d", m.mp, m.maxMp))
        SetChildSlider(W.FieldHUD, "FieldMpBar" .. i, m.mp / math.max(1, m.maxMp))
    end
end

-- ============================================================================
-- 전투 HUD
-- ============================================================================
function M.SetTimingZoneVisual(useWide)
    SetChildVisible(W.Battle, "TimingGreatZone", not useWide)
    SetChildVisible(W.Battle, "TimingPerfectZone", not useWide)
    SetChildVisible(W.Battle, "TimingGreatZoneWide", useWide)
    SetChildVisible(W.Battle, "TimingPerfectZoneWide", useWide)
end

function M.RefreshSwapPanel(active)
    if not active then return end
    SetChildText(W.Battle, "SwapTitle", "파티원 교체 — 새로 투입할 대기 멤버 선택 (1~3 / 클릭)")
    SetChildText(W.Battle, "SwapSubTitle",
        string.format("현재 출전 [%s] 퇴장 모션  ↔  신규 멤버 돌진 투입 (즉시 행동 가능!)", active.display))

    for r = 1, 3 do
        local res = Run.reserve[r]
        if res then
            local stateTag = (res.hp <= 0) and " (불능)" or " 투입!"
            SetChildText(W.Battle, "SwapResName" .. r, string.format("[%d] %s%s", r, res.display, stateTag))
            local skillSummary = res.skill2Name
                and string.format("%s / %s", res.skillName, res.skill2Name)
                or  string.format("%s (%s)", res.skillName, res.skillDesc)
            SetChildText(W.Battle, "SwapResSkill" .. r, skillSummary)
            SetChildText(W.Battle, "SwapResHpText" .. r,
                string.format("HP %d/%d | ATK %d | SPD %d", res.hp, res.maxHp, S.GetHeroEffectiveAtk(res), S.GetHeroEffectiveSpd(res)))
            SetChildSlider(W.Battle, "SwapResHpBar" .. r, res.hp / math.max(1, res.maxHp))
            SetChildText(W.Battle, "SwapResMpText" .. r, string.format("MP %d / %d", res.mp, res.maxMp))
            SetChildSlider(W.Battle, "SwapResMpBar" .. r, res.mp / math.max(1, res.maxMp))
        end
    end
end

-- Battle: 전투 상태(읽기만 한다), active: 지금 행동할 직업, turnOrder: 속도순 슬롯 번호
function M.RefreshBattle(Battle, active, turnOrder)
    local e = Battle.enemy
    if not e then return end
    local isIntro = (Battle.subState == "INTRO")
    local isEnemyTurn = (Battle.subState == "ENEMY_ACTION" or Battle.subState == "PRE_ENEMY"
        or Battle.subState == "ENEMY_EVADE_INPUT" or Battle.subState == "BOSS_PHASE2")

    local showCombatHud = not isIntro
    SetChildVisible(W.Battle, "TurnOrderPanel", showCombatHud)
    SetChildVisible(W.Battle, "BattleLogPanel", showCombatHud)
    SetChildVisible(W.Battle, "EnemyHpText", showCombatHud)
    SetChildVisible(W.Battle, "EnemyIntentText", showCombatHud)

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
        SetChildText(W.Battle, "BattleBuffText", table.concat(buffTags, "   |   "))
        SetChildVisible(W.Battle, "BattleBuffText", true)
    else
        SetChildVisible(W.Battle, "BattleBuffText", false)
    end

    -- 1. Top-Left Speed-Sorted Turn Order Strip
    local reserveList = {}
    for _, rm in ipairs(Run.reserve) do table.insert(reserveList, rm.name) end
    if isEnemyTurn then
        SetChildText(W.Battle, "ActiveTurnTitle", "ENEMY TURN · " .. e.name)
        SetChildText(W.Battle, "TurnSwapHint", "적의 행동 차례 · 회피 타이밍 준비!")
    elseif active then
        local remain = 0
        for i = 1, 3 do
            if Run.party[i].hp > 0 and not Run.party[i].acted then remain = remain + 1 end
        end
        SetChildText(W.Battle, "ActiveTurnTitle",
            string.format("CURRENT TURN · %s (%d)", active.name, remain))
        SetChildText(W.Battle, "TurnSwapHint", "[5/Q] 교체: " .. table.concat(reserveList, "·"))
    end

    for qIdx, slotIdx in ipairs(turnOrder) do
        local m = Run.party[slotIdx]
        local isCurrent = (not isIntro) and (not isEnemyTurn) and (slotIdx == Battle.activeSlot) and (m.hp > 0)
        local spdNow = S.GetHeroEffectiveSpd(m)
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
        SetChildText(W.Battle, "TurnQueueTxt" .. qIdx, badgeTxt)
        SetChildVisible(W.Battle, "TurnQueueActive" .. qIdx, isCurrent)
    end
    SetChildText(W.Battle, "TurnQueueTxt4", isEnemyTurn and "▶ 적 턴" or "적 대기")
    SetChildVisible(W.Battle, "TurnQueueActive4", isEnemyTurn)

    -- 2. Top-Center Sleek Crimson Enemy / Boss HP Bar & Name
    local phaseTag = ""
    if e.isBoss and Battle.bossPhase == 2 then
        phaseTag = " · 광폭화"
    end
    SetChildText(W.Battle, "EnemyName", e.name .. phaseTag)
    SetChildText(W.Battle, "EnemyHpText", string.format("HP  %d / %d", Battle.enemyHp, e.maxHp))
    SetChildSlider(W.Battle, "EnemyHpBar", Battle.enemyHp / math.max(1, e.maxHp))

    local intentText = string.format("ROUND %d  ·  전투 태세", Battle.round)
    if Battle.enemyCharged then
        intentText = "⚠ 전체 강공격 예고 · 회피/방어 준비!"
    elseif e.isBoss and Battle.bossPhase == 2 then
        intentText = string.format("ROUND %d  ·  PHASE 2", Battle.round)
    end
    SetChildText(W.Battle, "EnemyIntentText", intentText)

    -- 3. Bottom-Left Subtle Log Whisper
    SetChildText(W.Battle, "LogLine1", Battle.log1 or "")
    SetChildText(W.Battle, "LogLine2", Battle.log2 or "")

    -- 4. Bottom-Right Expedition 33 Party Cards (Silhouettes, Crimson HP, Blue AP Diamond & Pips)
    for i = 1, 3 do
        local m = Run.party[i]
        local isCurrent = (not isIntro) and (not isEnemyTurn) and (i == Battle.activeSlot) and (m.hp > 0)
        SetChildText(W.Battle, "PartyName" .. i, m.name)
        SetChildVisible(W.Battle, "PartyActiveBar" .. i, isCurrent)

        for _, hid in ipairs(PartyData.HERO_PORTRAIT_IDS) do
            SetChildVisible(W.Battle, "Portrait" .. i .. "_" .. hid, m.id == hid)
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
        SetChildText(W.Battle, "PartyStatus" .. i, statusStr)
        SetChildText(W.Battle, "PartyHpText" .. i, string.format("%d/%d", m.hp, m.maxHp))
        SetChildSlider(W.Battle, "PartyHpBar" .. i, m.hp / math.max(1, m.maxHp))
        SetChildText(W.Battle, "PartyMpText" .. i, string.format("%d/%d", m.mp, m.maxMp))

        local skillCost = math.max(1, m.skillCost or 15)
        local apCharges = math.min(5, math.max(0, math.floor(m.mp / skillCost)))
        if m.hp <= 0 then apCharges = 0 end
        SetChildText(W.Battle, "PartyApNum" .. i, tostring(apCharges))
        for p = 1, 5 do
            SetChildVisible(W.Battle, string.format("PartyPip%d_%d_On", i, p), p <= apCharges)
        end
    end

    -- 5. Bottom-Left Minimalist Command Menu tailored to Active Hero
    if active then
        local effAtk = S.GetHeroEffectiveAtk(active)
        local effSpd = S.GetHeroEffectiveSpd(active)
        if active.passive == "BERSERK" then
            SetChildText(W.Battle, "CommandTitle",
                string.format("%s (%s) · ATK %d / SPD %d", active.name, active.job, effAtk, effSpd))
        else
            SetChildText(W.Battle, "CommandTitle",
                string.format("%s (%s)  ·  COMMAND", active.name, active.job))
        end
        SetChildText(W.Battle, "LblSkill",
            string.format("[2]  %s  (MP %d)", active.skillName, active.skillCost))

        -- 2nd Skill button (승현 코치님: [E] 상점 제출하세요 · 전체 힐!)
        if active.skill2Name then
            SetChildVisible(W.Battle, "BtnSkill2", true)
            SetChildText(W.Battle, "LblSkill2",
                string.format("[E]  %s  (MP %d)", active.skill2Name, active.skill2Cost or 16))
        else
            SetChildVisible(W.Battle, "BtnSkill2", false)
        end

        SetChildText(W.Battle, "LblPotion",
            string.format("[4]  포션  (남은 수량: %d)", Run.potions))
        SetChildText(W.Battle, "LblSwitch",
            string.format("[5 / Q]  파티원 교체  (대기 %d인)", #Run.reserve))
    end
end

function M.RefreshQte(Battle, active)
    local hits = Battle.qteHits or 0
    local mult = 1.0 + hits * 0.28
    local estDmg = active and math.floor(S.GetHeroEffectiveAtk(active) * mult) or 0
    SetChildSlider(W.Battle, "QteTimerBar", math.max(0, (Battle.qteTimer or 0) / math.max(0.1, Battle.qteDuration or 4.5)))
    SetChildText(W.Battle, "QteTimerText", string.format("남은 시간 : %.1fs", math.max(0.0, Battle.qteTimer or 0.0)))
    SetChildText(W.Battle, "QteComboText",
        string.format("영창 성공 : %d회   |   주문 배율 : x%.2f (예상 %d DMG)", hits, mult, estDmg))
end

return M
