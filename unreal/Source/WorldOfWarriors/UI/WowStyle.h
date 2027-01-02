// The interface's look in one place: the colours (deep green-black, sand, brass), the typeface at any
// size, the pictures by name, words and numbers in the player's language, and what a widget that paints
// itself needs: a pen for boxes, pictures and shaped text (Arabic joined and right to left; the engine's
// own MakeText draws letters one by one), and a label that is shaped once and drawn many times.
#pragma once

#include "CoreMinimal.h"
#include "Fonts/ShapedTextFwd.h"
#include "Fonts/SlateFontInfo.h"
#include "InputCoreTypes.h"
#include "Layout/Geometry.h"
#include "Styling/SlateBrush.h"

class FSlateWindowElementList;

namespace WowUi
{
	inline FLinearColor Rgb(uint32 Hex, float Alpha = 1.f)
	{
		FLinearColor C = FLinearColor::FromSRGBColor(FColor(static_cast<uint8>(Hex >> 16), static_cast<uint8>(Hex >> 8), static_cast<uint8>(Hex)));
		C.A = Alpha;
		return C;
	}
	inline FLinearColor Fade(FLinearColor C, float Alpha)
	{
		C.A *= Alpha;
		return C;
	}

	namespace Colour
	{
		inline const FLinearColor Ink = Rgb(0x070B0A);      // behind everything
		inline const FLinearColor Panel = Rgb(0x0F1714);    // a panel
		inline const FLinearColor Raised = Rgb(0x1C2823);   // a button on it
		inline const FLinearColor Edge = Rgb(0x3A4A42);     // a thin line
		inline const FLinearColor Sand = Rgb(0xF1E7D3);     // words
		inline const FLinearColor Dim = Rgb(0xB9AE98);      // lesser words
		inline const FLinearColor Faint = Rgb(0x857D6C);    // the least
		inline const FLinearColor Brass = Rgb(0xC59A4E);    // the accent
		inline const FLinearColor Bright = Rgb(0xF0CB7E);   // the accent lit
		inline const FLinearColor Green = Rgb(0x2E6E4E);
		inline const FLinearColor Leaf = Rgb(0x6FBF8B);     // good
		inline const FLinearColor Red = Rgb(0xD8594A);      // bad
	}

	// ---- The typeface ----
	FSlateFontInfo Font(float Size, bool bBold = false);

	// ---- Words ---- (the WowStrings table; every word on the screen comes through here)
	FText Str(const FString& Key);
	bool HasStr(const FString& Key);
	FText Fill(const FString& Key, std::initializer_list<TPair<const TCHAR*, FText>> With);
	// In the language's own digits (Arabic-Indic in Arabic).
	FText Number(int64 N);
	FText Decimal(double N, int32 Places);
	FText Percent(float Share);
	FText Clock(float Seconds);
	FText InDigits(const FString& Latin);
	bool IsRtl();

	// ---- Pictures ----
	const FSlateBrush* PictureOf(FName Name);  // (macOS has a type named Picture)
	bool HasPicture(FName Name);
	// The menus' large pictures off the memory (a few hundred MB with every city's seen): each is read again when it is next drawn.
	void ForgetArt();
	FName GunPicture(FName Row);
	const FSlateBrush* Flat();
	// A white box with round corners, tinted where it is drawn; and only its outline.
	const FSlateBrush* Round(float Radius);
	const FSlateBrush* Frame(float Radius, float Thickness, const FLinearColor& Colour);

	// ---- Motion ----
	// `Now` towards `To`, most of the way in `Seconds`, whatever the frame rate.
	inline float Ease(float Now, float To, float Dt, float Seconds = 0.12f)
	{
		return FMath::Abs(To - Now) < 0.002f ? To : FMath::Lerp(Now, To, 1.f - FMath::Exp(-3.f * Dt / FMath::Max(Seconds, 0.001f)));
	}
	inline float Smooth(float T) { T = FMath::Clamp(T, 0.f, 1.f); return T * T * (3.f - 2.f * T); }
}

// Words painted by a widget itself: shaped when they (or the size, the scale, the language) change.
class WORLDOFWARRIORS_API FWowLabel
{
public:
	explicit FWowLabel(float InSize = 20.f, bool bInBold = false) : Size(InSize), bBold(bInBold) {}

