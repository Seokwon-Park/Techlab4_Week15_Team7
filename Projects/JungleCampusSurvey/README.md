# 정글 캠퍼스 건축 모형

Primitive 캠퍼스와 단계별 테스트 씬의 경로는 [캠퍼스 진화 테스트 월드](Campus-Stages.md)에 있다.

`JungleCampusSurvey.blend`를 열면 교육동 옥외 계단의 마지막 단과 위층 포장이 보인다. 마우스 가운데 버튼을 누르고 움직이면 주위를 회전할 수 있다. 숫자 키패드 0으로 기준 카메라로 돌아간다. Outliner의 `00 Reference Cameras`에서 다른 카메라를 선택하고 Ctrl+숫자 키패드 0을 누르면 그 시점으로 바뀐다. 위층 접속부를 다시 보려면 `View_StairTop`을 선택한다.

`Open-CampusSurvey.cmd`를 실행하면 Hitori 에디터가 `Content/Scenes/Test_C_Campus_Survey.scene`을 연다. 재생 버튼을 누르면 교육동 도로 쪽 입구에서 시작한다. 여기서 1·2층 유리벽의 모서리가 수직으로 만나는지, 아래층 유리 너머의 계단과 위층의 문 개구부가 보이는지 확인할 수 있다. 정지 버튼을 누르면 에디터로 돌아온다. 에디터 원근 뷰에서는 마우스 오른쪽 버튼을 누른 채 WASD로 이동한다. [현재 Hitori 화면 네 장](Previews/Hitori-Campus-Objects.jpg)에서 양쪽 주황 발코니, 숙소 정원길, 정면 주차면을 볼 수 있다.

## 프로젝트 열기

이 폴더의 `JungleCampusSurvey.hproject`를 Hitori Editor로 연다. 저장소에서 에디터를 빌드했다면 `Open-CampusSurvey.cmd`가 `Build/Bin`의 에디터를 찾는다. 다른 위치의 에디터를 쓸 때는 첫 번째 인수로 실행 파일 경로를 넘긴다.

```powershell
.\Projects\JungleCampusSurvey\Open-CampusSurvey.cmd "C:\path\to\HitoriEditor.exe"
```

기본으로 Survey 씬이 열린다. **Content Drawer → Scenes**에서 Primitive 또는 원하는 Stage 씬을 열고 **Play**를 누른다. 이 프로젝트의 씬 좌표 단위는 1m다. 에셋 캐시는 에디터가 생성한다.

## 실물·도면과 씬 비교

잔디·콘크리트 블록·아스팔트가 이어지는 메시에는 에디터에서 저장한 지형 알베도와 노멀맵을 같은 타일 크기로 사용한다. `Tools/apply_crossing_surface.py`는 연결부의 지형 가중치와 바닥 메시의 색·노멀을 같은 좌표에서 굽는다. 세 갈래 보행로는 회색 블록으로 이어지고, 표시된 계단 옆 바닥은 잔디로 바뀐다. 기존 짙은 벽돌은 표시 밖의 출입구 앞에 쓰인다. [Hitori 연결부](Previews/Finishes/Hitori-Crossing.jpg) · [Blender 연결부](Previews/Finishes/CrossingRepaint.png)

[교육동 정면과 나란한 주차면](Previews/Hitori-FrontBays.png)에는 창과 주차면 앞 석재 바닥이 보인다. [두 동 사이 보행로 비교](Previews/Ground-Report-Comparison.jpg)는 서쪽 현관과 동쪽 계단 주변의 높이 관계를 보여준다.

[객체별 대조표](Previews/Campus-Object-Index.html)에서 현재 씬의 이름이나 부재를 검색할 수 있다. 사진에 보이는 형상, 도면에만 나온 배치, 가려져서 추정한 세부에 사용한 근거를 기록했다.

