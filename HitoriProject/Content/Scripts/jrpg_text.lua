-- 대사, 스태프롤, 튜토리얼·진화·동료 합류 안내 문구 (소유: D)
-- jrpg_main.lua, jrpg_ui.lua, jrpg_field.lua, jrpg_evolution.lua가 사용한다.

local TEAM_CREDITS = {
    cohort = "KRAFTON JUNGLE  |  Game Tech Lab 4기  |  Team 7",
    gameTitle = "엔진 진화 RPG (가제)",
    members = {
        { name = "박석원 (마법사)",   role = "전투 시스템 · 직업 기술 · 모듈 아키텍처" },
        { name = "고준원 (바바리안)", role = "엔진 진화 시스템 · 렌더링 · 카메라 · 에셋" },
        { name = "김종곤 (활 딜러)",  role = "스테이지 9종 · 지형 · 적 콘텐츠 · 상태 유지" },
        { name = "황성민 (회피 탱커)", role = "진화 UI · 스토리 · 사운드 · 전투 연출" },
    },
    coaches = {
        { name = "백승현 코치님 (사제)",   role = "소프트 스킬 · 상점 제출하세요" },
        { name = "임정환 코치님 (성기사)", role = "진화 연동 강화 버프" },
    },
}

-- 1장: 오프닝(갇힘)
local INTRO_DIALOGUE = {
    {
        banner = "OPENING  |  1주차 엔진 속 7팀",
        speaker = "고준원 (바바리안)",
        line1 = "잠깐... 여기가 어디야? 바닥도 평평하고 다들 단색 큐브잖아!",
        line2 = "우리가 만든 1주차 엔진 안에 7팀이랑 코치님들까지 갇혀 버렸어.",
        camPos = FVector(-20.0, -9.5, 4.2),
        camTarget = FVector(-14.0, 1.0, 1.4),
    },
    {
        banner = "OPENING  |  엔진 진화의 단서",
        speaker = "황성민 (회피 탱커)",
        line1 = "저 앞의 보스만 혼자 텍스처를 입고 있네. 보스를 쓰러뜨리면 엔진 기능을 되찾을 수 있겠어.",
        line2 = "텍스처, 3D, 오디오, 지형까지... 주차별 과제를 하나씩 되살려야 수료로 돌아갈 수 있다!",
        camPos = FVector(-8.5, -9.0, 4.8),
        camTarget = FVector(6.0, 0.0, 1.2),
    },
    {
        banner = "OPENING  |  전투와 파티 교체",
        speaker = "박석원 (마법사 · 대기)",
        line1 = "공격 타이밍에 [SPACE], 적 공격은 [A/D/W/S] 회피나 [E] 쳐내기로 막고 공용 AP를 쌓아!",
        line2 = "나는 일단 대기할게. 필요할 때 [5 / Q]로 교체 투입해 줘. 체력은 음료 자판기에서 채울 수 있어.",
        camPos = FVector(16.0, -10.5, 5.5),
        camTarget = FVector(26.5, 0.0, 1.8),
    },
    {
        banner = "STAGE 1  |  입소 첫날",
        speaker = "김종곤 (활 딜러)",
        line1 = "좋아, 7팀 전원 집합. 1주차 단색 세상부터 뚫고 나가자!",
        line2 = "조작법은 언제든 [F1]으로 볼 수 있어. 먼저 앞쪽 적부터 처리하고 길을 열자.",
        camPos = FVector(-15.5, -6.5, 2.8),
        camTarget = FVector(-17.5, 0.0, 1.4),
    },
}

-- 1장: 중간 장면 (진화 중반부)
local MID_DIALOGUE = {
    {
        banner = "INTERMISSION  |  살아 움직이는 엔진",
        speaker = "백승현 코치님 (사제)",
        line1 = "이제 소리도 나고 모델도 제대로 움직이네요. 이 기세면 수료 심사까지 갈 수 있겠습니다.",
        line2 = "체력이 빠지면 언제든 부르세요. 상점 제출하세요 한 번이면 파티가 다시 버틸 겁니다.",
    },
    {
        banner = "INTERMISSION  |  후반 주차 돌입",
        speaker = "임정환 코치님 (성기사)",
        line1 = "빛, 그림자, 파티클, 지형... 기능이 쌓일수록 내 강화 효과도 함께 강해진다.",
        line2 = "잠깐 군고구마라떼 한 잔으로 숨 고르고, 남은 주차 과제를 끝까지 돌파하자!",
    },
}

