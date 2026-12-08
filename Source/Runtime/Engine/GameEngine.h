#pragma once

#include "Engine.h"
#include "Engine/GameSettings.h"
#include "Engine/Viewport.h"

#include "UI/UIRenderer.h"
#include "UI/UIDrawList.h"
#include "GameEngine.generated.h"

class FGameViewportClient;

UCLASS()
class UGameEngine : public UEngine
{
	GENERATED_BODY()
public:
	FEngineConfig GetConfig() const override;

	// 설정을 읽고 UI 렌더러를 만든다. 월드는 아직 없다.
	bool Init() override;
	// 시작 맵을 열고 BeginPlay를 호출한다.
	bool Start() override;
	void Tick(float DeltaTime) override;
	void PreExit() override;

	// 첫 맵: 컨텍스트와 게임 인스턴스를 만들고 씬 파일로 Game 월드를 연다.
	// 이후 전환은 UGameplayStatics::OpenLevel → UEngine::LoadMap으로 간다.
	bool OpenStartupMap(const FString& MapPath);
private:
	void DispatchInput(FGameViewportClient& Viewport, float DeltaTime);

	// 마우스 캡처 (에디터 PIE의 BeginPIEMouseCapture와 같은 동작).
	// 창이 앞에 있으면 커서를 창 안에 가두고, 컨트롤러가 커서를 숨기는 모드면 숨긴 채 매 프레임 중앙으로 되돌려 이동량을 잰다.
	// 다른 창으로 전환하면 풀고, 게임 창을 다시 클릭하면 다시 잡는다.
	bool UpdateMouseCapture(bool bClickPressed);
	void ReleaseMouseCapture();
	bool ShouldShowMouseCursor() const;
	bool bMouseCaptured = false;
	bool bCursorHidden = false;
	bool bPendingMouseCapture = true;   // 시작하면 바로 잡는다 (UE bCaptureMouseOnLaunch)
	int32 CaptureCenterX = 0;
	int32 CaptureCenterY = 0;
	// 게임 뷰포트를 다시 그린다. UE의 UGameEngine::RedrawViewports에 해당한다.
	void RedrawViewports(FGameViewportClient& GameViewport);

	// GetConfig(클래스 기본 객체에서 const로 불린다)와 Init이 각각 읽는다.
	mutable FGameSettings Settings;

	// 게임 창 전체를 덮는 뷰포트. 그릴 대상(텍스처)과 크기를 갖고, 그리는 일은 게임 뷰포트 클라이언트에게 맡긴다.
	// UE의 UGameEngine::SceneViewport와 같은 자리다. UE의 타입은 FViewport를 상속한 FSceneViewport다.
	TUniquePtr<FViewport> SceneViewport;
};