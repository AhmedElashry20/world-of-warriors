#include "UI/WowGlass.h"

#include "Engine/Texture2D.h"
#include "Fonts/FontCache.h"
#include "Framework/Application/SlateApplication.h"
#include "HAL/PlatformApplicationMisc.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Internationalization/StringTableCore.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Rendering/DrawElements.h"
#include "Rendering/SlateRenderer.h"
#include "Styling/CoreStyle.h"

#if __has_include("UI/WowStyle.h")
#include "UI/WowStyle.h"
#endif

namespace
{
#include "UI/WowHandsCells.inl"

	using Wow::Touch::Btn;

	const FSlateBrush* White()
	{
		static const FSlateBrush* B = FCoreStyle::Get().GetBrush("GenericWhiteBox");
		return B;
	}

	FName CellOf(const Wow::Touch::Pad& Pad, Btn B, FName UseCell)
	{
		switch (B)
		{
		case Btn::FireLeft: return FName("fire");
		case Btn::Kind: return Pad.ThrowKind() == 1 ? FName("smoke") : (Pad.ThrowKind() == 2 ? FName("flash") : FName("grenade"));
		case Btn::Use: return UseCell;
		case Btn::Jump: return FName("jump");
		default: return FName(UTF8_TO_TCHAR(Wow::Touch::SpotOf(B).Name));
		}
	}
}

// ---------------------------------------------------------------- Words

FSlateFontInfo WowGlass::Font(float Size, bool bBold)
{
#if __has_include("UI/WowStyle.h")
	return WowUi::Font(Size, bBold);
#else
	// (The engine's own typeface, with the Arabic one it falls back to.)
	return FCoreStyle::GetDefaultFontStyle(bBold ? "Bold" : "Regular", Size * 0.75f);
#endif
}

FText WowGlass::Str(const FString& Key)
{
	return FText::FromStringTable(FName("WowStrings"), Key);
}

bool WowGlass::IsRtl()
{
	return FInternationalization::Get().GetCurrentLanguage()->IsRightToLeft();
}

void FWowGlassText::Set(const FText& T)
{
	if (!Shown.Equals(T.ToString(), ESearchCase::CaseSensitive))
	{
		Shown = T.ToString();
		Shaped = nullptr;
	}
}

FShapedGlyphSequencePtr FWowGlassText::Shape(float Scale) const
{
	if (Shown.IsEmpty() || Scale <= 0.f)
	{
		return nullptr;
	}
	if (!Shaped || ShapedAt != Scale || Shaped->IsDirty())
	{
		Shaped = FSlateApplication::Get().GetRenderer()->GetFontCache()->ShapeBidirectionalText(Shown, WowGlass::Font(Size, bBold), Scale,
			TextBiDi::ComputeBaseDirection(Shown), ETextShapingMethod::FullShaping);
		ShapedAt = Scale;
	}
	return Shaped;
}

FVector2f FWowGlassText::Measure(float Scale) const
{
	const FShapedGlyphSequencePtr S = Shape(Scale);
	return S ? FVector2f(static_cast<float>(S->GetMeasuredWidth()), static_cast<float>(S->GetMaxTextHeight())) / Scale : FVector2f::ZeroVector;
}

// ---------------------------------------------------------------- Pictures

FWowSheet::FWowSheet(const TCHAR* Path, const TCHAR* const* Names, int32 Count, int32 Rows)
{
	Texture.Reset(LoadObject<UTexture2D>(nullptr, Path));
	const float Across = 1.f / CellsAcross, Down = 1.f / Rows;
	for (int32 I = 0; I < Count; ++I)
	{
		FSlateBrush B;
		B.DrawAs = Texture ? ESlateBrushDrawType::Image : ESlateBrushDrawType::NoDrawType;
		B.SetResourceObject(Texture.Get());
		B.ImageSize = FVector2f(128.f, 128.f);
		const FVector2f At((I % CellsAcross) * Across, (I / CellsAcross) * Down);
		B.SetUVRegion(FBox2f(At, At + FVector2f(Across, Down)));
		Cells.Add(FName(Names[I]), B);
		B.SetUVRegion(FBox2f(FVector2f(At.X + Across, At.Y), FVector2f(At.X, At.Y + Down)));
		Turned.Add(FName(Names[I]), B);
	}
}

const FWowSheet& FWowSheet::Touch()
{
	static const FWowSheet S(TEXT("/Game/UI/Hands/T_Touch.T_Touch"), TouchCells, UE_ARRAY_COUNT(TouchCells), TouchRows);
	return S;
}

const FWowSheet& FWowSheet::Pads()
{
	static const FWowSheet S(TEXT("/Game/UI/Hands/T_Pads.T_Pads"), PadsCells, UE_ARRAY_COUNT(PadsCells), PadsRows);
	return S;
}

const FSlateBrush* FWowSheet::Cell(FName Name) const
{
	return Cells.Find(Name);
}

const FSlateBrush* FWowSheet::Mirrored(FName Name) const
{
	return Turned.Find(Name);
}

