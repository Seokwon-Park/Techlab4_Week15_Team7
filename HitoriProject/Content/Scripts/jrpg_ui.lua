-- 화면 표시 (소유: D): 위젯 생성, 텍스트와 게이지 갱신, 대화창, 토스트
-- 규칙과 수치는 여기서 바꾸지 않는다. 버튼을 눌렀을 때 할 일은 jrpg_main.lua가 연결한다.

local S         = require("jrpg_session")
local Util      = require("jrpg_util")
local PartyData = require("jrpg_data_party")
local Text      = require("jrpg_text")

local M = { W = {} }             -- W: 이름 -> 위젯 (Boot, Title, Dialogue, FieldHUD, Battle, Pause, Notice, ...)
local W, Actors, Run = M.W, S.Actors, S.Run
local SOUNDS = Util.SOUNDS

-- 마우스 판정 영역 (화면 비율). JRPG_Title.widget / JRPG_FieldHUD.widget 좌표와 동기화 유지.
-- 기존 jrpg_main.lua의 idx 1~4(NewGame / Help / Credits / Quit) 매핑 호환 유지.
M.TITLE_BTN_RECTS = {
    { idx = 1, x0 = 0.11, y0 = 0.390, x1 = 0.44, y1 = 0.458 }, -- BtnNewGame
    { idx = 2, x0 = 0.11, y0 = 0.550, x1 = 0.44, y1 = 0.618 }, -- BtnHowToPlay
    { idx = 3, x0 = 0.11, y0 = 0.630, x1 = 0.44, y1 = 0.698 }, -- BtnCredits
    { idx = 4, x0 = 0.11, y0 = 0.710, x1 = 0.44, y1 = 0.778 }, -- BtnQuit
}

M.TITLE_CONTINUE_RECT = { x0 = 0.11, y0 = 0.470, x1 = 0.44, y1 = 0.538 } -- BtnContinue

M.FIELD_PARTY_RECTS = {
    { idx = 1, x0 = 0.028, y0 = 0.815, x1 = 0.196, y1 = 0.968 },
    { idx = 2, x0 = 0.203, y0 = 0.815, x1 = 0.371, y1 = 0.968 },
    { idx = 3, x0 = 0.378, y0 = 0.815, x1 = 0.546, y1 = 0.968 },
}

local ActiveScreenWidget = nil
local HelpAttached = false
local PauseAttached = false
local NoticeAttached = false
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
    W.Pause    = CreateWidget("Content/UI/JRPG/JRPG_Pause.widget")
    W.Notice   = CreateWidget("Content/UI/JRPG/JRPG_Notice.widget")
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
    PauseAttached = false
    NoticeAttached = false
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

local function SetChildPercent(root, name, val)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w:SetPercent(math.max(0.0, math.min(1.0, val))) end
end

local function SetChildColor(root, name, r, g, b, a)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w:SetColor(r, g, b, a or 1.0) end
end

local function SetChildTexture(root, name, path)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w:SetTexture(path or "") end
end

local function SetChildFont(root, name, path)
    if not root or not root:IsValid() then return end
    local w = root:Find(name)
    if w then w:SetFont(path) end
end

M.SetChildText    = SetChildText
M.SetChildVisible = SetChildVisible
M.SetChildSlider  = SetChildSlider
M.SetChildPercent = SetChildPercent
M.SetChildColor   = SetChildColor
M.SetChildTexture = SetChildTexture
M.SetChildFont    = SetChildFont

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

function M.TogglePause(forceState)
    local nextOpen = (forceState ~= nil) and forceState or (not PauseAttached)
    if W.Pause and W.Pause:IsValid() then
        if nextOpen and not PauseAttached then
            W.Pause:AddToViewport(45)
            W.Pause.Visible = true
            PauseAttached = true
        elseif not nextOpen and PauseAttached then
            W.Pause:RemoveFromViewport()
            PauseAttached = false
        end
    end
    return PauseAttached
end

function M.EnsureNoticeAttached()
    if W.Notice and W.Notice:IsValid() and not NoticeAttached then
        W.Notice:AddToViewport(40)
        W.Notice.Visible = true
        NoticeAttached = true
    end
end

