# 캠퍼스 진화 테스트 월드

## 씬 구성

- `Test_C_Campus_Survey.scene`은 실제 캠퍼스 배치와 외관, 정원, 주요 실내 및 재질을 담은 정밀 모형이다.
- `Test_C_Campus_Primitive.scene`은 스태틱 메시 기능 해금 전의 캠퍼스 원본이다. 기본 도형을 사용하며, 교육동 정문 아래 야외 로비와 두 동 사이 보행로는 개방돼 있다.
- Stage01~04는 Primitive의 같은 배치에서 기능 해금 상태를 비교한다. Stage05~09와 Final은 정밀 모형을 사용한다. 각 씬은 독립적으로 열 수 있다.

## 독립 테스트 월드

`Open-CampusSurvey.cmd`로 프로젝트를 연 뒤 **Content Drawer → Scenes**에서 `Test_C_Campus_Stage01.scene`~`Test_C_Campus_Stage04.scene`을 열 수 있다. 네 씬은 `Test_C_Campus_Primitive.scene`의 캠퍼스 배치를 공유한다. **Play**에서 **WASD**로 이동하고, Stage03~04는 마우스로 3인칭 시점을 돌린다. Stage04에서 **F**를 누르면 정문 앞 위치 음향이 재생된다. **Stop**하면 에디터로 돌아간다.

Stage05~09와 Final의 **N/P**는 다음/이전 테스트 맵, **F**는 기능 샘플, **R**은 프리뷰 시점 복귀, **Tab**은 기본 폰 시점 복귀다.

| 테스트 씬 접미사 | `Evo.Stage` | 이 상태에서 추가된 기능 |
| --- | ---: | --- |
| Stage01 | 0 | 직교 탑뷰, 단색 도형 |
| Stage02 | 1 | 직교 탑뷰, 텍스처 |
| Stage03 | 2 | 원근 3인칭 |
| Stage04 | 3 | 원근 3인칭, 위치 음향 |
| Stage05 | 4 | 기존 캠퍼스 스태틱 메시 |
| Stage06 | 5 | 스켈레탈 메시와 F 애니메이션 |
| Stage07 | 6 | 조명과 노멀맵 |
| Stage08 | 7 | 그림자 |
| Stage09 | 8 | 바람 파티클 |
| Final | 9 | 외곽 높이맵 전환 |

Stage01~02의 지붕 바는 탑뷰에서 외곽과 중정 안쪽 창문을 가린다. Stage01에서는 지붕·바·정문 마당·양옆길이 같은 무텍스처 베이스컬러를 쓴다. Stage02~04에서는 지붕·바와 이어지는 포장에 거리 기준 UV와 텍스처가 적용된다. 원통형 부재는 윤곽과 내부를 채운 `.bodysetup`을 사용한다. 테스트 씬 파일 이름의 `Final`은 기능이 9개 해금된 캠퍼스 상태다.

`Tools/build_primitive_stages.py`는 저장된 Primitive에서 Stage01~04를 다시 만든다. `Tools/refine_primitive_roof_and_paving.py`는 저장된 Primitive의 지붕 바와 포장 UV를 갱신한다. `Tools/verify_stage_worlds.py`는 Stage05~09 및 Final의 재질·메시·스크립트 경로와 해금 조건을 확인한다. 최종 외곽 접근로는 앞 단계의 높이맵 대비 최대 4.4m 올라간다.

Play 진입 후 각 해금 효과와 외곽 보행은 엔진에서 확인한다. Stage05 이후의 테스트 카메라는 에디터 Outliner의 `CampusStage_View`에 있다. 이 씬들은 기능 확인용이며 본편 전투와 스테이지 전환은 별도 통합 작업이다.

## 한 월드로 합칠 때

`Content/Scripts/campus_stage_profiles.lua`에 `Evo.Stage`, 기능, 공통 카메라 좌표와 테스트 씬 경로가 있다. `Tools/build_stage_worlds.py`가 같은 표에서 각 씬과 프로필을 만든다. 각 월드를 검증한 뒤 현재 N/P의 `OpenLevel()` 호출을 같은 월드에서 `Evo.SetStage()`를 호출하는 방식으로 연결한다.

합칠 때는 각 구역의 `_Shape/_Tex/_Mesh` 전환을 원격 `jrpg_evolution.lua`의 버전 컴포넌트 계약에 맞추고, 시각 상태 및 충돌·트리거를 함께 전환한다. 최종 접근로는 평평한 메시 바닥에 `_Flat`, 하나의 랜드스케이프에 `_Terrain`을 사용해 `jrpg_evo_terrain.lua`와 연결한다. 양방향 전환과 체크포인트 복구를 검증한 뒤 테스트용 F·N·P 입력을 본편의 보스 해금 및 길 개방 이벤트로 바꾼다.
