#include "EnginePCH.h"
#include "GameEngine.h"

#include "Launch/LaunchEngineLoop.h"
#include "Core/CoreGlobals.h"
#include "Core/Window.h"
#include "Core/Stats/LightweightStats.h"
#include "Engine/GameInstance.h"
#include "Engine/GameViewportClient.h"
#include "Input/InputSystem.h"
#include "GameFramework/PlayerController.h"
#include "Render/RenderCommand.h"
#include "Render/Renderer.h"
#include "Render/SceneRenderer.h"
#include "Render/Swapchain.h"
#include "Render/Texture2D.h"
#include "Audio/AudioDevice.h"
namespace
{
	constexpr const char* GameConfigPath = "Config/DefaultGame.ini";
}

FEngineConfig UGameEngine::GetConfig() const
{
	Settings = FGameSettings::Load(GameConfigPath);

	FEngineConfig Desc;
	Desc.Title = Settings.WindowTitle.c_str();   // 이 객체(클래스 기본 객체)가 살아 있는 동안 유효하다.
	Desc.Width = Settings.Width;
	Desc.Height = Settings.Height;
	Desc.bBorderless = Settings.bBorderless;
	Desc.SyncInterval = Settings.bVSync ? 1 : 0;
	// 3D는 게임 뷰포트의 오프스크린 타깃에 그리고 백버퍼로는 복사만 한다.
	Desc.bCreateDepthBuffer = false;
	// Esc는 FGameViewportClient가 받아 종료 요청으로 바꾼다. 나중에 게임 UI가 가로챌 수 있다.
	Desc.bExitOnEscape = false;
	Desc.SplashImage = "Engine/Splash/Splash.png";
	Desc.SkyPanorama = Settings.SkyPanorama.c_str();   // 2-2단계에서 추가한 항목
	return Desc;
}

bool UGameEngine::Init()
{
	if (!Super::Init()) return false;

	// GetConfig는 GEngine이 생기기 전에 클래스 기본 객체에서 불린다. 실제 엔진 객체는 여기서 설정을 읽는다.
	Settings = FGameSettings::Load(GameConfigPath);

	UIRenderer = MakeUnique<FUIRenderer>();
	UIRenderer->Init();

	return true;
}

bool UGameEngine::Start()
{
	if (!OpenStartupMap(Settings.StartupMap))
	{
		const FString Message = "Cannot open startup map:\n" + Settings.StartupMap +
			"\n\nCheck GameDefaultMap in Config/DefaultGame.ini and the Content/Scenes folder.";
		MessageBoxA(GetEngineLoop().GetMainWindow()->GetHandle(), Message.c_str(), "Hitori", MB_OK | MB_ICONERROR);
		return false;
	}

	return true;
}

// 한 프레임의 순서: 맵 전환, 뷰포트 영역, 입력, 월드, 오디오, UI, 렌더.
void UGameEngine::Tick(float DeltaTime)
{
	FWorldContext* Context = GetWorldContextFromType(EWorldType::Game);
	if (!Context) return;

	// 지난 프레임에 요청된 맵 전환을 월드 Tick 전에 처리한다.
	TickWorldTravel(*Context);
	if (!Context->World() || !Context->GameViewport)
		return;
	FGameViewportClient& Viewport = *Context->GameViewport;
	UWorld* World = Context->World();

	HWND WindowHandle = GetEngineLoop().GetMainWindow()->GetHandle();

	RECT ClientRect{};
	POINT ClientOrigin{ 0, 0 };

	if (::GetClientRect(WindowHandle, &ClientRect) &&
		::ClientToScreen(WindowHandle, &ClientOrigin))
	{
		Viewport.SetRect(FRect{
			static_cast<float>(ClientOrigin.x),
			static_cast<float>(ClientOrigin.y),
			static_cast<float>(ClientRect.right - ClientRect.left),
			static_cast<float>(ClientRect.bottom - ClientRect.top)
			});
	}

	DispatchInput(Viewport, DeltaTime);
	if (Viewport.ConsumeExitRequest())
	{
		RequestEngineExit("game viewport");
		return;
	}

	World->Tick(DeltaTime);
	if (FAudioDevice* AudioDevice = GetMainAudioDevice())
	{
		if (APlayerController* PC = World->GetPlayerController())
		{
			FVector Location, Front, Right;
			//PC->GetAudioListenerPosition(Location, Front, Right);
			AudioDevice->SetListener(World, Location, Front, Right);
		}
		AudioDevice->Update(true);
	}
	Viewport.TickUI(DeltaTime);
	RedrawViewports(Viewport);
	FStatRegistry::EndFrame();
}

bool UGameEngine::OpenStartupMap(const FString& MapPath)
{
	if (FWorldContext* Previous = GetWorldContextFromType(EWorldType::Game))
		DestroyWorldContext(Previous->World());

	FWorldContext& Context = CreateNewWorldContext(EWorldType::Game);
	UGameInstance* GameInstance = NewObject<UGameInstance>();
	GameInstance->SetWorldContext(&Context);
	if (!GameInstance->InitializeStandalone(MapPath) || !GameInstance->StartGameInstance())
	{
		DestroyWorldContext(Context);
		return false;
	}
	HTR_LOG(Info, "Game map loaded: {}", MapPath);
	return true;
}