-- ============================================================================
-- 타이틀, 결과, 크레딧
-- ============================================================================
function M.RefreshTitleMenu(cursor)
    local labels = {
        { "LblNewGame",   "새 게임 시작  (New Game)" },
        { "LblHowToPlay", "조작 방법  (How to Play · F1)" },
        { "LblCredits",   "제작진  (Credits)" },
        { "LblQuit",      "게임 종료  (Quit)" },
    }
    for i, item in ipairs(labels) do
        local prefix = (i == cursor) and "▶  " or "   "
        SetChildText(W.Title, item[1], prefix .. item[2])
    end

    local hasCheckpoint = GetGameValue("Checkpoint.Valid", 0) > 0
    SetChildVisible(W.Title, "BtnContinue", hasCheckpoint)
    if hasCheckpoint then
        SetChildText(W.Title, "LblContinue", "   이어하기  (Continue)")
        local evoStage = math.floor(GetGameValue("Evo.Stage", 0))
        SetChildText(W.Title, "TitleBestScore", string.format("저장된 체크포인트: 진화 단계 %d / 9", evoStage))
    else
        local best = math.floor(GetGameValue("JRPG_BestScore", 0))
        if best > 0 then
            SetChildText(W.Title, "TitleBestScore", string.format("최고 기록:  %d pts", best))
        else
            SetChildText(W.Title, "TitleBestScore", "현재 체크포인트: 없음")
        end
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
        or  "다음 페이지  [Space / Enter / 클릭]  |  [Tab] 건너뛰기"
    SetChildText(W.Credits, "LblCreditsNext", btnTxt)
end

