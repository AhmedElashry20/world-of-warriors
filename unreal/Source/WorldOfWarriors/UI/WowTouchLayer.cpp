#include "UI/WowTouchLayer.h"

#include "HAL/PlatformTime.h"
#include "Player/WowHands.h"

namespace
{
	constexpr float RowWide = 330.f, RowHigh = 58.f, RowGap = 8.f, ListTop = 0.2f;
}

void SWowTouchLayer::Construct(const FArguments& InArgs)
{
	Hands = InArgs._Hands;
	SetCanTick(false);
	ForceVolatile(true);
	SetVisibility(TAttribute<EVisibility>::CreateLambda([this]() { return IsOn() ? EVisibility::Visible : EVisibility::Collapsed; }));
}

bool SWowTouchLayer::IsOn() const
{
	const UWowHands* H = Hands.Get();
	return H && H->OnGlass() && !H->IsCovered();
}

FBox2f SWowTouchLayer::RowAt(int32 Index, float Width) const
{
	// Beside the middle, on the side of the thumb that turns the view.
	const UWowHands* H = Hands.Get();
	const bool bLeft = H && H->Glass().Set.bLeftHanded;
	const float X = bLeft ? Width * 0.42f - RowWide : Width * 0.58f;
	const FVector2f At(X, 720.f * ListTop + Index * (RowHigh + RowGap));
	return FBox2f(At, At + FVector2f(RowWide, RowHigh));
}

int32 SWowTouchLayer::OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle&, bool) const
{
	UWowHands* H = Hands.Get();
	if (!H)
	{
		return Layer;
	}
	Wow::Touch::Pad& Pad = H->Glass();
	const WowGlass::FFrame F = WowGlass::FrameOf(Geo);
	Pad.Resize(F.Width);
	Pad.Fit = Wow::Touch::FitFor(WowGlass::Millimetres(Geo));
	const FWowGlassPen Pen{Geo, Out, Layer, F.From, F.Unit};
	if (!Pad.Is.bOut && Pad.Is.Drop != 1)
	{
		WowGlass::Stick(Pen, Pad);
	}
	const TArray<UWowHands::FNear>& Near = H->Near();
	WowGlass::Buttons(Pen, Pad, FPlatformTime::Seconds(), Near.Num() > 0 ? FName("pickup") : FName("use"));
	// What lies in reach: a tap takes that one.
	Names.SetNum(Near.Num());
	Amounts.SetNum(Near.Num());
	const bool bRtl = WowGlass::IsRtl();
	for (int32 I = 0; I < Near.Num(); ++I)
	{
		const FBox2f R = RowAt(I, F.Width);
		Names[I].Set(Near[I].Name);
		Amounts[I].Set(Near[I].Amount);
		Pen.Box(R.Min, R.GetSize(), WowGlass::Panel.CopyWithNewOpacity(I == 0 ? 0.82f : 0.66f), 10.f);
		Pen.Box(FVector2f(bRtl ? R.Max.X - 5.f : R.Min.X, R.Min.Y + 8.f), FVector2f(5.f, RowHigh - 16.f), I == 0 ? WowGlass::Bright : WowGlass::Dim);
		const float Middle = (R.Min.Y + R.Max.Y) * 0.5f;
		Pen.Text(Names[I], FVector2f(bRtl ? R.Max.X - 20.f : R.Min.X + 20.f, Middle), WowGlass::Sand, FVector2f(bRtl ? 1.f : 0.f, 0.5f));
		Pen.Text(Amounts[I], FVector2f(bRtl ? R.Min.X + 16.f : R.Max.X - 16.f, Middle), WowGlass::Bright, FVector2f(bRtl ? 0.f : 1.f, 0.5f));
	}
	// Out of the plane, and the canopy: said beside its button, for the first time one jumps.
	if (Pad.Is.Drop != 0 && Pad.Shows(Wow::Touch::Btn::Jump))
	{
		const Wow::Touch::Vec At = Pad.Where(Wow::Touch::Btn::Jump);
		Say.Set(WowGlass::Str(Pad.Is.Drop == 1 ? TEXT("touch.drop_jump") : TEXT("touch.drop_chute")));
		const float Side = Pad.Set.bLeftHanded ? 1.f : -1.f;
		Pen.Text(Say, FVector2f(static_cast<float>(At.X + Side * (Pad.Radius(Wow::Touch::Btn::Jump) + 18.0)), static_cast<float>(At.Y)), WowGlass::Sand,
			FVector2f(Side < 0.f ? 1.f : 0.f, 0.5f));
	}
	return Layer + 3;
}

FReply SWowTouchLayer::OnTouchStarted(const FGeometry& Geo, const FPointerEvent& E)
{
	UWowHands* H = Hands.Get();
	if (!H || !IsOn())
	{
		return FReply::Unhandled();
	}
	const WowGlass::FFrame F = WowGlass::FrameOf(Geo);
	const Wow::Touch::Vec At = WowGlass::Into(F, FVector2f(Geo.AbsoluteToLocal(E.GetScreenSpacePosition())));
	H->Glass().Resize(F.Width);
	for (int32 I = 0; I < H->Near().Num(); ++I)
	{
		if (RowAt(I, F.Width).IsInside(FVector2f(static_cast<float>(At.X), static_cast<float>(At.Y))))
		{
			H->TakeThing(I);
			return FReply::Handled();
		}
	}
	H->Glass().Down(static_cast<int>(E.GetPointerIndex()), At, FPlatformTime::Seconds());
	return FReply::Handled().CaptureMouse(SharedThis(this));
}

FReply SWowTouchLayer::OnTouchMoved(const FGeometry& Geo, const FPointerEvent& E)
{
	UWowHands* H = Hands.Get();
	if (!H || !HasMouseCaptureByUser(E.GetUserIndex(), E.GetPointerIndex()))
	{
		return FReply::Unhandled();
	}
	const WowGlass::FFrame F = WowGlass::FrameOf(Geo);
	H->Glass().Move(static_cast<int>(E.GetPointerIndex()), WowGlass::Into(F, FVector2f(Geo.AbsoluteToLocal(E.GetScreenSpacePosition()))), FPlatformTime::Seconds());
	return FReply::Handled();
}

FReply SWowTouchLayer::OnTouchEnded(const FGeometry& Geo, const FPointerEvent& E)
{
	UWowHands* H = Hands.Get();
	if (!H || !HasMouseCaptureByUser(E.GetUserIndex(), E.GetPointerIndex()))
	{
		return FReply::Unhandled();
	}
	const WowGlass::FFrame F = WowGlass::FrameOf(Geo);
	H->Glass().Up(static_cast<int>(E.GetPointerIndex()), WowGlass::Into(F, FVector2f(Geo.AbsoluteToLocal(E.GetScreenSpacePosition()))), FPlatformTime::Seconds());
	return FReply::Handled().ReleaseMouseCapture();
}

void SWowTouchLayer::OnMouseCaptureLost(const FCaptureLostEvent& E)
{
	// (The finger's own end comes here too, after it was let go: nothing is held under it then.)
	if (UWowHands* H = Hands.Get())
	{
		H->Glass().Up(static_cast<int>(E.PointerIndex), {-1000.0, -1000.0}, FPlatformTime::Seconds());
	}
}
