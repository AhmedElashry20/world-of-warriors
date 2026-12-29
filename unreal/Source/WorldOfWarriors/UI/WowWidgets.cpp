#include "UI/WowWidgets.h"

#include "Framework/Application/SlateApplication.h"
#include "Rendering/DrawElements.h"
#include "Styling/CoreStyle.h"
#include "Styling/SlateTypes.h"
#include "UI/WowUiSubsystem.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

using namespace WowUi;

namespace
{
	FLinearColor Mix(const FLinearColor& A, const FLinearColor& B, float T)
	{
		return FMath::Lerp(A, B, FMath::Clamp(T, 0.f, 1.f));
	}

	// The part of a picture `Aspect` wide that fills `Extent`, a little of it when `Zoom` is over 1.
	FBox2f Filling(FVector2f Extent, float Aspect, float Zoom)
	{
		const float Want = Extent.X / FMath::Max(1.f, Extent.Y);
		FVector2f Half(0.5f, 0.5f);
		(Want > Aspect ? Half.Y : Half.X) *= Want > Aspect ? Aspect / Want : Want / Aspect;
		Half /= Zoom;
		return FBox2f(FVector2f(0.5f, 0.5f) - Half, FVector2f(0.5f, 0.5f) + Half);
	}

	void PictureIn(const FWowPen& Pen, FName Name, FVector2f At, FVector2f Extent, float Aspect, float Zoom, const FLinearColor& Tint, float Radius, int32 Up)
	{
		const FSlateBrush* B = PictureOf(Name);
		if (B->ImageSize.X <= 0.f || !HasPicture(Name))
		{
			Pen.Box(At, Extent, Fade(Colour::Raised, Tint.A), Round(Radius), Up);
			return;
		}
		FSlateBrush Cut = *B;
		if (Radius > 0.f)
		{
			Cut.DrawAs = ESlateBrushDrawType::RoundedBox;
			Cut.OutlineSettings = FSlateBrushOutlineSettings(FVector4(Radius, Radius, Radius, Radius), FLinearColor::Transparent, 0.f);
			Cut.OutlineSettings.RoundingType = ESlateBrushRoundingType::FixedRadius;
		}
		Pen.Part(&Cut, At, Extent, Filling(Extent, Aspect > 0.f ? Aspect : B->ImageSize.X / FMath::Max(1.f, B->ImageSize.Y), Zoom), Tint, Up);
	}

	// A shade whole at the side reading starts at, gone at the other.
	void ShadeFromStart(const FWowPen& Pen, FVector2f At, FVector2f Extent, const FLinearColor& C, int32 Up)
	{
		Pen.Part(PictureOf("shade_side"), At, Extent, Pen.bRtl ? FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)) : FBox2f(FVector2f(1.f, 0.f), FVector2f(0.f, 1.f)), C, Up);
	}
}

TSharedRef<STextBlock> WowUi::Words(TAttribute<FText> Text, float Size, bool bBold, FLinearColor Tint, bool bWrap)
{
	return SNew(STextBlock).Font(Font(Size * 0.75f, bBold)).ColorAndOpacity(Tint).AutoWrapText(bWrap).Text(MoveTemp(Text)).LineHeightPercentage(bWrap ? 1.1f : 1.f);
}

void WowUi::FollowLanguage(const TSharedRef<SWidget>& Root)
{
	Root->SetFlowDirectionPreference(EFlowDirectionPreference::Culture);
}

// ---------------------------------------------------------------- SWowItem

void SWowItem::Tick(const FGeometry&, const double, const float Dt)
{
	const bool bChosen = IsChosen && IsChosen();
	if (bFirstTick)
	{
		bFirstTick = false;
		On = bChosen ? 1.f : 0.f;
	}
	Lit = Ease(Lit, (bTakesKeys ? HasAnyUserFocus().IsSet() : IsHovered() && IsActive()) ? 1.f : 0.f, Dt, 0.14f);
	Held = Ease(Held, bDown ? 1.f : 0.f, Dt, 0.07f);
	On = Ease(On, bChosen ? 1.f : 0.f, Dt, 0.16f);
	if (Lit > 0.f || Held > 0.f || On > 0.f)
	{
		Invalidate(EInvalidateWidgetReason::Paint);
	}
}

FReply SWowItem::OnMouseMove(const FGeometry&, const FPointerEvent& Event)
{
	// (Only a hand that moves the mouse chooses: a list scrolling under a mouse at rest does not. And the
	// words being typed keep the keyboard.)
	if (bTakesKeys && !HasAnyUserFocus().IsSet() && !Event.GetCursorDelta().IsNearlyZero() && IsActive())
	{
		const TSharedPtr<SWidget> Now = FSlateApplication::Get().GetKeyboardFocusedWidget();
		if (!Now || Now->GetType() != FName("SEditableText"))
		{
			FSlateApplication::Get().SetAllUserFocus(AsShared(), EFocusCause::Mouse);
		}
	}
	return FReply::Unhandled();
}

void SWowItem::OnMouseLeave(const FPointerEvent& Event)
{
	SLeafWidget::OnMouseLeave(Event);
	bDown = false;
}

FReply SWowItem::OnMouseButtonDown(const FGeometry&, const FPointerEvent& Event)
{
	if (Event.GetEffectingButton() != EKeys::LeftMouseButton && !Event.IsTouchEvent())
	{
		return FReply::Unhandled();
	}
	bDown = true;
	const FReply Mine = FReply::Handled().CaptureMouse(AsShared());
	return bTakesKeys ? FReply(Mine).SetUserFocus(AsShared(), EFocusCause::Mouse) : Mine;
}

