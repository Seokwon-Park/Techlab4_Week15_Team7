#include "EnginePCH.h"
#include "UI/ProgressBar.h"

UProgressBar::UProgressBar()
{
	Offsets = FVector4(0.0f, 0.0f, 300.0f, 24.0f);
}

void UProgressBar::SetPercent(float InPercent)
{
	Percent = FMath::Clamp(InPercent, 0.0f, 1.0f);
}

void UProgressBar::SetTrailPercent(float InPercent)
{
	TrailPercent = FMath::Clamp(InPercent, 0.0f, 1.0f);
}

void UProgressBar::Paint(FUIDrawList& DrawList, float ParentOpacity) const
{
	if (!IsVisible()) return;

	const float Opacity = ParentOpacity * RenderOpacity;

	FLinearColor Background = BackgroundColor;
	Background.A *= Opacity;
	DrawList.AddRect(CachedRect, Background);

	const float Ratio = FMath::Clamp(Percent, 0.0f, 1.0f);
	const float TrailRatio = FMath::Clamp(TrailPercent, 0.0f, 1.0f);
	if (Ratio <= 0.0f && TrailRatio <= 0.0f) return;

	// 여백만큼 안쪽으로 줄인 영역
	const float PadX = FMath::Max(0.0f, BorderPadding.X * CachedScale);
	const float PadY = FMath::Max(0.0f, BorderPadding.Y * CachedScale);
	FUIRect Inner = CachedRect;
	Inner.X += PadX;
	Inner.Y += PadY;
	Inner.W = FMath::Max(0.0f, Inner.W - PadX * 2.0f);
	Inner.H = FMath::Max(0.0f, Inner.H - PadY * 2.0f);

	auto MakeFillRect = [&](float R) -> FUIRect
	{
		FUIRect Fill = Inner;
		switch (BarFillType)
		{
		case EProgressBarFillType::RightToLeft:
			Fill.W = Inner.W * R;
			Fill.X = Inner.X + Inner.W - Fill.W;
			break;
		case EProgressBarFillType::FillFromCenter:
			Fill.W = Inner.W * R;
			Fill.H = Inner.H * R;
			Fill.X = Inner.X + (Inner.W - Fill.W) * 0.5f;
			Fill.Y = Inner.Y + (Inner.H - Fill.H) * 0.5f;
			break;
		case EProgressBarFillType::FillFromCenterHorizontal:
			Fill.W = Inner.W * R;
			Fill.X = Inner.X + (Inner.W - Fill.W) * 0.5f;
			break;
		case EProgressBarFillType::FillFromCenterVertical:
			Fill.H = Inner.H * R;
			Fill.Y = Inner.Y + (Inner.H - Fill.H) * 0.5f;
			break;
		case EProgressBarFillType::TopToBottom:
			Fill.H = Inner.H * R;
			break;
		case EProgressBarFillType::BottomToTop:
			Fill.H = Inner.H * R;
			Fill.Y = Inner.Y + Inner.H - Fill.H;
			break;
		case EProgressBarFillType::LeftToRight:
		default:
			Fill.W = Inner.W * R;
			break;
		}
		return Fill;
	};

	// 칩 데미지 잔상 바 (Percent보다 클 때만 뒤쪽에 그린다)
	if (TrailRatio > Ratio)
	{
		FLinearColor TColor = TrailColor;
		TColor.A *= Opacity;
		DrawList.AddRect(MakeFillRect(TrailRatio), TColor);
	}

	if (Ratio > 0.0f)
	{
		FLinearColor FillColor = FillColorAndOpacity;
		FillColor.A *= Opacity;
		DrawList.AddRect(MakeFillRect(Ratio), FillColor);
	}
}