# 정글 캠퍼스 씬 배포본

현재 편집 기준은 `Test_C_Campus_Survey.scene`과 `Test_C_Campus_Primitive.scene`이다. 단계별 시각 상태와 실행법은 [Campus-Stages.md](Campus-Stages.md), 이번 변경과 검증 범위는 [Campus-Changes.md](Campus-Changes.md)에 있다.

저장소에서 에디터를 빌드한 뒤 `Projects/JungleCampusSurvey/Open-CampusSurvey.cmd`를 실행한다. 설치 위치가 다르면 명령의 첫 인수로 `HitoriEditor.exe`의 전체 경로를 넘긴다. 에디터용 프로젝트 파일은 `JungleCampusSurvey.hproject`다.

## 편집 기준

- 실제 모델과 실내가 필요한 작업은 Survey에서 시작한다. Primitive는 기본 도형 캠퍼스의 원본이다.
- 상세 캠퍼스 Stage05~Final은 Survey의 구조를 공유하고 단계마다 머티리얼·조명·표시 조건을 저장한다. Stage01~04는 Primitive를 기준으로 만든다.
- 좌표 단위는 미터, 수직축은 Z다. 메시와 함께 놓인 `.obj.bodysetup`이 해당 스태틱 메시의 충돌 형상을 제공한다.
- 벽을 추가할 때는 Survey의 `Reference Parts/Wall Samples` 폴더에서 액터를 복사한다. Outliner의 `WallSample_` 검색과 `F` 키로 찾을 수 있다.
- 정점 또는 머티리얼을 애셋 수준에서 편집하면 같은 애셋을 참조하는 다른 액터에도 반영된다. 개별 모듈만 바꾸려면 먼저 해당 메시나 머티리얼을 복제한다.

## 참고 자료

- [객체별 대조표](Previews/Campus-Object-Index.html)
- [교육동 외관 비교](Previews/Aerial-Balcony-Comparison.jpg)
- [숙소동 실내 비교](Previews/Nest-Interior-Comparison.jpg)
- [교육동 중정 및 출입구 비교](Previews/Hitori-Courtyard-Revision.jpg)

`JungleCampusSurvey.blend`와 `Previews/`는 이전 제작·현장 대조 자료다. 현재 엔진 씬, 충돌, 액터 배치는 Hitori 저장본을 확인한다.