- [교육동 외관과 정면 광장](Previews/Aerial-Balcony-Comparison.jpg)에서 정면·서측의 창, 지붕 장비, 서쪽 포장 띠와 주차면을 항공사진과 비교할 수 있다.
- [교육동 중정의 세 발코니](Previews/Reported-Balconies-Comparison.jpg)에서 열린 바깥 면과 주황색 천장, 금속 난간과 뒤로 물린 유리벽을 확인할 수 있다.
- [숙소 정원 도면과 계단](Previews/Nest-Plan-Comparison.jpg)에서 세 포장길과 큰 계단, 화단 안의 네 좌석 공간을 비교할 수 있다.
- [숙소 객실과 공용실](Previews/Nest-Interior-Comparison.jpg)에서 1층 도면의 트윈 침대와 책상, 공용실 배치를 볼 수 있다. 위층 객실 가구는 1층 도면을 참고해 배치했다.
- [두 동 사이의 지표](Previews/Ground-Report-Comparison.jpg)에서 계단과 기둥 사이의 지면이 외벽에 닿고, 낮은 중정 쪽으로 포장길이 이어지는 모습을 볼 수 있다.

교육동 지하 1층 정원은 현장 영상 2분 10초에 보이는 안내판과 미니어처 영상 1분 16초~1분 20초를 대조해 배치했다. 네 식재 구역의 윤곽 안에 원형 좌석과 U자 테라스가 들어가며, 짧은 다섯 단이 테라스 높이를 잇는다. 정원에서 유리 전실을 지나 로비로 들어가는 두 개구부와 식당 쪽 개구부가 있다. [지하 정원 정비 당시의 비교](Previews/Hitori-Courtyard-Revision.jpg)와 [당시 입구 화면](Previews/Hitori-Base-Entrances.jpg)에는 전실과 문턱을 가까이에서 본 모습이 있다. 안내판과 미니어처를 맞춰도 원형 좌석 중심에는 약 2m 차이가 있어 안내판 위치를 따랐다.

숙소 정원은 현장 영상 8초의 안내판과 15초의 좌석, 미니어처 1분 3초의 화단 사이 길을 1층 정원 도면의 모서리와 높이 표기에 맞췄다. 네 화단 안쪽으로 포장이 이어지고 정원 길에는 짧은 돌계단 일곱 곳이 있다.

교육동의 주황색 계단은 1층 안내도에 그려진 두 사선으로 계단 방향과 데크 가장자리를 정했다. 미니어처 71.80초와 75.93초에서는 두 측판의 끝이 데크와 낮은 지붕에 어떻게 겹쳐 보이는지 확인했고, 현장 영상 1분 44초에서는 측판과 디딤판 형태를 대조했다. 계단 상단은 `View_Stair71`에서 확인할 수 있다. 숙소동 문 위치는 1층 안내도의 네 출입구와 피난안내도의 벽 개구부를 기준으로 잡았다. 계단 단수, 문 치수, 난간 사이의 세부 간격과 가려진 지면의 정확한 경사는 실측 자료가 없어 근사했다.

`Tools/build_campus.py`는 빈 씬에서 건물, 지형, 실내와 충돌체를 생성한다. `Tools/verify_scene.py`는 저장된 씬과 OBJ를 다시 읽어 층간 정렬, 유리 재질, 네 숙소동 입구부터 복도까지의 개구부, 층판을 검사한다. 가든에서는 양쪽 지하 외벽과 계단 옆의 지표, 큰 계단의 단과 참, 두 해상도의 지형을 대조한다. 주황 계단에서는 상부 포장의 평면 윤곽, 디딤판과 참의 지지, 상부 2m 통로와 머리 위 여유, 낮은 지붕과 세 면의 유리를 확인한다.

현재 배포 씬은 에디터 저장본이다. 기존 `verify_scene.py`는 생성 직후 조명 액터의 컴포넌트 목록을 가정하므로, 이 저장본에서는 `B1_garden_path_light_1`의 루트 검사에서 중단한다. 배포본 검증에서는 12개 씬의 에셋 경로, Stage05~09 및 Final의 해금 조건과 Blender 원본 열기를 확인했다.