// ---------------------------------------------------------------- The pen

void FWowGlassPen::Brush(const FSlateBrush* B, FVector2f Middle, FVector2f Extent, const FLinearColor& C, int32 Up) const
{
	if (B && C.A > 0.003f)
	{
		const FVector2f Size = Extent * Unit;
		FSlateDrawElement::MakeBox(Out, Layer + Up, Geo.ToPaintGeometry(Size, FSlateLayoutTransform(From + Middle * Unit - Size * 0.5f)), B, ESlateDrawEffect::None, C);
	}
}

void FWowGlassPen::Cell(FName Name, FVector2f Middle, float Side, const FLinearColor& C, int32 Up, const FWowSheet& Sheet) const
{
	Brush(Sheet.Cell(Name), Middle, FVector2f(Side, Side), C, Up);
}

void FWowGlassPen::Box(FVector2f At, FVector2f Extent, const FLinearColor& C, float Round, int32 Up) const
{
	const FVector2f Size = Extent * Unit;
	const FPaintGeometry Where = Geo.ToPaintGeometry(Size, FSlateLayoutTransform(From + At * Unit));
	if (Round <= 0.f)
	{
		FSlateDrawElement::MakeBox(Out, Layer + Up, Where, White(), ESlateDrawEffect::None, C);
		return;
	}
	FSlateBrush B;
	B.DrawAs = ESlateBrushDrawType::RoundedBox;
	B.OutlineSettings.CornerRadii = FVector4(Round * Unit, Round * Unit, Round * Unit, Round * Unit);
	B.OutlineSettings.RoundingType = ESlateBrushRoundingType::FixedRadius;
	FSlateDrawElement::MakeBox(Out, Layer + Up, Where, &B, ESlateDrawEffect::None, C);
}

FVector2f FWowGlassPen::Measure(const FWowGlassText& Words) const
{
	return Words.Measure(Scale());
}

void FWowGlassPen::Text(const FWowGlassText& Words, FVector2f At, const FLinearColor& C, FVector2f Anchor, int32 Up) const
{
	const FShapedGlyphSequencePtr S = C.A > 0.003f ? Words.Shape(Scale()) : nullptr;
	if (!S || S->GetGlyphsToRender().Num() == 0)
	{
		return;
	}
	const FVector2f Extent = Words.Measure(Scale()) * Unit;
	const FVector2f Start = From + At * Unit - Extent * Anchor;
	FSlateDrawElement::MakeShapedText(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(Start + FVector2f(1.f, 1.4f) * Unit)), S.ToSharedRef(),
		ESlateDrawEffect::None, FLinearColor(0.f, 0.f, 0.f, 0.75f * C.A), FLinearColor::Transparent);
	FSlateDrawElement::MakeShapedText(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(Start)), S.ToSharedRef(), ESlateDrawEffect::None, C, FLinearColor::Transparent);
}

// ---------------------------------------------------------------- The glass

WowGlass::FFrame WowGlass::FrameOf(const FGeometry& Geo)
{
	FFrame F;
	const FVector2f Local = Geo.GetLocalSize();
	const FVector2f Pixels = FVector2f(Geo.GetAbsoluteSize());
	FMargin Notch;
	FSlateApplication::Get().GetSafeZoneSize(Notch, FVector2D(Pixels));
#if !UE_BUILD_SHIPPING
	// (A phone's notch tried on a screen without one: -WowNotch=left,top,right,bottom, shares of the height.)
	static const FMargin Tried = []() {
		FString Text;
		TArray<FString> N;
		FMargin M(0.f);
		if (FParse::Value(FCommandLine::Get(), TEXT("WowNotch="), Text, false) && Text.ParseIntoArray(N, TEXT(",")) == 4)
		{
			M = FMargin(FCString::Atof(*N[0]), FCString::Atof(*N[1]), FCString::Atof(*N[2]), FCString::Atof(*N[3]));
		}
		return M;
	}();
	Notch = Notch + Tried * Pixels.Y;
#endif
	const float Scale = FMath::Max(Geo.Scale, 0.01f);
	F.From = FVector2f(Notch.Left, Notch.Top) / Scale;
	const FVector2f Clear = Local - F.From - FVector2f(Notch.Right, Notch.Bottom) / Scale;
	F.Unit = FMath::Max(Clear.Y / 720.f, 0.01f);
	F.Width = Clear.X / F.Unit;
	return F;
}

double WowGlass::Millimetres(const FGeometry& Geo)
{
#if !UE_BUILD_SHIPPING
	static const double Tried = []() {
		double Mm = 0.0;
		FParse::Value(FCommandLine::Get(), TEXT("WowGlassMm="), Mm);
		return Mm;
	}();
	if (Tried > 0.0)
	{
		return Tried;
	}
#endif
#if PLATFORM_ANDROID || PLATFORM_IOS
	int32 Dots = 0;
	if (FPlatformApplicationMisc::GetPhysicalScreenDensity(Dots) != EScreenPhysicalAccuracy::Unknown && Dots > 0)
	{
		return Geo.GetAbsoluteSize().Y / Dots * 25.4;
	}
#endif
	return 0.0;
}