	void Set(const FText& T);
	// Made into words only when the number is a new one.
	void SetNumber(int64 N);
	void SetClock(float Seconds);
	// The table's words for `Key`, looked up only when it (or the language) is another one.
	void SetKey(const TCHAR* Key);
	void SetSize(float InSize);
	void Clear() { Set(FText::GetEmpty()); }
	bool IsEmpty() const { return Shown.IsEmpty(); }
	// In the widget's own units.
	FVector2f Measure(float Scale) const;
	// No wider than `Room`: set smaller when the words are longer (never larger than `Most`).
	void Fit(float Scale, float Room, float Most);
	FShapedGlyphSequencePtr Shape(float Scale) const;

private:
	FText Text;
	FString Shown;
	FString Key;
	int64 Held = MIN_int64;
	uint8 HeldAs = 0;
	FVector3f FittedIn = FVector3f::ZeroVector;
	FString Fitted;
	float Size;
	bool bBold;
	mutable FShapedGlyphSequencePtr Shaped;
	mutable float ShapedAt = 0.f;
	mutable uint16 Revision = 0;
};

// What a widget paints with: everything in its own units, on `Layer` and above.
struct WORLDOFWARRIORS_API FWowPen
{
	FWowPen(const FGeometry& InGeo, FSlateWindowElementList& InOut, int32 InLayer, float InAlpha = 1.f)
		: Geo(InGeo), Out(InOut), Layer(InLayer), Alpha(InAlpha), Size(InGeo.GetLocalSize())
	{
	}

	void Box(FVector2f At, FVector2f Extent, const FLinearColor& C, const FSlateBrush* Brush = nullptr, int32 Up = 0) const;
	// Centred on `Middle`, turned clockwise.
	void Turned(FVector2f Middle, FVector2f Extent, float Degrees, const FLinearColor& C, const FSlateBrush* Brush = nullptr, int32 Up = 0) const;
	void Icon(FName Picture, FVector2f Middle, float Side, const FLinearColor& C, int32 Up = 1, bool bShade = false) const;
	// A dark that has no edge, so that light words hold on sand and on sky: gone `Half` from its middle.
	void Haze(FVector2f Middle, FVector2f Half, float Dark, int32 Up = 0) const;
	void Line(const TArray<FVector2f>& Points, const FLinearColor& C, float Thickness, int32 Up = 0) const;
	// `Anchor`: which part of the words sits at `At` (0,0 the top left; 0.5,0.5 the middle).
	void Text(const FWowLabel& Words, FVector2f At, const FLinearColor& C, FVector2f Anchor = FVector2f(0.f, 0.f), int32 Up = 1, bool bShade = true) const;
	// A place `FromStart` in from the side reading starts at (the right in Arabic), for something `W` wide;
	// and the anchor that sets words against that side.
	FVector2f Side(float FromStart, float Y, float W = 0.f) const { return FVector2f(bRtl ? Size.X - FromStart - W : FromStart, Y); }
	float Lead() const { return bRtl ? 1.f : 0.f; }
	// A part of a picture, its corners in shares of it.
	void Part(const FSlateBrush* Brush, FVector2f At, FVector2f Extent, FBox2f Uv, const FLinearColor& C, int32 Up = 0) const;
	// A picture `Side` wide with its middle there, seen in a mirror when `bMirror` (a gun pointing the way
	// the words are read).
	void Mirrored(FName Picture, FVector2f Middle, float Side, bool bMirror, const FLinearColor& C, int32 Up = 1, bool bShade = false) const;
	// A round piece of a picture: `UvMiddle` in its middle, `UvRadius` (in shares of it) at its rim, turned
	// so that what lies `Heading` degrees clockwise of the picture's top is up.
	void Disc(const FSlateBrush* Brush, FVector2f Middle, float Radius, FVector2f UvMiddle, float UvRadius, float Heading, const FLinearColor& C, int32 Up = 0) const;
	void Ring(FVector2f Middle, float Radius, const FLinearColor& C, float Thickness, float From = 0.f, float To = 360.f, int32 Up = 0) const;

	const FGeometry& Geo;
	FSlateWindowElementList& Out;
	int32 Layer;
	float Alpha;
	FVector2f Size;
	bool bRtl = WowUi::IsRtl();
};

namespace WowUi
{
	// The player's own crosshair (shape, colour, size), `Open`: how far its arms stand from the middle.
	WORLDOFWARRIORS_API void Crosshair(const FWowPen& Pen, FVector2f Middle, float Open, float Alpha, int32 Up = 1);
}

// A key as it looks on the keyboard, the mouse or the gamepad.
namespace WowKey
{
	// The picture of a key that has one (mouse buttons, the gamepad's sticks and pads), else none.
	FName Picture(const FKey& Key);
	// The words on it ("W", "Shift", "LT", "A").
	FText Words(const FKey& Key);
	FText LongName(const FKey& Key);
	// Paints it `Height` tall with its start at `At` (its left); returns how wide it came out.
	float Paint(const FWowPen& Pen, const FKey& Key, FVector2f At, float Height, float Alpha = 1.f, int32 Up = 1);
	float Width(const FKey& Key, float Height, float Scale);
}
