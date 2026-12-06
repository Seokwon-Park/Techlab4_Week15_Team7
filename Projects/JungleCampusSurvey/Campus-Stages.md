# 캠퍼스 스테이지

이 패키지는 플레이어와 씬의 시각 상태를 통합팀에 전달한다. 각 Stage 씬에는 `AMyCharacter` 플레이어가 있고 `AGameModeBase`를 사용한다. 전투, 보스 해금, 스테이지 연결, 전멸·재시도, 체크포인트 복원은 본편 통합에서 연결한다. 로컬 제작용 `F/N/P/R` 시연, 안내 HUD, 샘플 애니메이션·음향 호출은 배포 씬에서 제외했다.

## 씬 열기

`Open-CampusSurvey.cmd`로 프로젝트를 열고 Content Drawer의 Scenes에서 다음 파일을 선택한다. Play에서 `WASD`로 이동하고, Stage03 이후에는 마우스로 3인칭 카메라를 돌린다. Stage01~02는 카메라 스크립트가 직교 탑뷰를 초기화한다. Stop으로 편집 상태에 돌아간다.

| 씬 파일 | 배포된 상태 |
| --- | --- |
| `Test_C_Campus_Survey.scene` | 정밀 캠퍼스 편집 원본, B1 실내와 상점, 복사용 벽 샘플 |
| `Test_C_Campus_Primitive.scene` | 기본 도형 편집 원본과 플레이어 시작 위치 |
| `Test_C_Campus_Stage01.scene` | 단색 기본 도형, 직교 탑뷰 |
| `Test_C_Campus_Stage02.scene` | 텍스처가 있는 기본 도형, 직교 탑뷰 |
| `Test_C_Campus_Stage03.scene` | 텍스처가 있는 기본 도형, 원근 3인칭 |
| `Test_C_Campus_Stage04.scene` | 원근 3인칭 기본 도형, 본편 통합에서 오디오를 연결할 구간 |
| `Test_C_Campus_Stage05.scene` | 정밀 캠퍼스, 사람 메시 플레이어, 일반 메시 Unlit |
| `Test_C_Campus_Stage06.scene` | 정밀 캠퍼스, 스켈레탈 플레이어, 일반 메시 Unlit. 애니메이션 연결은 본편 담당 |
| `Test_C_Campus_Stage07.scene` | 조명과 메시 노멀맵 |
| `Test_C_Campus_Stage08.scene` | 태양 및 지정 광원의 그림자 |
| `Test_C_Campus_Stage09.scene` | 외곽길 바람 파티클 |
| `Test_C_Campus_Final.scene` | 바람 파티클과 상승한 외곽길 |

## 해금 연동 시 참고

- 기능 순서는 텍스처 → 3D → 오디오 → 정밀 스태틱 메시 → 스켈레탈 애니메이션 → 조명·노멀맵 → 그림자 → 파티클 → 지형이다. 보스를 클리어한 뒤 다음 스테이지에서 플레이어에게 기능이 열린다.
- Stage05에도 사람 형태를 표시하는 스켈레탈 메시가 들어 있다. Stage05~06의 일반 메시 머티리얼은 Unlit이며, Landscape 슬롯에는 노멀 텍스처 참조가 남아 있다.
- Stage05~09는 이미 높이맵과 지형 충돌을 사용한다. Final은 별도의 상승 높이맵과 스플랫맵을 쓴다. 높이맵 해금 범위는 이 구현을 기준으로 기획과 조율한다.
- Stage05~07 광원의 그림자 생성은 비활성 상태이며 일부 메시의 캐스터 플래그는 남아 있다. Stage08부터 그림자 광원이 켜진다.
- Stage09와 Final의 바람은 `Campus wind` 액터에 들어 있다. 오디오 이벤트와 애니메이션 타이밍은 이 패키지에서 시작하지 않는다.

## 본편 연결

Survey와 Primitive를 바탕으로 단일 필드 월드에 시각 상태를 통합할 때는 `Evo.SetStage()`와 본편 레벨 전환 계약에 연결한다. 이 패키지에는 전투 또는 시나리오 진행용 트리거를 넣지 않았다.
