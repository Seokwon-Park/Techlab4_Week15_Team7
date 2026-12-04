-- 적 데이터 (소유: C). jrpg_game.lua가 require로 불러온다.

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

return {
    ENEMY_DB = ENEMY_DB,
}