FReply SWowItem::OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& Event)
{
	if (!bDown)
	{
		return FReply::Unhandled();
	}
	bDown = false;
	if (Geo.IsUnderLocation(Event.GetScreenSpacePosition()) && IsActive())
	{
		Pressed(FVector2f(Geo.AbsoluteToLocal(Event.GetScreenSpacePosition())));
	}
	return FReply::Handled().ReleaseMouseCapture();
}

FReply SWowItem::OnTouchEnded(const FGeometry& Geo, const FPointerEvent& Event)
{
	return OnMouseButtonUp(Geo, Event);
}

FReply SWowItem::OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event)
{
	if (FSlateApplication::Get().GetNavigationActionFromKey(Event) == EUINavigationAction::Accept && IsActive())
	{
		if (!Event.IsRepeat())
		{
			Held = 1.f;
			Pressed({});
		}
		return FReply::Handled();
	}
	return SLeafWidget::OnKeyDown(Geo, Event);  // the arrows
}

FReply SWowItem::OnFocusReceived(const FGeometry&, const FFocusEvent& Event)
{
	if (Event.GetCause() != EFocusCause::SetDirectly)
	{
		UWowUiSubsystem::Play("click", 0.3f, 1.45f);
	}
	if (OnLit)
	{
		OnLit();
	}
	return FReply::Handled();
}

void SWowItem::OnFocusLost(const FFocusEvent& Event)
{
	SLeafWidget::OnFocusLost(Event);
}

FNavigationReply SWowItem::OnNavigation(const FGeometry& Geo, const FNavigationEvent& Event)
{
	const EUINavigation Way = Event.GetNavigationType();
	if ((Way == EUINavigation::Left || Way == EUINavigation::Right) && IsActive() && Stepped(Way == EUINavigation::Left ? -1 : 1))
	{
		return FNavigationReply::Stop();
	}
	return SLeafWidget::OnNavigation(Geo, Event);
}

void SWowItem::Pressed(TOptional<FVector2f>)
{
	UWowUiSubsystem::Play(PressSound);
	if (OnPress)
	{
		OnPress();
	}
}

int32 SWowItem::OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool bParentEnabled) const
{
	Draw(FWowPen(Geo, Out, Layer, Style.GetColorAndOpacityTint().A * (ShouldBeEnabled(bParentEnabled) ? 1.f : 0.4f)));
	return Layer + 6;
}

// ---------------------------------------------------------------- SWowEntry

void SWowEntry::Construct(const FArguments& Args)
{
	Icon = Args._Icon;
	Label.Set(Args._Text);
	OnPress = Args._OnPress;
	Wide = 480.f;
	Tall = 68.f;
	SetCanTick(true);
}

void SWowEntry::Draw(const FWowPen& Pen) const
{
	const float H = Pen.Size.Y;
	ShadeFromStart(Pen, {0.f, 2.f}, {Pen.Size.X, H - 4.f}, Fade(Colour::Brass, 0.34f * Lit), 0);
	const float Bar = (H - 4.f) * Smooth(Lit);
	Pen.Box(Pen.Side(0.f, (H - Bar) * 0.5f, 5.f), {5.f, Bar}, Colour::Bright, nullptr, 1);
	const float Shift = 10.f * Smooth(Lit) - 3.f * Held;
	Pen.Icon(Icon, Pen.Side(46.f + Shift, H * 0.5f), 34.f, Mix(Colour::Dim, Colour::Bright, Lit), 1, true);
	Pen.Text(Label, Pen.Side(86.f + Shift, H * 0.5f), Mix(Colour::Sand, FLinearColor::White, Lit), {Pen.Lead(), 0.5f});
}

// ---------------------------------------------------------------- SWowButton

void SWowButton::Construct(const FArguments& Args)
{
	Look = Args._Look;
	Icon = Args._Icon;
	Text = Args._Text;
	Label = FWowLabel(Args._TextSize * 0.75f, true);
	OnPress = Args._OnPress;
	Wide = Args._Width;
	Tall = Args._Height;
	PressSound = Look == ELook::Main ? FName("confirm") : FName("click");
	SetCanTick(true);
}

void SWowButton::Draw(const FWowPen& Pen) const
{
	const float In = 1.5f * Held;
	const FVector2f At(In, In), Extent = Pen.Size - FVector2f(In, In) * 2.f;
	constexpr float Radius = 7.f;
	FLinearColor Ground = Fade(Mix(Colour::Raised, Rgb(0x2C3C35), Lit), 0.92f);
	FLinearColor Ink = Mix(Colour::Sand, FLinearColor::White, Lit);
	if (Look == ELook::Main)
	{
		Ground = Mix(Colour::Brass, Colour::Bright, Lit);
		Ink = Rgb(0x17120A);
		Pen.Box(At - FVector2f(18.f, 18.f), Extent + FVector2f(36.f, 36.f), Fade(Colour::Bright, 0.32f * Lit), PictureOf("glow"), 0);
	}
	else if (Look == ELook::Danger)
	{
		Ground = Mix(Fade(Colour::Raised, 0.92f), Rgb(0xB24336, 0.96f), Lit);
	}
	Pen.Box(At, Extent, Ground, Round(Radius), 1);
	if (Look != ELook::Main)
	{
		Pen.Box(At, Extent, FLinearColor(1.f, 1.f, 1.f, 0.35f + 0.65f * Lit), Frame(Radius, 1.5f, Lit > 0.5f && Look == ELook::Plain ? Colour::Bright : Colour::Edge), 2);
	}
	Label.Set(Text.Get());
	const FVector2f Said = Label.Measure(Pen.Geo.Scale);
	const float IconSide = Icon.IsNone() ? 0.f : FMath::Min(Extent.Y * 0.5f, 34.f);
	const float Gap = Icon.IsNone() ? 0.f : 14.f;
	const float From = (Pen.Size.X - (Said.X + IconSide + Gap)) * 0.5f;
	if (!Icon.IsNone())
	{
		Pen.Icon(Icon, Pen.Side(From + IconSide * 0.5f, Pen.Size.Y * 0.5f), IconSide, Look == ELook::Main ? Ink : Mix(Colour::Dim, Colour::Bright, Lit), 3);
	}
	Pen.Text(Label, Pen.Side(From + IconSide + Gap, Pen.Size.Y * 0.5f), Ink, {Pen.Lead(), 0.5f}, 3, Look != ELook::Main);
}