-- 1장: 엔딩(수료)
local ENDING_DIALOGUE = {
    {
        banner = "ENDING  |  수료 심사 통과",
        speaker = "고준원 (바바리안)",
        line1 = "해냈다! 최종 보스 '수료 심사'까지 완전히 돌파했어!",
        line2 = "1주차 단색 도형에서 시작했는데, 이제 빛이랑 그림자, 지형까지 전부 살아 숨 쉬네.",
        camPos = FVector(20.5, -8.0, 3.8),
        camTarget = FVector(26.5, 0.0, 1.4),
    },
    {
        banner = "ENDING  |  정글 수료 축하",
        speaker = "백승현 코치님 (사제)",
        line1 = "7팀 전원 수료를 축하합니다! 밤새워 쌓아 올린 엔진 기능이 마지막 전투에서 빛을 발했네요.",
        line2 = "이제 정글 시그니처 음료랑 군고구마라떼 한 잔씩 들고 원래 세상으로 돌아갑시다!",
        camPos = FVector(-12.0, -9.5, 4.4),
        camTarget = FVector(-15.5, 2.0, 1.4),
    },
    {
        banner = "ENDING  |  BACK TO REALITY",
        speaker = "김종곤 (활 딜러)",
        line1 = "크래프톤 정글 게임테크랩 4기 7팀 — 15주간의 여정, 여기서 완료!",
        line2 = "이제 스태프롤과 최종 누적 스코어·랭크를 확인해 주세요.",
        camPos = FVector(-6.0, -13.0, 7.5),
        camTarget = FVector(4.0, 0.0, 1.2),
    },
}

-- 스태프롤 (실제 7팀 멤버 + 코치님 + 폰트/엔진 크레딧)
local STAFF_ROLL_PAGES = {
    {
        header = "STAFF ROLL  |  PROJECT",
        lines = {
            TEAM_CREDITS.gameTitle .. "  (그래픽 진화 타이밍 턴제 RPG)",
            TEAM_CREDITS.cohort,
            "",
            "Powered by HITORI ENGINE (Week 15)",
            "1주차 단색 도형에서 완성형 3D 지형 월드까지",
            "",
            "크래프톤 정글 게임테크랩 4기 7팀",
        },
    },
    {
        header = "STAFF ROLL  |  TEAM 7",
        lines = {
            "DEVELOPMENT TEAM  (7팀)",
            TEAM_CREDITS.members[1].name .. "  -  " .. TEAM_CREDITS.members[1].role,
            TEAM_CREDITS.members[2].name .. "  -  " .. TEAM_CREDITS.members[2].role,
            TEAM_CREDITS.members[3].name .. "  -  " .. TEAM_CREDITS.members[3].role,
            TEAM_CREDITS.members[4].name .. "  -  " .. TEAM_CREDITS.members[4].role,
            "",
            "SPECIAL THANKS : " .. TEAM_CREDITS.coaches[1].name .. "  /  " .. TEAM_CREDITS.coaches[2].name,
        },
    },
    {
        header = "STAFF ROLL  |  EVOLUTION FEATURES",
        lines = {
            "ENGINE EVOLUTION PIPELINE (STAGE 1 ~ 9)",
            "1. 텍스처   2. 3D 원근 카메라   3. 오디오",
            "4. 스태틱 메시   5. 스켈레탈 애니메이션",
            "6. 라이팅 + 노멀 맵   7. 그림자",
            "8. 파티클 이펙트   9. 하이트필드 지형",
            "",
            "FONT : Pretendard  /  Galmuri11 (SIL OFL 1.1)",
        },
    },
    {
        header = "STAFF ROLL  |  THANK YOU",
        lines = {
            "THANK YOU FOR PLAYING!",
            "",
            TEAM_CREDITS.cohort,
            "수료를 축하합니다!",
            "",
            "잠시 후 최종 결과와 랭크 화면으로 이동합니다...",
            "[Space / Enter / 클릭] 으로 결과 보기",
        },
    },
}