bool UGameEngine::ShouldShowMouseCursor() const
{
	FWorldContext* Context = const_cast<UGameEngine*>(this)->GetWorldContextFromType(EWorldType::Game);
	UWorld* World = Context ? Context->World() : nullptr;
	const APlayerController* Controller = World ? World->GetPlayerController() : nullptr;
	return Controller && Controller->bShowMouseCursor;
}

void UGameEngine::ReleaseMouseCapture()
{
	if (!bMouseCaptured) return;
	bMouseCaptured = false;
	::ClipCursor(nullptr);
	if (bCursorHidden)
	{
		::ShowCursor(TRUE);
		bCursorHidden = false;
	}
}

// 이번 프레임에 캡처를 새로 시작했으면 true (그 클릭과 이동량은 게임에 넘기지 않는다)
bool UGameEngine::UpdateMouseCapture(bool bClickPressed)
{
	HWND Window = GetEngineLoop().GetMainWindow()->GetHandle();
	bool bStartedThisFrame = false;
	if (!bMouseCaptured && (bPendingMouseCapture || bClickPressed))
	{
		bPendingMouseCapture = false;
		bMouseCaptured = true;
		bStartedThisFrame = true;
	}
	if (!bMouseCaptured) return false;

	// 창 이동·크기 변경을 따라가도록 매 프레임 클라이언트 영역에 다시 가둔다
	RECT Client{};
	POINT TopLeft{ 0, 0 };
	if (!::GetClientRect(Window, &Client) || !::ClientToScreen(Window, &TopLeft)) return bStartedThisFrame;
	const RECT Clip{ TopLeft.x, TopLeft.y, TopLeft.x + Client.right, TopLeft.y + Client.bottom };
	::ClipCursor(&Clip);
	CaptureCenterX = (Clip.left + Clip.right) / 2;
	CaptureCenterY = (Clip.top + Clip.bottom) / 2;

	// 커서 모드(타이틀·메뉴 등 컨트롤러가 bShowMouseCursor)는 보이게 두고, 아니면 숨긴다. Lua가 도중에 바꿀 수 있다
	const bool bWantHidden = !ShouldShowMouseCursor();
	if (bWantHidden && !bCursorHidden) { ::ShowCursor(FALSE); bCursorHidden = true; bStartedThisFrame = true; }
	if (!bWantHidden && bCursorHidden) { ::ShowCursor(TRUE); bCursorHidden = false; }
	if (bCursorHidden && bStartedThisFrame) ::SetCursorPos(CaptureCenterX, CaptureCenterY);
	return bStartedThisFrame;
}

