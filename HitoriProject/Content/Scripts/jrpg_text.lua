-- 대사와 스태프롤 (소유: D). jrpg_main.lua, jrpg_ui.lua, jrpg_field.lua가 쓴다.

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

-- 마을 교관: 튜토리얼 전투를 끝냈는지에 따라 첫 줄이 달라진다.
local function GetInstructorDialogue(tutorialDone)
    return {
        {
            banner = "정글 마을 · 전투 교관",
            speaker = "전투 교관 · 제4원정대 훈련소",
            line1 = tutorialDone
                and "훌륭한 파티 교체 연계였네! 다시 한 번 훈련 전투를 해볼 텐가?"
                or  "환영하네! 전투 중 [5 / Q] 파티원 교체로 대기 중인 리나(암살자)나 브람(버서커)을 투입해 보게!",
            line2 = "공격/스킬 시 황금 구간에서 [SPACE / ENTER / 클릭]으로 1.5배 타격을 노려보게!",
        },
    }
end

local NPC_MEMBER1_DIALOGUE = {
    {
        banner = "정글 마을 · 파티 교체 팁",
        speaker = "암살자 · 리나",
        line1 = "제 '그림자 일섬'은 2.4배 치명타 데미지를 넣을 수 있어요! 보스전 마무리 때 교체 투입해 주세요!",
        line2 = "필드에서도 [Q]를 누르거나 파티원 카드를 두 번 클릭하면 대기 멤버와 바로 교체됩니다.",
    },
}

local NPC_MEMBER2_DIALOGUE = {
    {
        banner = "정글 마을 · 보스전 공략",
        speaker = "버서커 · 브람",
        line1 = "보스가 페이즈 2에서 전체 공격을 예고할 때 나를 투입해서 '대지 분쇄'를 쓰면 공격+방어가 동시에 된다!",
        line2 = "동쪽 안개의 초원에서 보물 상자·회복의 샘·세이브 크리스탈을 꼭 챙기고 보스방으로 가자!",
    },
}

return {
    INTRO_DIALOGUE = INTRO_DIALOGUE,
    ENDING_DIALOGUE = ENDING_DIALOGUE,
    STAFF_ROLL_PAGES = STAFF_ROLL_PAGES,
    GetInstructorDialogue = GetInstructorDialogue,
    NPC_MEMBER1_DIALOGUE = NPC_MEMBER1_DIALOGUE,
    NPC_MEMBER2_DIALOGUE = NPC_MEMBER2_DIALOGUE,
}