-- 한 줄 튜토리얼 문구 (4장: 새 메커니즘 첫 조우 시 1회 표시)
local TUTORIAL_LINES = {
    attack     = "공격 타이밍 바가 중앙 판정 칸에 닿을 때 [SPACE]를 누르세요! (Perfect: AP +1)",
    dodge_lr   = "빨간 칸 경고가 뜨면 타격 직전 [A / D]로 회피하세요!",
    parry      = "타격 직전 [E]를 누르면 쳐내기로 반격하고 파티 AP +1을 얻습니다!",
    swap       = "[5 / Q]로 대기 멤버와 교체할 수 있습니다. (출전 쓰러짐 시 턴 소모 없이 교체)",
    dodge_3d   = "3D 해금! 수평 베기는 [W] 점프 또는 [S] 숙이기로 회피하세요!",
    audio_cue  = "오디오 해금! 공격 직전 예고음에 맞춰 회피하거나 쳐내세요!",
    shadow_cue = "그림자 해금! 바닥 그림자가 가장 커지는 순간에 맞춰 회피·쳐내기하세요!",
    element    = "파티클 해금! 불 속성은 회피, 전기 속성은 쳐내기로만 막을 수 있습니다!",
}

-- 진화 해금 문구 (3.4 진화표 1~9단계)
local EVOLUTION_NOTICES = {
    [1] = {
        kicker = "EVOLUTION 1 / 9",
        title  = "텍스처 기능 획득!",
        sub    = "단색 벽에 숨겨져 있던 문이 드러납니다. 적의 무늬로 공격 방향을 읽으세요.",
    },
    [2] = {
        kicker = "EVOLUTION 2 / 9",
        title  = "3D 원근 카메라 획득!",
        sub    = "높이 축이 열립니다! 점프[W]·숙이기[S] 회피와 위층 계단이 해금됩니다.",
    },
    [3] = {
        kicker = "EVOLUTION 3 / 9",
        title  = "오디오 기능 획득!",
        sub    = "세상에 소리가 돌아옵니다. 소리가 나는 비밀 통로와 공격 예고음을 들으세요.",
    },
    [4] = {
        kicker = "EVOLUTION 4 / 9",
        title  = "스태틱 메시 기능 획득!",
        sub    = "도형 블록이 실제 모델로 바뀝니다. 적 무기 모양으로 공격 방향을 예측하세요.",
    },
    [5] = {
        kicker = "EVOLUTION 5 / 9",
        title  = "스켈레탈 + 애니메이션 획득!",
        sub    = "캐릭터가 살아 움직입니다. 적의 예비동작과 페인트 공격을 주의하세요.",
    },
    [6] = {
        kicker = "EVOLUTION 6 / 9",
        title  = "빛 + 노멀 맵 기능 획득!",
        sub    = "조명이 켜지고 벽 요철이 드러납니다. 성기사의 빛 강화가 활성화됩니다.",
    },
    [7] = {
        kicker = "EVOLUTION 7 / 9",
        title  = "그림자 기능 획득!",
        sub    = "그림자로만 보이는 투명 발판이 나타납니다. 공중 낙하 그림자를 주시하세요.",
    },
    [8] = {
        kicker = "EVOLUTION 8 / 9",
        title  = "파티클 이펙트 획득!",
        sub    = "화려한 이펙트와 속성 공격이 해금됩니다. 불은 회피, 전기는 쳐내기로 막으세요.",
    },
    [9] = {
        kicker = "EVOLUTION 9 / 9",
        title  = "지형 기능 획득!",
        sub    = "평지가 솟아오르며 최종 무대 '수료 심사'로 향하는 산길이 열립니다.",
    },
}

-- 동료 합류 문구 (5.1 합류 시점 확정안)
local JOIN_NOTICES = {
    seunghyun = {
        kicker = "NEW ALLY JOINED",
        title  = "사제 · 백승현 코치님 합류!",
        sub    = "소프트 스킬(판정 창 완화)과 '상점 제출하세요'(전체 회복)를 사용할 수 있습니다.",
    },
    jeonghwan = {
        kicker = "NEW ALLY JOINED",
        title  = "성기사 · 임정환 코치님 합류!",
        sub    = "지금까지 얻은 엔진 기능에 따라 아군 강화 효과가 누적됩니다.",
    },
}