// ---------------------------------------------------------------- SWowTile

void SWowTile::Construct(const FArguments& Args)
{
	Picture = Args._Picture;
	Icon = Args._Icon;
	Label.Set(Args._Text);
	Note.Set(Args._Note);
	Caption.Set(Args._Caption);
	OnPress = Args._OnPress;
	IsChosen = Args._IsChosen;
	Wide = Args._Width;
	Tall = Args._Height;
	Aspect = Args._Aspect;
	SetCanTick(true);
}

void SWowTile::Draw(const FWowPen& Pen) const
{
	constexpr float Radius = 8.f;
	const FVector2f Whole = Pen.Size;
	Pen.Box({-14.f, -8.f}, Whole + FVector2f(28.f, 28.f), FLinearColor(0.f, 0.f, 0.f, 0.55f), PictureOf("shadow"), 0);
	const float Seen = FMath::Max3(0.5f, 0.78f * Lit, On);
	PictureIn(Pen, Picture, {0.f, 0.f}, Whole, Aspect, 1.f + 0.05f * Smooth(Lit), FLinearColor(Seen, Seen, Seen, 1.f), Radius, 1);
	// The words' ground: dark at the foot.
	Pen.Part(PictureOf("shade_up"), {0.f, Whole.Y * 0.3f}, {Whole.X, Whole.Y * 0.7f}, FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)), Rgb(0x050807, 0.94f), 2);
	const bool bNote = !Note.IsEmpty();
	const float Foot = Whole.Y - 20.f, Named = Foot - (bNote ? 40.f : 16.f);
	// Its sign stands beside the name, or over it where the tile is too narrow for both.
	const bool bNarrow = !Icon.IsNone() && Whole.X < 290.f;
	const FLinearColor Warm = Mix(Colour::Sand, Colour::Bright, FMath::Max(Lit, On));
	if (!Icon.IsNone())
	{
		Pen.Icon(Icon, bNarrow ? Pen.Side(40.f, Named - 50.f) : Pen.Side(38.f, Named), bNarrow ? 46.f : 40.f, Warm, 3, true);
	}
	const float TextFrom = Icon.IsNone() || bNarrow ? 20.f : 70.f;
	// (Words longer than the tile are set smaller: they never leave it.)
	Label.Fit(Pen.Geo.Scale, Whole.X - TextFrom - 16.f, 26.f);
	Pen.Text(Label, Pen.Side(TextFrom, Named), Mix(Colour::Sand, FLinearColor::White, FMath::Max(Lit, On)), {Pen.Lead(), 0.5f}, 3);
	if (bNote)
	{
		Note.Fit(Pen.Geo.Scale, Whole.X - 36.f, 17.f);
		Pen.Text(Note, Pen.Side(20.f, Foot), Colour::Dim, {Pen.Lead(), 0.75f}, 3);
	}
	if (!Caption.IsEmpty())
	{
		Pen.Part(PictureOf("shade_up"), {0.f, 0.f}, {Whole.X, FMath::Min(96.f, Whole.Y * 0.4f)}, FBox2f(FVector2f(0.f, 1.f), FVector2f(1.f, 0.f)), Rgb(0x050807, 0.9f), 2);
		Caption.Fit(Pen.Geo.Scale, Whole.X - 90.f, 17.f);
		Pen.Text(Caption, Pen.Side(20.f, 28.f), Colour::Bright, {Pen.Lead(), 0.5f}, 3);
	}
	Pen.Box({0.f, 0.f}, Whole, FLinearColor(1.f, 1.f, 1.f, 0.6f), Frame(Radius, 1.f, Colour::Edge), 4);
	if (On > 0.01f || Lit > 0.01f)
	{
		Pen.Box({0.f, 0.f}, Whole, FLinearColor(1.f, 1.f, 1.f, FMath::Max(On, Lit * 0.8f)), Frame(Radius, On > 0.5f ? 3.f : 2.f, On > 0.5f ? Colour::Brass : Colour::Sand), 4);
	}
	if (On > 0.01f)
	{
		const FVector2f Mark = Pen.Side(Whole.X - 30.f, 30.f);
		Pen.Icon("star8", Mark, 40.f * Smooth(On), Fade(Colour::Brass, On), 4, true);
		Pen.Icon("ui_check", Mark, 22.f * Smooth(On), Fade(Rgb(0x17120A), On), 5);
	}
}

// ---------------------------------------------------------------- SWowChip

void SWowChip::Construct(const FArguments& Args)
{
	Icon = Args._Icon;
	bTab = Args._bTab;
	Label = FWowLabel(bTab ? 17.f : 13.5f, true);
	Label.Set(Args._Text);
	OnPress = Args._OnPress;
	IsChosen = Args._IsChosen;
	Wide = Args._Width;
	Tall = Args._Height;
	SetCanTick(true);
}

