# Techlab4_Week15_Team7 — 게임잼: 엔진이 진화하는 턴제 RPG

> 크래프톤 정글 게임테크랩 4기 · 15주차 (2026-12-03 ~ 2026-12-07) · 7팀
> 14주차 엔진을 옮겨와서 시작했습니다 (`Seokwon-Park/Techlab4_Week14_Team8@6d6950f`).

## 개요

지난 14주 동안 만든 Hitori 엔진으로 만든 30~40분 분량의 턴제 RPG입니다.
보스를 이길 때마다 엔진 기능이 하나씩 켜집니다(텍스처 → 3D → 오디오 → 스태틱 메시 → 스켈레탈 애니메이션 → 라이팅 → 그림자 → 파티클 → 지형).
그래서 화면이 1주차 수준의 흑백 2D에서 최종 엔진의 3D로 "진화"하고, 켜진 기능마다 새 전투 기믹이 생깁니다.

## 팀

| 역할 | 담당 | 범위 |
|---|---|---|
| **A** | `SeokwonPark`(박석원) | 전투 규칙, 직업 기술, 메인 상태 기계, 모듈 분리 |
| B | `Jonggon Kim` | 진화 시스템(C++ 포함), 연출, 전투 카메라, 외부 에셋 |
| C | `KO JUNWON`(고준원) | 스테이지·필드, 저장·체크포인트, 적 데이터 |
| D | `SeongminHwang` | UI, 대사·스토리, 오디오, 전투 연출 |

## 주요 기능

- 필드 탐험 → 적 조우 → 턴제 전투 → 보스 처치 시 진화 연출 → 숨은 길 열림
- 실시간 판정 전투: 적의 공격 시간표에 맞춰 회피(A/D/W/S)와 쳐내기(E), ±ms 판정 창
- 파티 공용 AP, 다수 적, 속도순 턴, 직업 기술
- 진화 단계별 연출(기능 켜짐 컷신), 2D 도트 전투에서 3D 전투로 전환
- 필드에서 적을 만나면 화면이 깨지며 전투로 전환

## 내가 맡은 부분 (A — 전투)

- **모듈 분리**: 하나의 `jrpg_game.lua`를 메인·전투·필드·UI·데이터 모듈로 분리하고, 직접 만든 로더를 엔진의 `require`로 교체
- **전투 코어**: 실시간 전투 시계(히트스톱·타임스톱 중 정지), ms 단위 회피·쳐내기 판정, 공용 AP, 다수 적, 직업 기술
- **연결**: 전투를 연출 모듈(`jrpg_present`)과 진화 단계(`jrpg_evolution`)에 연결, 보스 승리 → 진화, 적의 보스 예외를 진화 단계에 연결, 첫 조우 튜토리얼
- **전투 연출·UI**: 마름모 판정 링, 타이밍 바와 실제 판정 일치, 턴 대기열 카드, 명령 메뉴, 2D 도트 전투와 원거리 연출, 전투 종료 페이드
- **규칙 보완**: 캐릭터별 AP, 아이템 메뉴, 전멸 시에만 대기 멤버 자동 투입, 난이도 조정
- **엔진**: 화면 깨짐 전환 효과와 Lua 함수, 프로젝트 설정 창(시작 맵), 게임 마우스 피킹 시점 수정

## 구조

```mermaid
flowchart TB
    Main["jrpg_main<br/>상태 기계"] --> Field[jrpg_field]
    Main --> Battle[jrpg_battle]
    Main --> Present["jrpg_present<br/>UI · FX · Text"]
    Main --> Evo["jrpg_evolution<br/>진화 단계 0~9"]
    Battle --> Clock[jrpg_battle_clock]
    Battle --> Judge[jrpg_battle_judge]
    Battle --> BP[jrpg_battle_present]
    Battle --> Data["jrpg_data_party<br/>jrpg_data_enemy"]
    Battle --> Session[jrpg_session]
    Field --> Session
    Judge --> Clock
```

```mermaid
stateDiagram-v2
    [*] --> BOOT_SPLASH
    BOOT_SPLASH --> TITLE
    TITLE --> INTRO_CUTSCENE
    INTRO_CUTSCENE --> FIELD
    FIELD --> NPC_DIALOGUE
    NPC_DIALOGUE --> FIELD
    FIELD --> BATTLE: 적 조우
    BATTLE --> FIELD: 승리 (보스면 진화 연출)
    BATTLE --> GAME_OVER: 전멸
    GAME_OVER --> BATTLE: 재도전 (보스전)
    GAME_OVER --> FIELD: 재도전 (체크포인트)
    BATTLE --> ENDING_CUTSCENE: 최종 보스 처치
    ENDING_CUTSCENE --> STAFF_ROLL
    STAFF_ROLL --> RESULT_RANK
```

```mermaid
sequenceDiagram
    participant E as 적 공격 시간표
    participant C as 전투 시계 (ms)
    participant J as 판정
    participant P as 연출·UI
    E->>C: 타격 시각 예약
    Note over C: 히트스톱·타임스톱 중 정지
    P->>J: 회피(A/D/W/S) · 쳐내기(E) 입력
    J->>C: 현재 전투 시각
    J->>J: 타격 시각 ± 판정 창 비교
    J-->>P: 판정 이벤트 (Perfect / 성공 / 실패)
```

## 빌드 및 실행

1. 서브모듈을 받습니다: `git submodule update --init --recursive`
2. `SlnGenerator.bat`으로 `Hitori.slnx`를 생성합니다.
3. Visual Studio 2022에서 `x64`로 빌드하고 에디터에서 `HitoriProject`를 엽니다.
4. 메인 씬은 `HitoriProject/Content/Scenes/JRPG_JungleCampus.scene`입니다.

## 더 읽을거리

- [Docs/INDEX.md](Docs/INDEX.md) — 팀 문서 목록
- [Docs/JRPG_Contract.md](Docs/JRPG_Contract.md) — 모듈 간 약속
- [Docs/codemap/Scripts.md](Docs/codemap/Scripts.md) — Lua 모듈 지도

## 저장소 이력

이전: [Week14](https://github.com/Seokwon-Park/Techlab4_Week14_Team8)