-- 기존 jrpg_field.lua 호환 NPC 대사 (7팀 설정으로 교체)
local function GetInstructorDialogue(tutorialDone)
    return {
        {
            banner = "정글 라운지  |  훈련 안내",
            speaker = "황성민 (회피 탱커)",
            line1 = tutorialDone
                and "기본 감은 잡았네! 다시 한 번 타이밍 공격과 쳐내기 연습을 해볼까?"
                or  "전투 중 [5 / Q]로 대기 중인 박석원(마법사)과 교체할 수 있어!",
            line2 = "공격은 [SPACE], 회피는 [A / D / W / S], 쳐내기는 [E]로 공용 AP를 모아 봐.",
        },
    }
end

local NPC_MEMBER1_DIALOGUE = {
    {
        banner = "정글 라운지  |  파티 팁",
        speaker = "박석원 (마법사)",
        line1 = "내 '주문 캐스팅'은 3초 동안 W/A/S/D 10키를 순서대로 입력해 큰 피해를 넣어!",
        line2 = "필드에서도 [1 / 2 / 3]으로 칸을 고르고 [Q]를 누르면 바로 편성을 바꿀 수 있어.",
    },
}

local NPC_MEMBER2_DIALOGUE = {
    {
        banner = "정글 라운지  |  보스전 공략",
        speaker = "고준원 (바바리안)",
        line1 = "보스마다 자기만의 엔진 기능을 미리 쓰고 있어. 예고 방식을 보고 쳐내기 [E]를 노려 봐!",
        line2 = "체력이 떨어졌으면 저쪽 정글 시그니처 음료 자판기에서 전원 완전 회복하고 들어가자.",
    },
}

-- ============================================================================
-- 스토리 장면 (여기에 글만 쓰면 게임에 나온다)
-- ============================================================================
-- 키 이름이 "언제 나오는지"를 정한다. 키가 없으면 그 시점엔 아무것도 안 나온다.
-- 같은 장면은 한 판에 한 번만 나온다. 대사 중엔 전투/필드가 멈추고, 끝나면 하던 곳으로 돌아간다.
--
--   evolve_<n>          진화 n단계가 된 직후 (n = 1~9)              자동
--   battle_<적 id>      그 적과 전투가 시작될 때 (예: battle_boss_1)  A가 Present.OnBattleStart({ storyKey = 적 id })
--   join_<동료 id>      동료가 합류한 직후 (seunghyun | jeonghwan)   A·C가 Present.OnHeroJoined(id)
--   stage_<스테이지 id> 그 스테이지 필드에 들어갈 때 (예: stage_2)    C가 Present.OnFieldEnter(스테이지 id)
--   그 밖의 아무 키      코드에서 Present.PlayStory("키")로 직접 부를 때
--
-- 장면 한 칸 = 대화창 한 장.  banner(상단 제목) · speaker(이름) · line1 · line2
-- 이모지와 ★ ■ → 같은 기호는 글꼴에 없어 자동으로 빠지거나 바뀐다.
local STORY = {
    evolve_5 = { MID_DIALOGUE[1] },
    evolve_7 = { MID_DIALOGUE[2] },

    -- 예시 (주석을 풀고 고쳐 쓰면 된다)
    -- battle_boss_2 = {
    --     { banner = "STAGE 2  |  텍스처의 수문장", speaker = "고준원 (바바리안)",
    --       line1 = "저 녀석만 텍스처를 입고 있어. 이번엔 3D로 덤벼 온다!",
    --       line2 = "회피 칸이 다섯 개로 늘었으니 W / S도 잊지 마." },
    -- },
}

return {
    TEAM_CREDITS = TEAM_CREDITS,
    MID_DIALOGUE = MID_DIALOGUE,
    STORY = STORY,
    INTRO_DIALOGUE = INTRO_DIALOGUE,
    MID_DIALOGUE = MID_DIALOGUE,
    ENDING_DIALOGUE = ENDING_DIALOGUE,
    STAFF_ROLL_PAGES = STAFF_ROLL_PAGES,
    TUTORIAL_LINES = TUTORIAL_LINES,
    EVOLUTION_NOTICES = EVOLUTION_NOTICES,
    JOIN_NOTICES = JOIN_NOTICES,
    GetInstructorDialogue = GetInstructorDialogue,
    NPC_MEMBER1_DIALOGUE = NPC_MEMBER1_DIALOGUE,
    NPC_MEMBER2_DIALOGUE = NPC_MEMBER2_DIALOGUE,
}