void SWowChip::Draw(const FWowPen& Pen) const
{
	const FVector2f Whole = Pen.Size;
	const float Warm = FMath::Max(Lit, On);
	const FLinearColor Ink = Mix(Colour::Dim, On > 0.5f ? Colour::Bright : FLinearColor::White, Warm);
	if (bTab)
	{
		Pen.Part(PictureOf("shade_up"), {0.f, 0.f}, {Whole.X, Whole.Y - 3.f}, FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)), Fade(Colour::Brass, 0.20f * On + 0.14f * Lit), 0);
		const float Line = Whole.X * Smooth(FMath::Max(On, Lit * 0.4f));
		Pen.Box({(Whole.X - Line) * 0.5f, Whole.Y - 3.f}, {Line, 3.f}, Mix(Colour::Dim, Colour::Brass, On), nullptr, 1);
		const FVector2f Said = Label.Measure(Pen.Geo.Scale);
		const float Side = Icon.IsNone() ? 0.f : 28.f, Gap = Icon.IsNone() ? 0.f : 12.f;
		const float From = (Whole.X - Said.X - Side - Gap) * 0.5f;
		if (!Icon.IsNone())
		{
			Pen.Icon(Icon, Pen.Side(From + Side * 0.5f, Whole.Y * 0.48f), Side, Ink, 1);
		}
		Pen.Text(Label, Pen.Side(From + Side + Gap, Whole.Y * 0.48f), Ink, {Pen.Lead(), 0.5f});
		return;
	}
	Pen.Box({0.f, 0.f}, Whole, Mix(Fade(Colour::Raised, 0.8f), Rgb(0x3A3220, 0.96f), On), Round(7.f), 0);
	Pen.Box({0.f, 0.f}, Whole, FLinearColor(1.f, 1.f, 1.f, 0.4f + 0.6f * Warm), Frame(7.f, On > 0.5f ? 2.f : 1.25f, On > 0.5f ? Colour::Brass : Lit > 0.5f ? Colour::Sand : Colour::Edge), 1);
	if (Icon.IsNone())
	{
		Pen.Text(Label, Whole * 0.5f, Ink, {0.5f, 0.5f}, 2);
		return;
	}
	Pen.Icon(Icon, {Whole.X * 0.5f, Whole.Y * 0.37f}, Whole.Y * 0.44f, Ink, 2);
	Pen.Text(Label, {Whole.X * 0.5f, Whole.Y * 0.79f}, Ink, {0.5f, 0.5f}, 2);
}

// ---------------------------------------------------------------- The rows

void SWowRow::Set(const FText& InName, const FText& InHint)
{
	Name = InName;
	Hint = InHint;
	Label = FWowLabel(16.5f);
	Label.Set(Name);
	Wide = 900.f;
	Tall = 58.f;
	PressSound = "toggle";
	SetCanTick(true);
}

void SWowRow::Draw(const FWowPen& Pen) const
{
	const FVector2f Whole = Pen.Size;
	Pen.Box({0.f, 0.f}, Whole, Mix(Fade(Colour::Raised, 0.42f), Fade(Rgb(0x2B3A33), 0.94f), Lit), Round(6.f), 0);
	if (Lit > 0.01f)
	{
		const float Bar = (Whole.Y - 16.f) * Smooth(Lit);
		Pen.Box(Pen.Side(0.f, (Whole.Y - Bar) * 0.5f, 4.f), {4.f, Bar}, Colour::Bright, nullptr, 1);
	}
	Pen.Text(Label, Pen.Side(24.f, Whole.Y * 0.5f), Mix(Rgb(0xDCD2BE), FLinearColor::White, Lit), {Pen.Lead(), 0.5f}, 1, false);
	Value(Pen, Pen.Side(Whole.X - ValueWide - 12.f, 0.f, ValueWide).X, ValueWide);
}

void SWowRow::Arrow(const FWowPen& Pen, float X, bool bRightward, bool bCan) const
{
	Pen.Icon(bRightward ? "ui_next" : "ui_prev", {X + ArrowWide * 0.5f, Pen.Size.Y * 0.5f}, 20.f, Fade(Mix(Colour::Dim, Colour::Bright, Lit), bCan ? 1.f : 0.25f), 2);
}

void SWowChoiceRow::Construct(const FArguments& Args)
{
	Set(Args._Name, Args._Hint);
	Count = Args._Count;
	NameOf = Args._NameOf;
	TintOf = Args._TintOf;
	Get = Args._Get;
	SetTo = Args._Set;
	bLoops = Args._bLoops;
	Shown = FWowLabel(15.f, true);
}

void SWowChoiceRow::Value(const FWowPen& Pen, float X, float W) const
{
	const int32 N = Count(), Now = Get();
	const bool bRtl = Pen.bRtl;
	// The arrows point where the values go: on is towards where reading goes.
	Arrow(Pen, X, false, bLoops || (bRtl ? Now < N - 1 : Now > 0));
	Arrow(Pen, X + W - ArrowWide, true, bLoops || (bRtl ? Now > 0 : Now < N - 1));
	Pen.Box({X + ArrowWide, 8.f}, {W - ArrowWide * 2.f, Pen.Size.Y - 16.f}, Rgb(0x070B0A, 0.55f), Round(5.f), 1);
	const float Mid = X + W * 0.5f;
	Shown.Set(NameOf(Now));
	if (TintOf && Now >= 0)
	{
		Pen.Box({Mid - 46.f, Pen.Size.Y * 0.5f - 9.f}, {92.f, 18.f}, TintOf(Now), Round(9.f), 2);
	}
	else
	{
		Pen.Text(Shown, {Mid, Pen.Size.Y * 0.5f - (N > 1 && N <= 8 ? 4.f : 0.f)}, Mix(Colour::Sand, Colour::Bright, Lit), {0.5f, 0.5f}, 2, false);
	}
	// How many there are and which this is.
	if (N > 1 && N <= 8)
	{
		const float Each = 16.f, From = Mid - Each * N * 0.5f;
		for (int32 I = 0; I < N; ++I)
		{
			const int32 At = bRtl ? N - 1 - I : I;
			Pen.Box({From + Each * I + 1.5f, Pen.Size.Y - 13.5f}, {Each - 3.f, 2.5f}, At == Now ? Colour::Brass : Fade(Colour::Dim, 0.28f), nullptr, 2);
		}
	}
}