function M.RefreshResult(s)
    local parryCount = Run.parryCount or 0
    local dodgeCount = Run.dodgeCount or 0
    local dmgTaken = Run.totalDamageTaken or 0
    local perfectHits = Run.perfectHits or 0
    local rankScore = (s and s.total) or math.max(0, parryCount * 3 + dodgeCount - math.floor(dmgTaken / 10))

    SetChildText(W.Result, "StatTime",
        string.format("클리어 시간:  %s", Util.FormatTime(Run.elapsedTime or 0)))
    SetChildText(W.Result, "StatParry",
        string.format("쳐내기 성공:  %d회", parryCount))
    SetChildText(W.Result, "StatDodge",
        string.format("회피 성공:  %d회", dodgeCount))
    SetChildText(W.Result, "StatDamage",
        string.format("받은 피해:  %d DMG", dmgTaken))
    SetChildText(W.Result, "StatPerfect",
        string.format("공격 PERFECT:  %d회", perfectHits))
    SetChildText(W.Result, "TotalScore",
        string.format("RANK SCORE :  %d pts", rankScore))
    SetChildText(W.Result, "RankLetter", (s and s.rank) or "B")
    SetChildText(W.Result, "RankTitle", (s and s.rankTitle) or "크래프톤 정글 7팀")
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
    SetChildText(W.Dialogue, "SpeakerName", beat.speaker or "7팀")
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
    local evoStage = math.floor(GetGameValue("Evo.Stage", 0))
    local zoneName = Run.zoneName or string.format("스테이지 %d · 엔진 진화 구역", math.min(9, evoStage + 1))
    if not Run.zoneName and pos then
        if pos.x >= 17.5 then
            zoneName = string.format("스테이지 %d · 보스 구역", math.min(9, evoStage + 1))
        elseif pos.x >= -5.5 then
            zoneName = string.format("스테이지 %d · 전투 구역", math.min(9, evoStage + 1))
        end
    end

    local objective = Run.objectiveText or "목표: 엔진 속 적을 물리치고 보스에게서 다음 기능을 획득하세요."
    if not Run.objectiveText and not Run.tutorialDone then
        objective = "목표: 첫 전투에서 공격 타이밍[SPACE]과 회피[A/D]·쳐내기[E]를 익히세요."
    end

    local liveScore = S.ComputeScoreBreakdown and S.ComputeScoreBreakdown().total or 0
    SetChildText(W.FieldHUD, "ZoneTitle", zoneName)
    SetChildText(W.FieldHUD, "ObjectiveText", objective)
    SetChildText(W.FieldHUD, "TimerText",
        string.format("TIME  %s   |   SCORE  %d", Util.FormatTime(Run.elapsedTime or 0), liveScore))
    SetChildText(W.FieldHUD, "EvoKillsText",
        string.format("진화 단계  %d / 9   |   처치  %d", evoStage, Run.enemiesDefeated or 0))
    SetChildText(W.FieldHUD, "CheckpointText", "체크포인트: 전투 직전 자동 저장")

    local resNames = {}
    for _, rm in ipairs(Run.reserve) do table.insert(resNames, rm.name) end
    local reserveStr = (#resNames > 0) and table.concat(resNames, ", ") or "없음"
    SetChildText(W.FieldHUD, "FieldPartyHeader",
        string.format("출전 파티 (3인)  |  대기 %d인: %s", #Run.reserve, reserveStr))
    for i = 1, 3 do
        local m = Run.party[i]
        if m then
            local prefix = (i == Run.leaderIndex) and "▶ " or string.format("[%d] ", i)
            SetChildText(W.FieldHUD, "FieldCharTitle" .. i, prefix .. m.display)
            SetChildText(W.FieldHUD, "FieldHpText" .. i, string.format("HP %d/%d", m.hp, m.maxHp))
            SetChildSlider(W.FieldHUD, "FieldHpBar" .. i, m.hp / math.max(1, m.maxHp))
        end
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

function M.RefreshSharedAP(ap, maxAp)
    local cap = maxAp or 5
    local cur = math.max(0, math.min(cap, math.floor(ap or 0)))
    SetChildText(W.Battle, "SharedApNum", tostring(cur))
    SetChildText(W.Battle, "SharedApMaxText", string.format("/ %d", cap))
    for p = 1, 5 do
        SetChildVisible(W.Battle, string.format("SharedApPip%d_Off", p), p <= cap)
        SetChildVisible(W.Battle, string.format("SharedApPip%d_On", p), p <= cur)
    end
end

function M.RefreshSwapPanel(active)
    if not active then return end
    SetChildText(W.Battle, "SwapTitle", "파티원 교체 - 대기 멤버 선택 (1~3 / 클릭)")
    SetChildText(W.Battle, "SwapSubTitle",
        string.format("현재 출전 [%s] 교체 (턴 소모, 교대 멤버는 다음 라운드부터 행동)", active.display))

    for r = 1, 3 do
        local res = Run.reserve[r]
        local hasRes = (res ~= nil)
        SetChildVisible(W.Battle, "SwapCardBg" .. r, hasRes)
        SetChildVisible(W.Battle, "BtnSwapReserve" .. r, hasRes)
        SetChildVisible(W.Battle, "SwapResSkill" .. r, hasRes)
        SetChildVisible(W.Battle, "SwapResHpText" .. r, hasRes)
        SetChildVisible(W.Battle, "SwapResHpBar" .. r, hasRes)
        if res then
            local stateTag = (res.hp <= 0) and " (불능)" or " (대기)"
            SetChildText(W.Battle, "SwapResName" .. r, string.format("[%d] %s%s", r, res.display, stateTag))
            local skillSummary = res.skill2Name
                and string.format("%s / %s", res.skillName, res.skill2Name)
                or  string.format("%s (%s)", res.skillName, res.skillDesc or "")
            SetChildText(W.Battle, "SwapResSkill" .. r, skillSummary)
            SetChildText(W.Battle, "SwapResHpText" .. r,
                string.format("HP %d/%d | ATK %d | SPD %d", res.hp, res.maxHp, S.GetHeroEffectiveAtk(res), S.GetHeroEffectiveSpd(res)))
            SetChildSlider(W.Battle, "SwapResHpBar" .. r, res.hp / math.max(1, res.maxHp))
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
    SetChildVisible(W.Battle, "SharedApPanel", showCombatHud)
    SetChildVisible(W.Battle, "EnemyHpText", showCombatHud)
    SetChildVisible(W.Battle, "EnemyIntentText", showCombatHud)

    -- 파티 공용 AP 갱신 (Battle.ap 우선, 프로토타입 전환기에는 활성 영웅 MP로 안전 환산)
    local currentAp = Battle.ap
    if currentAp == nil then
        if active and active.hp > 0 then
            local cost = math.max(1, active.skillCost or 15)
            currentAp = math.min(5, math.max(0, math.floor((active.mp or 0) / cost)))
        else
            currentAp = 1
        end
    end
    M.RefreshSharedAP(currentAp, Battle.maxAp or 5)

    -- Active Party Buff / Taunt Status Strip (폰트 미지원 이모지 제거)
    local buffTags = {}
    if Battle.softSkillTurns and Battle.softSkillTurns > 0 then
        table.insert(buffTags, string.format("[소프트 스킬] 판정 창 완화 (%d라운드)", Battle.softSkillTurns))
    end
    if Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot then
        local tm = Run.party[Battle.tauntSlot]
        if tm and tm.hp > 0 then
            table.insert(buffTags, string.format("[도발] %s 집중 (%d라운드)", tm.name, Battle.tauntTurns))
        end
    end
    if Battle.paladinBuffTurns and Battle.paladinBuffTurns > 0 then
        table.insert(buffTags, string.format("[강화] 성기사 버프 (%d라운드)", Battle.paladinBuffTurns))
    elseif Battle.summonTurns and Battle.summonTurns > 0 then
        table.insert(buffTags, string.format("[강화] %d라운드", Battle.summonTurns))
    end
    if showCombatHud and #buffTags > 0 then
        SetChildText(W.Battle, "BattleBuffText", table.concat(buffTags, "   |   "))
        SetChildVisible(W.Battle, "BattleBuffText", true)
    else
        SetChildVisible(W.Battle, "BattleBuffText", false)
    end

    -- 1. Top-Left Speed-Sorted Turn Order Strip (최대 6슬롯 대응, 기본 4슬롯 표시)
    local reserveList = {}
    for _, rm in ipairs(Run.reserve) do table.insert(reserveList, rm.name) end
    if isEnemyTurn then
        SetChildText(W.Battle, "ActiveTurnTitle", "ENEMY TURN · " .. e.name)
        SetChildText(W.Battle, "TurnSwapHint", "적 행동 차례 - 회피[A/D/W/S] · 쳐내기[E]")
    elseif active then
        local remain = 0
        for i = 1, 3 do
            if Run.party[i].hp > 0 and not Run.party[i].acted then remain = remain + 1 end
        end
        SetChildText(W.Battle, "ActiveTurnTitle",
            string.format("CURRENT TURN · %s (%d)", active.name, remain))
        SetChildText(W.Battle, "TurnSwapHint", "[5/Q] 교체: " .. table.concat(reserveList, " · "))
    end

    for qIdx, slotIdx in ipairs(turnOrder) do
        local m = Run.party[slotIdx]
        local isCurrent = (not isIntro) and (not isEnemyTurn) and (slotIdx == Battle.activeSlot) and (m.hp > 0)
        local spdNow = S.GetHeroEffectiveSpd(m)
        local badgeTxt
        if m.hp <= 0 then
            badgeTxt = "[불능] " .. m.name
        elseif isCurrent then
            badgeTxt = string.format("▶ %s (SPD %d)", m.name, spdNow)
        elseif m.acted then
            badgeTxt = "[완료] " .. m.name
        else
            badgeTxt = string.format("%d. %s (SPD %d)", qIdx, m.name, spdNow)
        end
        SetChildVisible(W.Battle, "TurnQueueBg" .. qIdx, true)
        SetChildVisible(W.Battle, "TurnQueueTxt" .. qIdx, true)
        SetChildText(W.Battle, "TurnQueueTxt" .. qIdx, badgeTxt)
        SetChildVisible(W.Battle, "TurnQueueActive" .. qIdx, isCurrent)
    end
    SetChildVisible(W.Battle, "TurnQueueBg4", true)
    SetChildVisible(W.Battle, "TurnQueueTxt4", true)
    SetChildText(W.Battle, "TurnQueueTxt4", isEnemyTurn and "▶ 적 턴" or "적 대기")
    SetChildVisible(W.Battle, "TurnQueueActive4", isEnemyTurn)
    for extraIdx = 5, 6 do
        SetChildVisible(W.Battle, "TurnQueueBg" .. extraIdx, false)
        SetChildVisible(W.Battle, "TurnQueueActive" .. extraIdx, false)
        SetChildVisible(W.Battle, "TurnQueueTxt" .. extraIdx, false)
    end

    -- 2. Top-Center Enemy / Boss HP Bar & Name
    local phaseTag = ""
    if e.isBoss and Battle.bossPhase == 2 then
        phaseTag = " · 광폭화"
    end
    SetChildText(W.Battle, "EnemyName", e.name .. phaseTag)
    SetChildText(W.Battle, "EnemyHpText", string.format("HP  %d / %d", Battle.enemyHp, e.maxHp))
    SetChildSlider(W.Battle, "EnemyHpBar", Battle.enemyHp / math.max(1, e.maxHp))

    local intentText = string.format("ROUND %d  ·  전투 태세", Battle.round)
    if Battle.enemyCharged then
        intentText = "[경고] 전체 강공격 예고 - 쳐내기[E] 준비!"
    elseif e.isBoss and Battle.bossPhase == 2 then
        intentText = string.format("ROUND %d  ·  PHASE 2", Battle.round)
    end
    SetChildText(W.Battle, "EnemyIntentText", intentText)

    -- 3. Bottom-Left Log Whisper
    SetChildText(W.Battle, "LogLine1", Battle.log1 or "")
    SetChildText(W.Battle, "LogLine2", Battle.log2 or "")

    -- 4. Bottom-Right Party Cards (HP 중심, 공용 AP는 SharedApPanel로 통합)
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
            local hpRatio = m.hp / math.max(1, m.maxHp)
            local bonusPct = (hpRatio <= 0.25) and 40 or ((hpRatio <= 0.50) and 20 or 0)
            statusStr = (bonusPct > 0) and string.format("벼랑 끝 +%d%%", bonusPct) or m.job
        elseif Battle.tauntTurns and Battle.tauntTurns > 0 and Battle.tauntSlot == i then
            statusStr = "도발 집중"
        elseif isCurrent then
            statusStr = "현재 턴"
        elseif m.acted then
            statusStr = "행동 완료"
        else
            statusStr = m.job
        end
        SetChildText(W.Battle, "PartyStatus" .. i, statusStr)
        SetChildText(W.Battle, "PartyHpText" .. i, string.format("%d/%d", m.hp, m.maxHp))
        SetChildSlider(W.Battle, "PartyHpBar" .. i, m.hp / math.max(1, m.maxHp))
    end

    -- 5. Bottom-Left Command Menu (공격 / 기술 / 사제 두 번째 기술 / 교체)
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

        local costLabel = active.apCost
            and string.format("AP %d", active.apCost)
            or  string.format("MP %d", active.skillCost or 0)
        SetChildText(W.Battle, "LblSkill",
            string.format("[2]  %s  (%s)", active.skillName, costLabel))

        if active.skill2Name then
            local cost2Label = active.skill2ApCost
                and string.format("AP %d", active.skill2ApCost)
                or  string.format("MP %d", active.skill2Cost or 0)
            SetChildVisible(W.Battle, "BtnSkill2", true)
            SetChildText(W.Battle, "LblSkill2",
                string.format("[3]  %s  (%s)", active.skill2Name, cost2Label))
        else
            SetChildVisible(W.Battle, "BtnSkill2", false)
        end

        SetChildText(W.Battle, "LblSwitch",
            string.format("[5 / Q]  파티원 교체  (대기 %d인)", #Run.reserve))
    end
end

function M.RefreshQte(Battle, active)
    local hits = Battle.qteHits or 0
    local mult = (Battle.qteHitMult and (hits * Battle.qteHitMult)) or (1.0 + hits * 0.28)
    local estDmg = active and math.floor(S.GetHeroEffectiveAtk(active) * mult) or 0
    SetChildSlider(W.Battle, "QteTimerBar", math.max(0, (Battle.qteTimer or 0) / math.max(0.1, Battle.qteDuration or 3.0)))
    SetChildText(W.Battle, "QteTimerText", string.format("남은 시간 : %.1fs", math.max(0.0, Battle.qteTimer or 0.0)))
    if Battle.qteSequenceText then
        SetChildText(W.Battle, "QteSeqText", Battle.qteSequenceText)
    end
    SetChildText(W.Battle, "QteComboText",
        string.format("입력 성공 : %d회   |   주문 배율 : x%.2f (예상 %d DMG)", hits, mult, estDmg))
end

return M
