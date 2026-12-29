#include "UI/WowCurtain.h"

#include "Rendering/DrawElements.h"

using namespace WowUi;

FText SWowCurtain::Tip()
{
	// (Only what is true of the game as it stands: no cars, bags or spy planes yet.)
	static const TCHAR* Tips[] = {TEXT("tip.lean"), TEXT("tip.cover"), TEXT("tip.flash"), TEXT("tip.cook"), TEXT("tip.bandage"), TEXT("tip.draw"), TEXT("tip.head"),
		TEXT("tip.prone"), TEXT("tip.armour"), TEXT("tip.houses"), TEXT("tip.zone")};
	return Str(Tips[FMath::RandHelper(UE_ARRAY_COUNT(Tips))]);
}

void SWowCurtain::Construct(const FArguments& Args)
{
	Picture = Args._Picture;
	Icon = Args._Icon;
	Title.Set(Args._Title);
	Under.Set(Args._Under);
	TipHead.Set(Str(TEXT("ui.tip")));
	Loading.Set(Str(TEXT("range.loading")));
	Seen = Args._bAtOnce ? 1.f : 0.f;
	// The advice in lines of a readable length (this widget paints its own words).
	TArray<FString> Said;
	Tip().ToString().ParseIntoArray(Said, TEXT(" "));
	FString Line;
	const auto Close = [this, &Line]() {
		if (!Line.IsEmpty())
		{
			TipLines.Emplace_GetRef(17.f).Set(FText::AsCultureInvariant(Line));
			Line.Reset();
		}
	};
	for (const FString& Word : Said)
	{
		if (Line.Len() + Word.Len() > 74)
		{
			Close();
		}
		Line += (Line.IsEmpty() ? TEXT("") : TEXT(" ")) + Word;
	}
	Close();
	SetCanTick(true);
	ForceVolatile(true);
	SetVisibility(EVisibility::Visible);  // (nothing under it is pressed)
}

void SWowCurtain::Tick(const FGeometry&, const double Now, const float Dt)
{
	// (A frame that took the whole load is one step like any other.)
	const float Step = FMath::Min(Dt, 0.05f);
	Clock += Step;
	Seen = FMath::Clamp(Seen + (bLifting ? -Step / 0.45f : Step / 0.18f), 0.f, 1.f);
	At = Ease(At, To, Step, 0.35f);
}

int32 SWowCurtain::OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle&, bool) const
{
	const FWowPen Pen(Geo, Out, Layer, Smooth(Seen));
	const FVector2f Whole = Pen.Size;
	Pen.Box({0.f, 0.f}, Whole, Colour::Ink, nullptr, 0);
	// The picture, filling the screen and drawing slowly nearer (16 by 9 as it was painted).
	constexpr float Its = 1024.f / 572.f;
	const float Zoom = 1.04f + 0.05f * FMath::Min(1.f, static_cast<float>(Clock) / 14.f);
	const float Want = Whole.X / FMath::Max(1.f, Whole.Y);
	FVector2f Half(0.5f, 0.5f);
	(Want > Its ? Half.Y : Half.X) *= Want > Its ? Its / Want : Want / Its;
	Half /= Zoom;
	Pen.Part(PictureOf(Picture), {0.f, 0.f}, Whole, FBox2f(FVector2f(0.5f, 0.5f) - Half, FVector2f(0.5f, 0.5f) + Half), FLinearColor(0.9f, 0.9f, 0.9f), 1);
	Pen.Box({0.f, 0.f}, Whole, FLinearColor(0.f, 0.f, 0.f, 0.5f), PictureOf("vignette"), 2);
	Pen.Part(PictureOf("shade_up"), {0.f, Whole.Y * 0.35f}, {Whole.X, Whole.Y * 0.65f}, FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)), Rgb(0x050807, 0.97f), 2);

	const float Edge = FMath::Max(64.f, Whole.X * 0.05f);
	const float Foot = Whole.Y - 72.f;
	// The bar: a brass line filling from the side reading starts at, a star at its head.
	const float Long = Whole.X - Edge * 2.f;
	Pen.Box({Edge, Foot}, {Long, 3.f}, Fade(Colour::Sand, 0.18f), nullptr, 3);
	const float Done = Long * FMath::Clamp(At, 0.f, 1.f);
	Pen.Box(Pen.Side(Edge, Foot, Done), {Done, 3.f}, Colour::Brass, nullptr, 3);
	Pen.Turned(Pen.Side(Edge + Done, Foot + 1.5f), {20.f, 20.f}, static_cast<float>(Clock) * 40.f, Colour::Bright, PictureOf("star8"), 4);
	Pen.Text(Loading, Pen.Side(Edge, Foot + 28.f), Colour::Dim, {Pen.Lead(), 0.5f}, 4);
	Share.Set(Percent(FMath::Clamp(At, 0.f, 1.f)));
	Pen.Text(Share, Pen.Side(Whole.X - Edge, Foot + 28.f), Colour::Dim, {1.f - Pen.Lead(), 0.5f}, 4);

	// The place and what is played there.
	const float Top = Foot - 250.f;
	Pen.Text(Title, Pen.Side(Edge, Top), FLinearColor::White, {Pen.Lead(), 0.5f}, 4);
	float X = Edge;
	if (!Icon.IsNone())
	{
		Pen.Icon(Icon, Pen.Side(X + 17.f, Top + 62.f), 34.f, Colour::Bright, 4, true);
		X += 50.f;
	}
	Pen.Text(Under, Pen.Side(X, Top + 62.f), Colour::Bright, {Pen.Lead(), 0.5f}, 4);
	Pen.Box(Pen.Side(Edge, Top + 98.f, 96.f), {96.f, 12.f}, Fade(Colour::Brass, 0.8f), PictureOf("band_najdi"), 4);
	Pen.Text(TipHead, Pen.Side(Edge, Top + 134.f), Colour::Brass, {Pen.Lead(), 0.5f}, 4);
	for (int32 I = 0; I < TipLines.Num(); ++I)
	{
		Pen.Text(TipLines[I], Pen.Side(Edge, Top + 164.f + I * 30.f), Colour::Sand, {Pen.Lead(), 0.5f}, 4);
	}
	return Layer + 5;
}