void SWowChoiceRow::Pressed(TOptional<FVector2f> Local)
{
	// A click on the start half goes back, anywhere else goes on; the accept key goes on and round.
	const bool bRtl = IsRtl();
	const float W = static_cast<float>(GetTickSpaceGeometry().GetLocalSize().X);
	const float From = bRtl ? 12.f : W - ValueWide - 12.f;
	if (Local && Local->X >= From && Local->X < From + ValueWide)
	{
		const bool bLeft = Local->X < From + ValueWide * 0.4f;
		Stepped(bLeft ? -1 : 1);
		return;
	}
	const int32 N = Count();
	if (N > 0)
	{
		UWowUiSubsystem::Play(PressSound);
		SetTo((Get() + 1) % N);
	}
}

bool SWowChoiceRow::Stepped(int32 Way)
{
	const int32 N = Count(), Now = Get();
	int32 To = Now + (IsRtl() ? -Way : Way);
	To = bLoops && N > 0 ? (To + N) % N : FMath::Clamp(To, 0, N - 1);
	if (N > 0 && To != Now)
	{
		UWowUiSubsystem::Play(PressSound);
		SetTo(To);
	}
	return true;
}

void SWowSwitchRow::Construct(const FArguments& Args)
{
	Set(Args._Name, Args._Hint);
	Get = Args._Get;
	SetTo = Args._Set;
	Shown = FWowLabel(14.f);
	Knob = Get() ? 1.f : 0.f;
}

void SWowSwitchRow::Tick(const FGeometry& Geo, const double Now, const float Dt)
{
	SWowRow::Tick(Geo, Now, Dt);
	const float To = Get() ? 1.f : 0.f;
	if (Knob != To)
	{
		Knob = Ease(Knob, To, Dt, 0.12f);
		Invalidate(EInvalidateWidgetReason::Paint);
	}
}

void SWowSwitchRow::Value(const FWowPen& Pen, float X, float W) const
{
	constexpr float Track = 62.f, High = 30.f;
	const float Mid = Pen.Size.Y * 0.5f, From = X + (W - Track) * 0.5f;
	Pen.Box({From, Mid - High * 0.5f}, {Track, High}, Mix(Rgb(0x070B0A, 0.75f), Colour::Green, Knob), Round(High * 0.5f), 1);
	Pen.Box({From, Mid - High * 0.5f}, {Track, High}, FLinearColor(1.f, 1.f, 1.f, 0.9f), Frame(High * 0.5f, 1.5f, Lit > 0.5f ? Colour::Bright : Colour::Edge), 2);
	const float Travel = Track - High;
	const float Off = Travel * Smooth(Knob);
	Pen.Box({From + (Pen.bRtl ? Travel - Off : Off) + 4.f, Mid - High * 0.5f + 4.f}, {High - 8.f, High - 8.f}, Mix(Colour::Dim, Colour::Sand, Knob), Round((High - 8.f) * 0.5f), 3);
	Shown.Set(Str(Knob > 0.5f ? TEXT("ui.on") : TEXT("ui.off")));
	Pen.Text(Shown, {Pen.bRtl ? From - 16.f : From + Track + 16.f, Mid}, Mix(Colour::Faint, Colour::Sand, Knob), {Pen.bRtl ? 1.f : 0.f, 0.5f}, 1, false);
}

void SWowSwitchRow::Pressed(TOptional<FVector2f>)
{
	UWowUiSubsystem::Play(PressSound);
	SetTo(!Get());
}

bool SWowSwitchRow::Stepped(int32 Way)
{
	const bool bTo = (Way > 0) != IsRtl();
	if (bTo != Get())
	{
		Pressed({});
	}
	return true;
}

void SWowSliderRow::Construct(const FArguments& Args)
{
	Set(Args._Name, Args._Hint);
	Min = Args._Min;
	Max = Args._Max;
	Step = Args._Step;
	Get = Args._Get;
	SetTo = Args._Set;
	Said = Args._Shown ? Args._Shown : TFunction<FText(float)>([](float V) { return Percent(V); });
	Shown = FWowLabel(15.f, true);
}

