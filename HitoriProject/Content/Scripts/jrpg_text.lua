-- 대사, 스태프롤, 튜토리얼·진화·동료 합류 안내 문구 (소유: D)
-- jrpg_main.lua, jrpg_ui.lua, jrpg_field.lua, jrpg_evolution.lua가 사용한다.

local TEAM_CREDITS = {
    cohort = "KRAFTON JUNGLE  |  Game Tech Lab 4기  |  Team 7",
    gameTitle = "엔진 진화 RPG (가제)",
    members = {
        { name = "박석원 (마법사)",   role = "전투 시스템 · 직업 기술 · 모듈 아키텍처" },
        { name = "김종곤 (활 딜러)",  role = "엔진 진화 시스템 · 렌더링 · 카메라 · 에셋" },
        { name = "고준원 (바바리안)", role = "스테이지 9종 · 지형 · 적 콘텐츠 · 상태 유지" },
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
--   evolve_<1..9>               진화 n단계가 된 직후                      자동 (Evo.OnChanged)
--   stage_<1..9 | final>        그 스테이지 필드에 들어갈 때               C: Present.OnFieldEnter(stageId)
--   battle_<s1..s9_boss|final_boss>  보스 전투가 시작될 때                 A/C: Present.OnBattleStart({ isBoss = true, storyKey = encounterId })
--   join_<seunghyun|jeonghwan>  동료가 합류한 직후                         A/C: Present.OnHeroJoined(heroId)
--   ending_graduation           최종 보스 격파 후 수료식 연출               A/B/D: Present.PlayStory("ending_graduation", ...)
--
-- 장면 한 칸 = 대화창 한 장.  banner(상단 제목) · speaker(이름) · line1 · line2
-- 이모지와 글꼴에 없는 특수 기호는 쓰지 않는다 (Galmuri11 / Pretendard 공통 글리프만 사용).
local STORY = {
    -- ---------------------------------------------------------------- 진화 직후 (1~9단계)
    evolve_1 = {
        {
            banner  = "EVOLUTION 1 / 9  |  텍스처 해금",
            speaker = "황성민 (회피 탱커)",
            line1   = "세상에 색과 무늬가 입혀졌어! 아까까지 막혀 보이던 단색 벽에 문이 드러났네.",
            line2   = "앞으로 적 몸에 그려진 가로/세로 무늬를 보면 공격 방향을 미리 읽을 수 있겠어.",
        },
    },
    evolve_2 = {
        {
            banner  = "EVOLUTION 2 / 9  |  3D 원근 카메라 해금",
            speaker = "고준원 (바바리안)",
            line1   = "시점이 3D로 꺾이면서 위층으로 올라가는 계단이 보이기 시작했어!",
            line2   = "이제 수평 베기도 [W] 점프나 [S] 숙이기로 피할 수 있다. 입체 공간으로 가자!",
        },
    },
    evolve_3 = {
        {
            banner  = "EVOLUTION 3 / 9  |  오디오 해금",
            speaker = "김종곤 (활 딜러)",
            line1   = "드디어 세상에 소리가 돌아왔어! 배경음도, 발소리도 전부 들린다.",
            line2   = "숨겨진 벽 너머에서 나는 소리를 찾고, 전투에서는 예고음과 리듬 박자에 귀를 기울이자.",
        },
    },
    evolve_4 = {
        {
            banner  = "EVOLUTION 4 / 9  |  스태틱 메시 해금",
            speaker = "박석원 (마법사)",
            line1   = "단순한 도형 블록들이 진짜 모델과 다리, 사다리로 바뀌었네!",
            line2   = "적들이 든 무기 모양만 봐도 가로 베기인지 내려찍기인지 짐작할 수 있겠어.",
        },
    },
    evolve_5 = { MID_DIALOGUE[1] },
    evolve_6 = {
        {
            banner  = "EVOLUTION 6 / 9  |  빛과 노멀 맵 해금",
            speaker = "임정환 코치님 (성기사)",
            line1   = "조명이 켜지고 벽의 요철까지 또렷하게 드러났다. 숨겨진 문도 빛 아래선 못 숨기지.",
            line2   = "눈부신 섬광 공격에 당황하지 마라. 내 빛 강화 효과도 이제 본격적으로 힘을 낼 거다.",
        },
    },
    evolve_7 = { MID_DIALOGUE[2] },
    evolve_8 = {
        {
            banner  = "EVOLUTION 8 / 9  |  파티클 이펙트 해금",
            speaker = "박석원 (마법사)",
            line1   = "불꽃이랑 전기가 사방에 흩날린다! 길을 막던 덩굴도 불길에 타 버렸어.",
            line2   = "기억해, 불꽃 속성은 회피로만, 전기 속성은 쳐내기[E]로만 막아낼 수 있어!",
        },
    },
    evolve_9 = {
        {
            banner  = "EVOLUTION 9 / 9  |  하이트필드 지형 해금",
            speaker = "고준원 (바바리안)",
            line1   = "평평하던 땅이 솟아올라서 정상으로 이어지는 산길이 열렸어!",
            line2   = "엔진 기능 9종을 전부 되찾았다. 이제 저 너머 최종 무대 '수료 심사'만 남았어!",
        },
    },

    -- ---------------------------------------------------------------- 스테이지 입장 (1~9 + 최종)
    stage_1 = {
        {
            banner  = "STAGE 1  |  단색 1주차 구역",
            speaker = "고준원 (바바리안)",
            line1   = "온통 단색 도형뿐이네. 그래도 저쪽 자판기에서 체력은 채울 수 있을 것 같아.",
            line2   = "앞에 있는 적들부터 정리하고, 혼자 텍스처를 입은 보스를 찾아가자.",
        },
    },
    stage_2 = {
        {
            banner  = "STAGE 2  |  무늬가 열린 복도",
            speaker = "황성민 (회피 탱커)",
            line1   = "벽에 문양이 생기니까 드디어 게임 맵 같네. 적 무늬도 눈여겨보면서 싸우자.",
            line2   = "안쪽에서는 아직 2D 세상인데도 혼자 입체로 회전하는 녀석이 기다리고 있대.",
        },
    },
    stage_3 = {
        {
            banner  = "STAGE 3  |  소리 없는 3D 구역",
            speaker = "김종곤 (활 딜러)",
            line1   = "입체 시점으로 바뀌어서 마우스로 주위를 둘러볼 수 있어. 위층 길도 확인해 보자.",
            line2   = "아직 세상은 조용한데, 안쪽 보스 혼자만 소리를 내고 있다는 얘기가 들려.",
        },
    },
    stage_4 = {
        {
            banner  = "STAGE 4  |  울려 퍼지는 작업실",
            speaker = "박석원 (마법사)",
            line1   = "소리가 들리니까 전투 리듬이 훨씬 잘 잡히네! 비밀 통로 소리도 놓치지 마.",
            line2   = "이번 구역 보스는 도형이 아니라 진짜 무기와 모델을 갖추고 있대. 조심하자.",
        },
    },
    stage_5 = {
        {
            banner  = "STAGE 5  |  멈춘 모델들의 회랑",
            speaker = "황성민 (회피 탱커)",
            line1   = "모델은 제대로 생겼는데 다들 아직 뻣뻣하게 굳어 있네.",
            line2   = "이 근처에서 백승현 코치님 흔적도 보이고, 혼자 자연스럽게 움직이는 보스가 있다더라.",
        },
    },
    stage_6 = {
        {
            banner  = "STAGE 6  |  어둠 속 애니메이션 구역",
            speaker = "백승현 코치님 (사제)",
            line1   = "이제 다들 살아 움직이긴 하는데, 조명이 없어서 앞이 꽤 어둡네요.",
            line2   = "저 앞에서 혼자 빛을 내는 보스를 쓰러뜨리면 이 구역에도 불이 켜질 겁니다.",
        },
    },
    stage_7 = {
        {
            banner  = "STAGE 7  |  빛과 그림자의 경계",
            speaker = "김종곤 (활 딜러)",
            line1   = "조명이 들어오니까 벽 요철까지 다 보여! 그런데 아직 그림자가 하나도 없어.",
            line2   = "임정환 코치님도 이 구역에 계실 거야. 그림자 보스를 잡으면 투명 발판도 드러날걸.",
        },
    },
    stage_8 = {
        {
            banner  = "STAGE 8  |  그림자가 드리운 길",
            speaker = "임정환 코치님 (성기사)",
            line1   = "그림자를 밟고 건너는 구간이 있으니 발밑을 잘 살펴라.",
            line2   = "안쪽에서는 불꽃과 전기를 두른 보스가 버티고 있다. 속성 대응을 준비해 두자.",
        },
    },
    stage_9 = {
        {
            banner  = "STAGE 9  |  평지의 끝자락",
            speaker = "고준원 (바바리안)",
            line1   = "파티클까지 살아나니까 진짜 완성 직전 엔진 같다! 이제 마지막 지형 기능만 남았어.",
            line2   = "바닥을 솟구치게 만드는 보스를 넘으면 최종 무대로 올라갈 수 있다!",
        },
    },
    stage_final = {
        {
            banner  = "FINAL STAGE  |  수료 심사장",
            speaker = "황성민 (회피 탱커)",
            line1   = "1주차 단색 큐브에서 시작해서 여기 산 정상까지 전부 우리 손으로 되살렸어.",
            line2   = "자판기에서 마지막 정비 마치고, 7팀과 코치님들 전원 함께 수료 심사를 돌파하자!",
        },
    },

    -- ---------------------------------------------------------------- 보스 전투 개시 (1~9 + 최종)
    battle_s1_boss = {
        {
            banner  = "BOSS 1  |  텍스처 수호자",
            speaker = "황성민 (회피 탱커)",
            line1   = "저 녀석만 혼자 텍스처를 입고 있어! 몸의 무늬를 보고 공격 방향을 읽자.",
            line2   = "타이밍에 맞춰 [SPACE] 공격과 [A/D] 회피, [E] 쳐내기로 공용 AP를 모아!",
        },
    },
    battle_s2_boss = {
        {
            banner  = "BOSS 2  |  3D 큐브 수호자",
            speaker = "고준원 (바바리안)",
            line1   = "2D 평면에서 혼자 입체로 회전하고 있네! 저 녀석을 잡으면 3D가 열릴 거야.",
            line2   = "지금은 아직 2D 단계니까 수평 공격이 오면 [E] 쳐내기로 정면 돌파하자!",
        },
    },
    battle_s3_boss = {
        {
            banner  = "BOSS 3  |  공명의 수호자",
            speaker = "김종곤 (활 딜러)",
            line1   = "조용한 공간에서 저 보스한테서만 소리가 울려 퍼져!",
            line2   = "타격 직전에 들리는 예고음에 집중해서 회피나 쳐내기 타이밍을 맞춰 보자.",
        },
    },
    battle_s4_boss = {
        {
            banner  = "BOSS 4  |  메시 집행자",
            speaker = "박석원 (마법사)",
            line1   = "도형이 아니라 진짜 무기를 들고 서 있어! 무기 모양을 보고 공격 방향을 판단해.",
            line2   = "공용 AP가 모이면 직업 기술로 한 번에 밀어붙이자!",
        },
    },
    battle_s5_boss = {
        {
            banner  = "BOSS 5  |  움직이는 인형사",
            speaker = "고준원 (바바리안)",
            line1   = "저 보스는 혼자 팔다리를 움직이며 예비동작을 취해! 가짜 돌진 페인트도 섞는다!",
            line2   = "속임수에 먼저 눌렀다간 입력이 잠기니까, 진짜 타격 순간까지 눈을 떼지 마!",
        },
    },
    battle_s6_boss = {
        {
            banner  = "BOSS 6  |  눈부신 광원",
            speaker = "백승현 코치님 (사제)",
            line1   = "강한 빛을 터뜨려 시야를 흔드는 보스군요. 번쩍이는 순간에 놀라지 마세요.",
            line2   = "판정이 까다로우면 제 소프트 스킬로 타이밍 창을 넓혀 드리겠습니다.",
        },
    },
    battle_s7_boss = {
        {
            banner  = "BOSS 7  |  그림자 군주",
            speaker = "김종곤 (활 딜러)",
            line1   = "공중으로 뛰어올랐다가 내려찍는 공격이야! 바닥 그림자 크기를 주시해!",
            line2   = "그림자가 가장 커지는 순간에 맞춰 [E] 쳐내기를 넣으면 크게 반격할 수 있어.",
        },
    },
    battle_s8_boss = {
        {
            banner  = "BOSS 8  |  원소 폭풍",
            speaker = "임정환 코치님 (성기사)",
            line1   = "불꽃과 전기 파티클을 두른 강적이다! 속성 표시를 절대 놓치지 마라.",
            line2   = "화염은 회피로 피하고, 전기는 [E] 쳐내기로 받아쳐라. 내가 강화를 걸어 주마!",
        },
    },
    battle_s9_boss = {
        {
            banner  = "BOSS 9  |  대지의 조율자",
            speaker = "박석원 (마법사)",
            line1   = "발밑 지형까지 뒤흔드는 마지막 기능 보스야! 지금까지 익힌 기믹이 전부 섞여 나와.",
            line2   = "전원 교체와 버프를 총동원해서 마지막 하이트필드 기능을 되찾자!",
        },
    },
    battle_final_boss = {
        {
            banner  = "FINAL BOSS  |  수료 심사",
            speaker = "고준원 (바바리안)",
            line1   = "드디어 최종 보스 '수료 심사'다! 15주 동안 쌓아 올린 엔진 기능을 전부 쏟아붓자!",
            line2   = "7팀 전원 출격! 완벽한 타이밍과 쳐내기로 수료증을 쟁취한다!",
        },
    },

    -- ---------------------------------------------------------------- 동료 합류 (자동 호출)
    join_seunghyun = {
        {
            banner  = "NEW ALLY  |  백승현 코치님 합류",
            speaker = "백승현 코치님 (사제)",
            line1   = "다들 여기까지 잘 버텨 왔네요. 이제부터 저도 파티에 합류하겠습니다.",
            line2   = "소프트 스킬로 판정 창을 넓혀 드리고, 위급할 땐 '상점 제출하세요'로 전원 회복해 드리죠!",
        },
    },
    join_jeonghwan = {
        {
            banner  = "NEW ALLY  |  임정환 코치님 합류",
            speaker = "임정환 코치님 (성기사)",
            line1   = "엔진 기능이 꽤 많이 돌아왔군. 여기서부턴 내가 선봉에서 힘을 보태겠다.",
            line2   = "해금한 기능이 많을수록 내 강화 버프도 강해진다. 군고구마라떼 기운으로 끝까지 밀어붙이자!",
        },
    },

    -- ---------------------------------------------------------------- 엔딩 수료식 (완성된 세계 카메라 -> 수료식 -> 크레딧)
    ending_graduation = {
        {
            banner  = "GRADUATION CEREMONY  |  완성된 세계",
            speaker = "백승현 코치님 (사제)",
            line1   = "빛과 그림자, 파티클과 지형까지... 여러분이 만든 엔진 세계가 완전히 되살아났습니다.",
            line2   = "크래프톤 정글 게임테크랩 4기 7팀, 15주간의 수료 심사를 전원 통과하셨습니다!",
        },
        {
            banner  = "GRADUATION CEREMONY  |  수료 소감",
            speaker = "임정환 코치님 (성기사)",
            line1   = "1주차 단색 도형에서 멈추지 않고 끝까지 완성해 낸 끈기가 오늘의 결과를 만들었다.",
            line2   = "이제 정글 시그니처 음료와 군고구마라떼로 축배를 들고, 스태프롤로 여정을 마무리하자!",
        },
    },
}

-- 엔딩 수료식 컷 구성 메타데이터 (B 카메라 연출 · C 씬 배치 · D STORY-02 공유 기준)
local ENDING_GRADUATION_BEATS = {
    {
        id          = "panorama",
        durationSec = 4.0,
        cameraHint  = "완성된 Stage 9 / 최종 무대 전경 패닝 (지형, 조명, 그림자, 파티클 강조)",
        dialogueKey = nil,
    },
    {
        id          = "ceremony_victory",
        durationSec = nil,
        cameraHint  = "파티 6인 정렬 미디엄 샷 (팀원 4인 + 코치 2인)",
        dialogueKey = "ENDING_DIALOGUE",
    },
    {
        id          = "ceremony_speech",
        durationSec = nil,
        cameraHint  = "코치 2인 클로즈업 후 전체 축하 와이드 샷",
        dialogueKey = "ending_graduation",
    },
    {
        id          = "staff_roll",
        durationSec = nil,
        cameraHint  = "완성된 월드 천천히 회전 배경 + JRPG_Credits 페이지 순차 재생",
        dialogueKey = "STAFF_ROLL_PAGES",
    },
    {
        id          = "final_result",
        durationSec = nil,
        cameraHint  = "JRPG_Result 최종 스코어 및 랭크(S/A/B/C) 화면 전환",
        dialogueKey = nil,
    },
}

return {
    TEAM_CREDITS = TEAM_CREDITS,
    STORY = STORY,
    INTRO_DIALOGUE = INTRO_DIALOGUE,
    MID_DIALOGUE = MID_DIALOGUE,
    ENDING_DIALOGUE = ENDING_DIALOGUE,
    ENDING_GRADUATION_BEATS = ENDING_GRADUATION_BEATS,
    STAFF_ROLL_PAGES = STAFF_ROLL_PAGES,
    TUTORIAL_LINES = TUTORIAL_LINES,
    EVOLUTION_NOTICES = EVOLUTION_NOTICES,
    JOIN_NOTICES = JOIN_NOTICES,
    GetInstructorDialogue = GetInstructorDialogue,
    NPC_MEMBER1_DIALOGUE = NPC_MEMBER1_DIALOGUE,
    NPC_MEMBER2_DIALOGUE = NPC_MEMBER2_DIALOGUE,
}