void UGameEngine::DispatchInput(FGameViewportClient& Viewport, float DeltaTime)
{
	// 다른 창이 앞에 있으면 눌린 키를 모두 놓은 것으로 처리하고 마우스를 풀어 준다.
	if (::GetForegroundWindow() != GetEngineLoop().GetMainWindow()->GetHandle())
	{
		ReleaseMouseCapture();
		Viewport.LostFocus();
		return;
	}

	const bool bClickPressed =
		FInputSystem::IsMousePressed(EMouseButton::Left) || FInputSystem::IsMousePressed(EMouseButton::Right);
	const bool bCaptureStartedThisFrame = UpdateMouseCapture(bClickPressed);

	// Enhanced Input Context가 어떤 키든 매핑할 수 있도록 키보드 전체를 넘긴다.
	// 마우스 버튼 가상 키(VK_LBUTTON 등)는 아래 마우스 루프가 넘긴다.
	for (int32 Code = 1; Code < 256; ++Code)
	{
		if (FInputSystem::IsMouseVirtualKey(Code)) continue;
		const EKeyCode Key = static_cast<EKeyCode>(Code);
		if (FInputSystem::IsKeyPressed(Key))  Viewport.InputKey(nullptr, Code, true);
		if (FInputSystem::IsKeyReleased(Key)) Viewport.InputKey(nullptr, Code, false);
	}

	Viewport.MouseMove(nullptr, FInputSystem::GetMouseX(), FInputSystem::GetMouseY());

	constexpr EMouseButton MouseButtons[] = { EMouseButton::Left, EMouseButton::Right, EMouseButton::Middle,
		EMouseButton::Side1, EMouseButton::Side2 };
	for (EMouseButton Button : MouseButtons)
	{
		const int32 Key = FInputSystem::MouseButtonToVirtualKey(Button);
		// 캡처를 시작한 클릭(다른 창에서 돌아오며 누른 클릭)은 게임에 넘기지 않는다
		if (FInputSystem::IsMousePressed(Button) && !bCaptureStartedThisFrame)  Viewport.InputKey(nullptr, Key, true);
		if (FInputSystem::IsMouseReleased(Button)) Viewport.InputKey(nullptr, Key, false);
	}

	float MouseX = static_cast<float>(FInputSystem::GetMouseDeltaX());
	float MouseY = static_cast<float>(FInputSystem::GetMouseDeltaY());
	if (bCursorHidden)
	{
		// 숨긴 커서는 매 프레임 중앙으로 되돌린다. 이동량은 "중앙에서 얼마나 움직였나"로 재서 화면 가장자리에서 멈추지 않는다
		POINT Cursor{};
		if (::GetCursorPos(&Cursor))
		{
			MouseX = static_cast<float>(Cursor.x - CaptureCenterX);
			MouseY = static_cast<float>(Cursor.y - CaptureCenterY);
		}
		::SetCursorPos(CaptureCenterX, CaptureCenterY);
	}
	if (bCaptureStartedThisFrame) MouseX = MouseY = 0.0f;
	Viewport.InputAxis(nullptr, 0, EGameInputAxis::MouseX, MouseX, DeltaTime);
	Viewport.InputAxis(nullptr, 0, EGameInputAxis::MouseY, MouseY, DeltaTime);

	// XInput 게임패드 버튼 및 축 전달
	constexpr int32 PadCount = static_cast<int32>(EGamepadButton::Count);
	for (int32 i = 0; i < PadCount; ++i)
	{
		const EGamepadButton Btn = static_cast<EGamepadButton>(i);
		const int32 Code = FInputSystem::GamepadButtonToKeyCode(Btn);
		if (FInputSystem::IsGamepadButtonPressed(Btn))  Viewport.InputKey(nullptr, Code, true);
		if (FInputSystem::IsGamepadButtonReleased(Btn)) Viewport.InputKey(nullptr, Code, false);
	}
	constexpr EGameInputAxis PadAxes[] = {
		EGameInputAxis::GamepadLeftX, EGameInputAxis::GamepadLeftY,
		EGameInputAxis::GamepadRightX, EGameInputAxis::GamepadRightY,
		EGameInputAxis::GamepadLeftTrigger, EGameInputAxis::GamepadRightTrigger
	};
	for (EGameInputAxis Axis : PadAxes)
	{
		const float Val = FInputSystem::GetGamepadAxis(Axis);
		if (Val != 0.0f) Viewport.InputAxis(nullptr, 0, Axis, Val, DeltaTime);
	}
}

// 게임 뷰포트를 다시 그린다. UE의 UGameEngine::RedrawViewports와 같은 자리다.
// 그리는 일은 뷰포트 클라이언트의 Draw가 하고, 여기서는 크기를 맞추고 결과를 백버퍼로 옮긴다.
void UGameEngine::RedrawViewports(FGameViewportClient& GameViewport)
{
	FEngineLoop& Loop = GetEngineLoop();
	const uint32 Width = Loop.GetViewportWidth();
	const uint32 Height = Loop.GetViewportHeight();
	if (!Width || !Height) return;

	// 게임 창의 뷰포트는 처음 그릴 때 만들고, 게임 뷰포트 클라이언트와 서로 연결한다.
	if (!SceneViewport)
		SceneViewport = MakeUnique<FViewport>(&GameViewport);
	SceneViewport->SetViewportClient(&GameViewport);
	GameViewport.Viewport = SceneViewport.get();

	// 크기가 같으면 아무것도 하지 않으므로 매 프레임 불러도 된다. 창 크기 변경도 여기서 따라간다.
	SceneViewport->UpdateViewportRHI(false, Width, Height);

	// 게임 설정 파일에서 읽은 렌더 설정을 뷰포트 클라이언트에 넘긴다.
	GameViewport.EngineShowFlags = Settings.ShowFlags;
	GameViewport.RenderOptions = Settings.RenderOptions;

	// 뷰포트가 자기 클라이언트의 Draw를 부른다.
	SceneViewport->Draw();

	// FXAA를 켜면 SceneColor가 FXAA 결과로 바뀌어 있다. PIE 별도 창과 같은 방식으로 복사한다.
	FTexture2D* Backbuffer = Loop.GetSwapchain()->GetBackbuffer();
	FTexture2D* SceneColor = SceneViewport->GetRenderTargetTexture();
	if (!Backbuffer || !SceneColor ||
		Backbuffer->GetWidth() != SceneColor->GetWidth() || Backbuffer->GetHeight() != SceneColor->GetHeight())
		return;
	FRenderDevice::Get()->GetContext()->CopyResource(Backbuffer->GetRawPtr(), SceneColor->GetRawPtr());
}

// UObject 일괄 삭제와 Device 해제 전에 월드와 GPU 자원을 먼저 정리한다.
void UGameEngine::PreExit()
{
	ReleaseMouseCapture();
	if (FWorldContext* Context = GetWorldContextFromType(EWorldType::Game))
		DestroyWorldContext(Context->World());
	// 뷰포트의 텍스처는 Device보다 먼저 놓아야 한다. 클라이언트는 위에서 월드 컨텍스트와 함께 사라졌다.
	SceneViewport.reset();
	UIRenderer.reset();
}