void SWowSliderRow::Value(const FWowPen& Pen, float X, float W) const
{
	const float Mid = Pen.Size.Y * 0.5f;
	const float BarX = Pen.bRtl ? X + NumberWide : X + 12.f, BarW = W - NumberWide - 12.f;
	const float Share = FMath::Clamp((Get() - Min) / FMath::Max(0.0001f, Max - Min), 0.f, 1.f);
	Pen.Box({BarX, Mid - 3.f}, {BarW, 6.f}, Rgb(0x070B0A, 0.8f), Round(3.f), 1);
	const float Full = BarW * Share;
	Pen.Box({Pen.bRtl ? BarX + BarW - Full : BarX, Mid - 3.f}, {Full, 6.f}, Mix(Colour::Brass, Colour::Bright, Lit), Round(3.f), 2);
	const float KnobAt = Pen.bRtl ? BarX + BarW - Full : BarX + Full;
	const float R = 10.f + 2.f * Lit;
	Pen.Box({KnobAt - R, Mid - R}, {R * 2.f, R * 2.f}, Mix(Colour::Sand, FLinearColor::White, Lit), Round(R), 3);
	Pen.Box({KnobAt - 4.f, Mid - 4.f}, {8.f, 8.f}, Mix(Colour::Raised, Colour::Brass, Lit), Round(4.f), 4);
	Shown.Set(Said(Get()));
	Pen.Text(Shown, {Pen.bRtl ? X + NumberWide * 0.45f : X + W - NumberWide * 0.45f, Mid}, Mix(Colour::Sand, Colour::Bright, Lit), {0.5f, 0.5f}, 2, false);
}

void SWowSliderRow::Put(float V)
{
	V = FMath::Clamp(FMath::RoundToFloat((V - Min) / Step) * Step + Min, Min, Max);
	if (!FMath::IsNearlyEqual(V, Get(), Step * 0.1f))
	{
		SetTo(V);
		UWowUiSubsystem::Play("click", 0.22f, 1.7f);
	}
}

bool SWowSliderRow::Stepped(int32 Way)
{
	Put(Get() + Step * (IsRtl() ? -Way : Way));
	return true;
}

void SWowSliderRow::Drag(const FGeometry& Geo, const FPointerEvent& Event)
{
	const bool bRtl = IsRtl();
	const float W = static_cast<float>(Geo.GetLocalSize().X);
	const float X = bRtl ? 12.f : W - ValueWide - 12.f;
	const float BarX = bRtl ? X + NumberWide : X + 12.f, BarW = ValueWide - NumberWide - 12.f;
	const float At = (static_cast<float>(Geo.AbsoluteToLocal(Event.GetScreenSpacePosition()).X) - BarX) / BarW;
	Put(Min + (Max - Min) * FMath::Clamp(bRtl ? 1.f - At : At, 0.f, 1.f));
}

FReply SWowSliderRow::OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& Event)
{
	const FReply Reply = SWowRow::OnMouseButtonDown(Geo, Event);
	if (Reply.IsEventHandled())
	{
		bDragging = true;
		Drag(Geo, Event);
	}
	return Reply;
}

FReply SWowSliderRow::OnMouseMove(const FGeometry& Geo, const FPointerEvent& Event)
{
	if (bDragging && HasMouseCapture())
	{
		Drag(Geo, Event);
		return FReply::Handled();
	}
	return SWowRow::OnMouseMove(Geo, Event);
}

FReply SWowSliderRow::OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& Event)
{
	bDragging = false;
	return SWowRow::OnMouseButtonUp(Geo, Event);
}

void SWowKeyRow::Construct(const FArguments& Args)
{
	Set(Args._Name, Args._Hint);
	Places = Args._Places;
	KeyOf = Args._KeyOf;
	Bind = Args._Bind;
	Preview = "keys";
	Press = FWowLabel(13.5f, true);
	Press.Set(Str(TEXT("ui.keys.press")));
}

void SWowKeyRow::Value(const FWowPen& Pen, float X, float W) const
{
	const float Half = W / FMath::Max(1, Places.Num());
	const float Mid = Pen.Size.Y * 0.5f;
	for (int32 I = 0; I < Places.Num(); ++I)
	{
		const float At = X + (Pen.bRtl ? Places.Num() - 1 - I : I) * Half;
		const bool bMine = I == Picked;
		const FVector2f Extent(Half - 10.f, Pen.Size.Y - 14.f);
		Pen.Box({At + 5.f, 7.f}, Extent, Rgb(0x070B0A, bMine ? 0.45f + 0.3f * Lit : 0.45f), Round(5.f), 1);
		if (bMine && Lit > 0.01f)
		{
			Pen.Box({At + 5.f, 7.f}, Extent, FLinearColor(1.f, 1.f, 1.f, Lit), Frame(5.f, 1.5f, bListening ? Colour::Red : Colour::Brass), 2);
		}
		if (bMine && bListening)
		{
			Pen.Text(Press, {At + Half * 0.5f, Mid}, Fade(Colour::Bright, 0.65f + 0.35f * FMath::Sin(static_cast<float>(FPlatformTime::Seconds() * 6.0))), {0.5f, 0.5f}, 3, false);
			continue;
		}
		const FKey Key = Places[I].Slot.IsEmpty() ? EKeys::Invalid : KeyOf(Places[I].Slot);
		if (!Key.IsValid())
		{
			// Never had one: a dash; the player gave it away: red.
			Pen.Box({At + Half * 0.5f - 9.f, Mid - 1.f}, {18.f, 2.f}, Places[I].Slot.IsEmpty() ? Fade(Colour::Faint, 0.5f) : Colour::Red, nullptr, 3);
			continue;
		}
		constexpr float High = 32.f;
		WowKey::Paint(Pen, Key, {At + (Half - WowKey::Width(Key, High, Pen.Geo.Scale)) * 0.5f, Mid - High * 0.5f}, High, 1.f, 3);
	}
}

void SWowKeyRow::Pressed(TOptional<FVector2f> Local)
{
	if (Local)
	{
		const bool bRtl = IsRtl();
		const float W = static_cast<float>(GetTickSpaceGeometry().GetLocalSize().X);
		const float From = bRtl ? 12.f : W - ValueWide - 12.f;
		const int32 At = FMath::FloorToInt((Local->X - From) / (ValueWide / FMath::Max(1, Places.Num())));
		if (At < 0 || At >= Places.Num())
		{
			return;
		}
		Picked = bRtl ? Places.Num() - 1 - At : At;
	}
	if (Places.IsValidIndex(Picked) && !Places[Picked].Slot.IsEmpty())
	{
		UWowUiSubsystem::Play(PressSound);
		bListening = true;
	}
}