void WowGlass::Buttons(const FWowGlassPen& Pen, const Wow::Touch::Pad& Pad, double Time, FName UseCell)
{
	for (const Wow::Touch::Spot& S : Wow::Touch::Spots())
	{
		const Btn B = S.Which;
		if (!Pad.Shows(B))
		{
			continue;
		}
		const Wow::Touch::Vec At = Pad.Where(B);
		const FVector2f Middle(static_cast<float>(At.X), static_cast<float>(At.Y));
		const float Give = static_cast<float>(Pad.Give(B, Time));
		const bool bLit = Pad.Lit(B) || (Pad.bEditing && Pad.Picked == B);
		const bool bFire = B == Btn::Fire || B == Btn::FireLeft;
		// Under the thumb it gives a little, and comes back.
		const float R = static_cast<float>(Pad.Radius(B)) * (1.f + 0.09f * Give);
		const float A = static_cast<float>(Pad.Alpha(B));
		const FLinearColor Glass = bLit ? Brass : (bFire ? Rgb(0x2A1512) : Ink);
		Pen.Cell(FName("shade"), Middle, R * 2.06f, Glass.CopyWithNewOpacity(A * (bLit ? 0.62f : 0.5f) + 0.2f * Give), 0);
		Pen.Cell(bLit || bFire ? FName("ring_bold") : FName("ring"), Middle, R * 2.06f, (bLit ? Bright : (bFire ? Rgb(0xE9B8A6) : Sand)).CopyWithNewOpacity(A * (bLit ? 1.f : 0.6f)), 0);
		if (Give > 0.f)
		{
			Pen.Cell(FName("glow"), Middle, R * 2.9f, Bright.CopyWithNewOpacity(0.45f * Give), 0);
		}
		Pen.Cell(CellOf(Pad, B, UseCell), Middle, R * (bFire ? 1.12f : 1.24f), (bLit ? FLinearColor::White : Sand).CopyWithNewOpacity(FMath::Min(1.f, A * 1.3f)), 0);
	}
}

void WowGlass::Stick(const FWowGlassPen& Pen, const Wow::Touch::Pad& Pad)
{
	const Wow::Touch::Vec Mid = Pad.StickAt();
	const FVector2f At(static_cast<float>(Mid.X), static_cast<float>(Mid.Y));
	const float R = static_cast<float>(Wow::Touch::StickRadius * Pad.Fit), Knob = static_cast<float>(Wow::Touch::StickKnob * Pad.Fit);
	const float A = static_cast<float>(Pad.Set.Opacity) * (Pad.HasThumb() ? 1.f : 0.65f);
	Pen.Cell(FName("shade"), At, R * 2.f, Ink.CopyWithNewOpacity(A * 0.4f));
	Pen.Cell(FName("ring"), At, R * 2.f, Sand.CopyWithNewOpacity(A * 0.6f));
	const Wow::Touch::Vec P = Pad.Stick();
	// Running, the knob rides out past the ring with the thumb.
	const float Out = Pad.IsRunning() || Pad.IsLocked() ? 1.25f : 1.f;
	const FVector2f To = At + FVector2f(static_cast<float>(P.X), static_cast<float>(P.Y)) * (R - Knob * 0.4f) * Out;
	Pen.Cell(FName("disc"), To, Knob * 2.f, (Pad.IsRunning() || Pad.IsLocked() ? Brass : Sand).CopyWithNewOpacity(A * 0.75f));
	Pen.Cell(FName("ring_bold"), To, Knob * 2.2f, Ink.CopyWithNewOpacity(A * 0.35f));
	const FVector2f Up = At - FVector2f(0.f, R * static_cast<float>(Wow::Touch::RunPast) + Knob * 0.1f);
	if (Pad.HasThumb() && P.Y < -0.6)
	{
		// Where the run begins, and past it where it stays on by itself.
		Pen.Cell(FName("chevrons"), Up, Knob * 1.3f, (Pad.IsRunning() ? Bright : Sand).CopyWithNewOpacity(A * (Pad.IsRunning() ? 1.f : 0.5f)));
		const FVector2f Lock = At - FVector2f(0.f, R * static_cast<float>(Wow::Touch::LockPast));
		Pen.Cell(FName("shade"), Lock, Knob * 1.8f, (Pad.IsOverLock() ? Brass : Ink).CopyWithNewOpacity(A * 0.6f));
		Pen.Cell(FName("lock"), Lock, Knob * 1.1f, (Pad.IsOverLock() ? FLinearColor::White : Sand).CopyWithNewOpacity(A * (Pad.IsOverLock() ? 1.f : 0.6f)));
	}
	else if (Pad.IsLocked())
	{
		Pen.Cell(FName("shade"), Up, Knob * 2.f, Brass.CopyWithNewOpacity(A * 0.7f));
		Pen.Cell(FName("keep"), Up, Knob * 1.4f, FLinearColor::White.CopyWithNewOpacity(A));
	}
}
