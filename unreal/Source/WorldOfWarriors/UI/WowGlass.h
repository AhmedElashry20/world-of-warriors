// What the touch screen is drawn with: the buttons' one picture (T_Touch, cut in cells by
// Tools/draw_hands.py, so all of them go to the GPU in one call), words shaped once and drawn many times
// (Arabic joined and right to left), and the buttons themselves as both the match and the layout screen
// show them.
#pragma once

#include "CoreMinimal.h"
#include "Fonts/ShapedTextFwd.h"
#include "Fonts/SlateFontInfo.h"
#include "Layout/Geometry.h"
#include "Rules/WowTouch.h"
#include "Styling/SlateBrush.h"
#include "UObject/StrongObjectPtr.h"

class FSlateWindowElementList;
class UTexture2D;

namespace WowGlass
{
	// The interface's colours (UI/WowStyle.h has the same).
	inline FLinearColor Rgb(uint32 Hex, float Alpha = 1.f)
	{
		FLinearColor C = FLinearColor::FromSRGBColor(FColor(static_cast<uint8>(Hex >> 16), static_cast<uint8>(Hex >> 8), static_cast<uint8>(Hex)));
		C.A = Alpha;
		return C;
	}
	inline const FLinearColor Ink = Rgb(0x070B0A);
	inline const FLinearColor Panel = Rgb(0x0F1714);
	inline const FLinearColor Raised = Rgb(0x1C2823);
	inline const FLinearColor Sand = Rgb(0xF1E7D3);
	inline const FLinearColor Dim = Rgb(0xB9AE98);
	inline const FLinearColor Brass = Rgb(0xC59A4E);
	inline const FLinearColor Bright = Rgb(0xF0CB7E);
	inline const FLinearColor Red = Rgb(0xD8594A);

	FSlateFontInfo Font(float Size, bool bBold = false);
	FText Str(const FString& Key);
	bool IsRtl();
}

// A sheet of small pictures in one texture.
class FWowSheet
{
public:
	static const FWowSheet& Touch();
	static const FWowSheet& Pads();
	// The cell as a brush (none of that name: nothing is drawn).
	const FSlateBrush* Cell(FName Name) const;
	// Seen in a mirror.
	const FSlateBrush* Mirrored(FName Name) const;
	bool IsLoaded() const { return Texture.IsValid(); }

private:
	FWowSheet(const TCHAR* Path, const TCHAR* const* Names, int32 Count, int32 Rows);
	TStrongObjectPtr<UTexture2D> Texture;
	TMap<FName, FSlateBrush> Cells;
	TMap<FName, FSlateBrush> Turned;
};

class FWowGlassText
{
public:
	explicit FWowGlassText(float InSize = 28.f, bool bInBold = false) : Size(InSize), bBold(bInBold) {}
	void Set(const FText& T);
	FVector2f Measure(float Scale) const;
	FShapedGlyphSequencePtr Shape(float Scale) const;
	bool IsEmpty() const { return Shown.IsEmpty(); }

private:
	FString Shown;
	float Size;
	bool bBold;
	mutable FShapedGlyphSequencePtr Shaped;
	mutable float ShapedAt = 0.f;
};

// Draws in the glass's own units: 720 to the height between the notches.
struct FWowGlassPen
{
	const FGeometry& Geo;
	FSlateWindowElementList& Out;
	int32 Layer;
	FVector2f From;  // where the glass begins in the widget, its own units
	float Unit;      // the widget's units to one of the glass's

	void Cell(FName Name, FVector2f Middle, float Side, const FLinearColor& C, int32 Up = 0, const FWowSheet& Sheet = FWowSheet::Touch()) const;
	void Brush(const FSlateBrush* B, FVector2f Middle, FVector2f Extent, const FLinearColor& C, int32 Up = 0) const;
	void Box(FVector2f At, FVector2f Extent, const FLinearColor& C, float Round = 0.f, int32 Up = 0) const;
	// `Anchor`: which part of the words sits at `At`.
	void Text(const FWowGlassText& Words, FVector2f At, const FLinearColor& C, FVector2f Anchor = FVector2f(0.5f, 0.5f), int32 Up = 2) const;
	FVector2f Measure(const FWowGlassText& Words) const;
	float Scale() const { return Geo.Scale * Unit; }
};

namespace WowGlass
{
	// The part of a widget between the notches: where it begins, and how many of the widget's units make one
	// of the glass's.
	struct FFrame
	{
		FVector2f From = FVector2f::ZeroVector;
		float Unit = 1.f;
		float Width = 1280.f;  // in the glass's units
	};
	FFrame FrameOf(const FGeometry& Geo);
	inline Wow::Touch::Vec Into(const FFrame& F, FVector2f Local) { return {(Local.X - F.From.X) / F.Unit, (Local.Y - F.From.Y) / F.Unit}; }
	// The height of the glass in millimetres, where the machine knows its screen (0: not).
	double Millimetres(const FGeometry& Geo);

	// `UseCell`: what the use button would do now (use, pickup, enter, revive).
	void Buttons(const FWowGlassPen& Pen, const Wow::Touch::Pad& Pad, double Time, FName UseCell);
	void Stick(const FWowGlassPen& Pen, const Wow::Touch::Pad& Pad);
}