bool SWowKeyRow::Stepped(int32 Way)
{
	const int32 To = FMath::Clamp(Picked + (IsRtl() ? -Way : Way), 0, FMath::Max(0, Places.Num() - 1));
	if (To != Picked)
	{
		Picked = To;
		UWowUiSubsystem::Play("click", 0.3f, 1.45f);
	}
	return true;
}

bool SWowKeyRow::Take(const FKey& Key)
{
	if (!bListening)
	{
		return false;
	}
	if (Key == EKeys::Escape || Key == EKeys::Gamepad_Special_Right)
	{
		bListening = false;
		UWowUiSubsystem::Play("back");
		return true;
	}
	// (A key of the other kind is not for this place: still listening.)
	if (Places.IsValidIndex(Picked) && Key.IsGamepadKey() == Places[Picked].bPad && !Key.IsTouch() && !Key.IsAnalog())
	{
		bListening = false;
		UWowUiSubsystem::Play("confirm");
		Bind(Places[Picked].Slot, Key);
	}
	return true;
}

FReply SWowKeyRow::OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event)
{
	if (Take(Event.GetKey()))
	{
		return FReply::Handled();
	}
	// Taken off its key.
	if ((Event.GetKey() == EKeys::Delete || Event.GetKey() == EKeys::BackSpace || Event.GetKey() == EKeys::Gamepad_FaceButton_Top) && Places.IsValidIndex(Picked)
		&& !Places[Picked].Slot.IsEmpty())
	{
		Bind(Places[Picked].Slot, EKeys::Invalid);
		UWowUiSubsystem::Play("back");
		return FReply::Handled();
	}
	return SWowRow::OnKeyDown(Geo, Event);
}

FReply SWowKeyRow::OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& Event)
{
	return Take(Event.GetEffectingButton()) ? FReply::Handled() : SWowRow::OnMouseButtonDown(Geo, Event);
}

FReply SWowKeyRow::OnMouseWheel(const FGeometry&, const FPointerEvent& Event)
{
	return Take(Event.GetWheelDelta() > 0.f ? EKeys::MouseScrollUp : EKeys::MouseScrollDown) ? FReply::Handled() : FReply::Unhandled();
}

void SWowKeyRow::OnFocusLost(const FFocusEvent& Event)
{
	bListening = false;
	SWowRow::OnFocusLost(Event);
}

// ---------------------------------------------------------------- SWowColumn

void SWowColumn::Construct(const FArguments&)
{
	// A thin brass thumb, no arrows, no track.
	static FScrollBarStyle Bar;
	static bool bMade = false;
	if (!bMade)
	{
		bMade = true;
		FSlateBrush Thumb = *Round(2.f);
		Thumb.TintColor = Fade(Colour::Brass, 0.55f);
		FSlateBrush Over = Thumb;
		Over.TintColor = Colour::Bright;
		const FSlateBrush None = *FCoreStyle::Get().GetBrush("NoBrush");
		Bar.SetNormalThumbImage(Thumb).SetHoveredThumbImage(Over).SetDraggedThumbImage(Over).SetHorizontalBackgroundImage(None).SetVerticalBackgroundImage(None)
			.SetVerticalTopSlotImage(None).SetVerticalBottomSlotImage(None).SetHorizontalTopSlotImage(None).SetHorizontalBottomSlotImage(None).SetThickness(5.f);
	}
	static const FScrollBoxStyle Plain = FScrollBoxStyle().SetBottomShadowBrush(FSlateNoResource()).SetTopShadowBrush(FSlateNoResource());
	ChildSlot
	[
		SAssignNew(Scroll, SScrollBox).Style(&Plain).ScrollBarStyle(&Bar).ScrollBarThickness(FVector2D(5.0, 5.0)).ScrollBarPadding(FMargin(10.f, 0.f, 0.f, 0.f))
			.AnimateWheelScrolling(true).WheelScrollMultiplier(3.f).ScrollBarAlwaysVisible(false)
	];
}

void SWowColumn::Clear()
{
	Scroll->ClearChildren();
	Items.Reset();
}

void SWowColumn::Add(const TSharedRef<SWidget>& Item, bool bCanChoose, float Gap)
{
	Scroll->AddSlot().Padding(0.f, 0.f, 0.f, Gap)[Item];
	if (bCanChoose)
	{
		Items.Add(Item);
	}
}

TSharedPtr<SWidget> SWowColumn::Beside(EUINavigation Way)
{
	int32 At = INDEX_NONE;
	for (int32 I = 0; I < Items.Num(); ++I)
	{
		const TSharedPtr<SWidget> W = Items[I].Pin();
		if (W && W->HasAnyUserFocus().IsSet())
		{
			At = I;
		}
	}
	const int32 To = FMath::Clamp(At + (Way == EUINavigation::Up ? -1 : 1), 0, FMath::Max(0, Items.Num() - 1));
	const TSharedPtr<SWidget> Next = Items.IsValidIndex(To) && To != At ? Items[To].Pin() : nullptr;
	if (Next)
	{
		// (Its heading comes into view with the first one.)
		if (To == 0)
		{
			Scroll->ScrollToStart();
		}
		else
		{
			Scroll->ScrollDescendantIntoView(Next, true, EDescendantScrollDestination::IntoView, 70.f);
		}
	}
	return Next;
}

FNavigationReply SWowColumn::OnNavigation(const FGeometry& Geo, const FNavigationEvent& Event)
{
	const EUINavigation Way = Event.GetNavigationType();
	if (Way == EUINavigation::Up || Way == EUINavigation::Down)
	{
		if (const TSharedPtr<SWidget> Next = Beside(Way))
		{
			return FNavigationReply::Explicit(Next);
		}
		// At its end: up goes to whatever is above (the tabs), down stays.
		return Way == EUINavigation::Down ? FNavigationReply::Stop() : FNavigationReply::Escape();
	}
	return SCompoundWidget::OnNavigation(Geo, Event);
}

// ---------------------------------------------------------------- SWowPanel

void SWowPanel::Construct(const FArguments& Args)
{
	Shade = Args._Shade;
	bPattern = Args._bPattern;
	ChildSlot.Padding(Args._Padding)[Args._Content.Widget];
}

int32 SWowPanel::OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
	bool bParentEnabled) const
{
	const FWowPen Pen(Geo, Out, Layer, Style.GetColorAndOpacityTint().A);
	Pen.Box({-26.f, -18.f}, Pen.Size + FVector2f(52.f, 52.f), FLinearColor(0.f, 0.f, 0.f, 0.5f * Shade), PictureOf("shadow"), 0);
	Pen.Box({0.f, 0.f}, Pen.Size, Fade(Colour::Panel, Shade), Round(10.f), 1);
	if (bPattern)
	{
		Pen.Box({6.f, 6.f}, Pen.Size - FVector2f(12.f, 12.f), Fade(Colour::Brass, 0.055f), PictureOf("pattern_star"), 2);
	}
	Pen.Box({0.f, 0.f}, Pen.Size, FLinearColor(1.f, 1.f, 1.f, 0.55f), Frame(10.f, 1.f, Colour::Edge), 2);
	const float Hair = FMath::Min(Pen.Size.X * 0.5f, 360.f);
	Pen.Part(PictureOf("shade_side"), {(Pen.Size.X * 0.5f) - Hair, 0.f}, {Hair, 2.f}, FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)), Fade(Colour::Brass, 0.9f), 3);
	Pen.Part(PictureOf("shade_side"), {Pen.Size.X * 0.5f, 0.f}, {Hair, 2.f}, FBox2f(FVector2f(1.f, 0.f), FVector2f(0.f, 1.f)), Fade(Colour::Brass, 0.9f), 3);
	return SCompoundWidget::OnPaint(Args, Geo, Culling, Out, Layer + 4, Style, bParentEnabled);
}

// ---------------------------------------------------------------- SWowPicture, SWowDrawing, SWowPrompts

void SWowPicture::Construct(const FArguments& Args)
{
	Picture = Args._Picture;
	Tint = Args._Tint;
	Aspect = Args._Aspect;
	Radius = Args._Radius;
	Extent = Args._Extent;
	bWhole = Args._bWhole;
	SetCanTick(false);
}

int32 SWowPicture::OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool) const
{
	const FWowPen Pen(Geo, Out, Layer, Style.GetColorAndOpacityTint().A);
	const FName Name = Picture.Get();
	if (!bWhole)
	{
		PictureIn(Pen, Name, {0.f, 0.f}, Pen.Size, Aspect, 1.f, Tint.Get(), Radius, 0);
		return Layer;
	}
	const FSlateBrush* B = PictureOf(Name);
	const float Its = Aspect > 0.f ? Aspect : B->ImageSize.X / FMath::Max(1.f, B->ImageSize.Y);
	const FVector2f Fit = Pen.Size.X / FMath::Max(1.f, Pen.Size.Y) > Its ? FVector2f(Pen.Size.Y * Its, Pen.Size.Y) : FVector2f(Pen.Size.X, Pen.Size.X / Its);
	Pen.Box((Pen.Size - Fit) * 0.5f, Fit, Tint.Get(), B);
	return Layer;
}

void SWowDrawing::Construct(const FArguments& Args)
{
	Extent = Args._Extent;
	Draw = Args._Draw;
	SetCanTick(false);
	ForceVolatile(true);
	SetVisibility(EVisibility::HitTestInvisible);
}

int32 SWowDrawing::OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool) const
{
	Draw(FWowPen(Geo, Out, Layer, Style.GetColorAndOpacityTint().A), Args.GetCurrentTime());
	return Layer + 6;
}

int32 SWowPrompts::OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool) const
{
	const FWowPen Pen(Geo, Out, Layer, Style.GetColorAndOpacityTint().A);
	const TArray<FWowPrompt> All = Prompts();
	const bool bPad = UWowUiSubsystem::UsingPad();
	while (Labels.Num() < All.Num())
	{
		Labels.Emplace(14.5f, false);
	}
	float X = 0.f;
	const float High = 30.f, Mid = Pen.Size.Y * 0.5f;
	for (int32 I = 0; I < All.Num(); ++I)
	{
		const FKey& Key = bPad ? All[I].Pad : All[I].Key;
		if (!Key.IsValid())
		{
			continue;
		}
		const float W = WowKey::Width(Key, High, Geo.Scale);
		WowKey::Paint(Pen, Key, Pen.Side(X, Mid - High * 0.5f, W), High);
		Labels[I].Set(All[I].Does);
		Pen.Text(Labels[I], Pen.Side(X + W + 10.f, Mid), Colour::Sand, {Pen.Lead(), 0.5f});
		X += All[I].Does.IsEmpty() ? W + 8.f : W + 10.f + Labels[I].Measure(Geo.Scale).X + 34.f;  // (two keys, one meaning)
	}
	return Layer + 3;
}
