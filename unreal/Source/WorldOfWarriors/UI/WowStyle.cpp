#include "UI/WowStyle.h"

#include "Game/WowUserSettings.h"
#include "Engine/FontFace.h"
#include "Engine/Texture2D.h"
#include "Fonts/CompositeFont.h"
#include "Fonts/FontCache.h"
#include "Framework/Application/SlateApplication.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Internationalization/StringTableCore.h"
#include "Internationalization/StringTableRegistry.h"
#include "Internationalization/TextLocalizationManager.h"
#include "Rendering/DrawElements.h"
#include "Rendering/SlateRenderer.h"
#include "Styling/CoreStyle.h"
#include "UI/WowUiSet.h"

namespace
{
	const FName WordsTable(TEXT("WowStrings"));

	// The two weights as one typeface, and a fallback for the arrows and signs they lack.
	TSharedPtr<const FCompositeFont> Typeface()
	{
		static TSharedPtr<const FCompositeFont> Made;
		static bool bAsked = false;
		if (!bAsked)
		{
			bAsked = true;
			const UWowUiSet* Set = UWowUiSet::Get();
			if (Set && Set->Regular && Set->Bold)
			{
				TSharedRef<FStandaloneCompositeFont> Font = MakeShared<FStandaloneCompositeFont>();
				const auto Add = [](FTypeface& To, const TCHAR* Name, const UFontFace* Face) {
					FTypefaceEntry& Entry = To.Fonts.AddDefaulted_GetRef();
					Entry.Name = Name;
					Entry.Font = FFontData(Face);
				};
				Add(Font->DefaultTypeface, TEXT("Regular"), Set->Regular);
				Add(Font->DefaultTypeface, TEXT("Bold"), Set->Bold);
				if (Set->Signs)
				{
					Add(Font->FallbackTypeface.Typeface, TEXT("Regular"), Set->Signs);
				}
				Made = Font;
			}
		}
		return Made;
	}

	struct FBrushes
	{
		TMap<FName, TSharedPtr<FSlateBrush>> Pictures;
		TMap<uint32, TSharedPtr<FSlateBrush>> Shapes;
	};
	FBrushes& Brushes()
	{
		static FBrushes All;
		return All;
	}

	// The brush's size in the texture's own pixels: only the shape matters, every place says its own size.
	TSharedPtr<FSlateBrush> BrushOf(FName Name)
	{
		const UWowUiSet* Set = UWowUiSet::Get();
		// ("haze": the shadow's softness over the whole of what it is drawn on, not only its edges.)
		UTexture2D* Found = Set ? Set->PictureNamed(Name == FName("haze") ? FName("shadow") : Name) : nullptr;
		if (!Found)
		{
			return nullptr;
		}
		TSharedRef<FSlateBrush> B = MakeShared<FSlateBrush>();
		B->SetResourceObject(Found);
		B->ImageSize = FVector2f(static_cast<float>(Found->GetSizeX()), static_cast<float>(Found->GetSizeY()));
		B->DrawAs = ESlateBrushDrawType::Image;
		if (Name == FName("pattern_star") || Name == FName("band_najdi"))
		{
			B->Tiling = Name == FName("band_najdi") ? ESlateBrushTileType::Horizontal : ESlateBrushTileType::Both;
		}
		else if (Name == FName("shadow") || Name == FName("glow"))
		{
			B->DrawAs = ESlateBrushDrawType::Box;
			B->Margin = FMargin(0.49f);
		}
		return B;
	}
}

namespace WowUi
{

FSlateFontInfo Font(float Size, bool bBold)
{
	const TSharedPtr<const FCompositeFont> Face = Typeface();
	return Face ? FSlateFontInfo(Face, Size, bBold ? FName("Bold") : FName("Regular")) : FCoreStyle::GetDefaultFontStyle(bBold ? "Bold" : "Regular", Size);
}

FText Str(const FString& Key)
{
	return FText::FromStringTable(WordsTable, Key);
}

bool HasStr(const FString& Key)
{
	const FStringTableConstPtr Table = FStringTableRegistry::Get().FindStringTable(WordsTable);
	return Table.IsValid() && Table->FindEntry(Key).IsValid();
}

FText Fill(const FString& Key, std::initializer_list<TPair<const TCHAR*, FText>> With)
{
	FFormatNamedArguments Args;
	for (const TPair<const TCHAR*, FText>& W : With)
	{
		Args.Add(W.Key, W.Value);
	}
	return FText::Format(Str(Key), Args);
}

bool IsRtl()
{
	return FInternationalization::Get().GetCurrentLanguage()->IsRightToLeft();
}

FText InDigits(const FString& Latin)
{
	if (!IsRtl())
	{
		return FText::AsCultureInvariant(Latin);
	}
	FString S = Latin;
	for (TCHAR& C : S)
	{
		C = C >= TEXT('0') && C <= TEXT('9') ? static_cast<TCHAR>(0x0660 + (C - TEXT('0'))) : C == TEXT('.') ? static_cast<TCHAR>(0x066B) : C == TEXT('%') ? static_cast<TCHAR>(0x066A) : C;
	}
	return FText::AsCultureInvariant(S);
}

FText Number(int64 N)
{
	return InDigits(FString::Printf(TEXT("%lld"), N));
}

FText Decimal(double N, int32 Places)
{
	return InDigits(FString::Printf(TEXT("%.*f"), Places, N));
}

FText Percent(float Share)
{
	return InDigits(FString::Printf(TEXT("%d%%"), FMath::RoundToInt(Share * 100.f)));
}

FText Clock(float Seconds)
{
	const int32 S = FMath::Max(0, FMath::CeilToInt(Seconds));
	return InDigits(FString::Printf(TEXT("%d:%02d"), S / 60, S % 60));
}

const FSlateBrush* PictureOf(FName Name)
{
	TSharedPtr<FSlateBrush>* Have = Brushes().Pictures.Find(Name);
	if (!Have)
	{
		Have = &Brushes().Pictures.Add(Name, BrushOf(Name));
	}
	else if (Have->IsValid() && !(*Have)->GetResourceObject())
	{
		// (Forgotten in a match: the same brush, for who may hold it, its picture read anew.)
		if (const TSharedPtr<FSlateBrush> Anew = BrushOf(Name))
		{
			**Have = *Anew;
		}
	}
	return Have->IsValid() ? Have->Get() : FCoreStyle::Get().GetBrush("NoBrush");
}

void ForgetArt()
{
	for (const TPair<FName, TSharedPtr<FSlateBrush>>& B : Brushes().Pictures)
	{
		if (B.Value && UWowUiSet::IsArt(B.Key))
		{
			B.Value->SetResourceObject(nullptr);
		}
	}
	if (const UWowUiSet* Set = UWowUiSet::Get())
	{
		Set->LetGoOfArt();
	}
}

bool HasPicture(FName Name)
{
	const UWowUiSet* Set = UWowUiSet::Get();
	return Set && Set->Has(Name);
}

FName GunPicture(FName Row)
{
	const FName Own(*(TEXT("gun_") + Row.ToString()));
	return HasPicture(Own) ? Own : Row == FName("fists") ? FName("btn_fist") : Row == FName("grenade") ? FName("grenade_frag") : FName("skull");
}

const FSlateBrush* Flat()
{
	return FCoreStyle::Get().GetBrush("WhiteBrush");
}

const FSlateBrush* Round(float Radius)
{
	const uint32 Id = GetTypeHash(FMath::RoundToInt(Radius * 4.f));
	TSharedPtr<FSlateBrush>& B = Brushes().Shapes.FindOrAdd(Id);
	if (!B)
	{
		B = MakeShared<FSlateRoundedBoxBrush>(FLinearColor::White, Radius);
	}
	return B.Get();
}

const FSlateBrush* Frame(float Radius, float Thickness, const FLinearColor& Colour)
{
	FLinearColor Whole = Colour;
	Whole.A = 1.f;
	const uint32 Id = HashCombine(HashCombine(GetTypeHash(FMath::RoundToInt(Radius * 4.f)), GetTypeHash(FMath::RoundToInt(Thickness * 8.f))), GetTypeHash(Whole.ToFColorSRGB()));
	TSharedPtr<FSlateBrush>& B = Brushes().Shapes.FindOrAdd(Id);
	if (!B)
	{
		B = MakeShared<FSlateRoundedBoxBrush>(FLinearColor::Transparent, Radius, Whole, Thickness);
	}
	return B.Get();
}

}  // namespace WowUi

void FWowLabel::Set(const FText& T)
{
	Held = MIN_int64;
	Key.Reset();
	if (T.IdenticalTo(Text) && Revision == FTextLocalizationManager::Get().GetTextRevision())
	{
		return;
	}
	Text = T;
	const FString Now = T.ToString();
	if (Now != Shown || Revision != FTextLocalizationManager::Get().GetTextRevision())
	{
		Shown = Now;
		Shaped.Reset();
		Revision = FTextLocalizationManager::Get().GetTextRevision();
	}
}

void FWowLabel::SetNumber(int64 N)
{
	if (N != Held || HeldAs != 1 || Revision != FTextLocalizationManager::Get().GetTextRevision())
	{
		Set(WowUi::Number(N));
		Held = N;
		HeldAs = 1;
	}
}

void FWowLabel::SetClock(float Seconds)
{
	const int64 N = FMath::Max(0, FMath::CeilToInt(Seconds));
	if (N != Held || HeldAs != 2 || Revision != FTextLocalizationManager::Get().GetTextRevision())
	{
		Set(WowUi::Clock(static_cast<float>(N)));
		Held = N;
		HeldAs = 2;
	}
}

void FWowLabel::SetKey(const TCHAR* InKey)
{
	if (Key != InKey || Revision != FTextLocalizationManager::Get().GetTextRevision())
	{
		Set(WowUi::Str(InKey));
		Key = InKey;
	}
}

void FWowLabel::SetSize(float InSize)
{
	if (InSize != Size)
	{
		Size = InSize;
		Shaped.Reset();
	}
}

void FWowLabel::Fit(float Scale, float Room, float Most)
{
	// (Worked out once for the same words in the same room: it shapes them anew.)
	const FVector3f Asked(Scale, Room, Most);
	if (FittedIn.Equals(Asked, 0.01f) && Fitted == Shown)
	{
		return;
	}
	FittedIn = Asked;
	Fitted = Shown;
	SetSize(Most);
	const float Wide = Measure(Scale).X;
	if (Wide > Room && Room > 1.f)
	{
		SetSize(FMath::Max(9.f, FMath::FloorToFloat(Most * Room / Wide * 2.f) / 2.f));
	}
}

FShapedGlyphSequencePtr FWowLabel::Shape(float Scale) const
{
	if (Shown.IsEmpty() || Scale <= 0.f)
	{
		return nullptr;
	}
	if (!Shaped || ShapedAt != Scale || Shaped->IsDirty())
	{
		Shaped = FSlateApplication::Get().GetRenderer()->GetFontCache()->ShapeBidirectionalText(Shown, WowUi::Font(Size, bBold), Scale,
			TextBiDi::ComputeBaseDirection(Shown), ETextShapingMethod::FullShaping);
		ShapedAt = Scale;
	}
	return Shaped;
}

FVector2f FWowLabel::Measure(float Scale) const
{
	const FShapedGlyphSequencePtr S = Shape(Scale);
	return S ? FVector2f(static_cast<float>(S->GetMeasuredWidth()), static_cast<float>(S->GetMaxTextHeight())) / Scale : FVector2f::ZeroVector;
}

void FWowPen::Box(FVector2f At, FVector2f Extent, const FLinearColor& C, const FSlateBrush* Brush, int32 Up) const
{
	if (Extent.X > 0.f && Extent.Y > 0.f && C.A * Alpha > 0.002f)
	{
		if (Brush && Brush->DrawAs == ESlateBrushDrawType::RoundedBox && Brush->OutlineSettings.Width > 0.f)
		{
			// Only an outline (WowUi::Frame): the tint is a round box's inside to the engine, its line has a
			// colour of its own.
			FSlateBrush Line = *Brush;
			FLinearColor Ink = Line.OutlineSettings.Color.GetSpecifiedColor() * C;
			Ink.A *= Alpha;
			Line.OutlineSettings.Color = Ink;
			FSlateDrawElement::MakeBox(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(At)), &Line, ESlateDrawEffect::None, FLinearColor(Ink.R, Ink.G, Ink.B, 0.f));
			return;
		}
		FSlateDrawElement::MakeBox(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(At)), Brush ? Brush : WowUi::Flat(), ESlateDrawEffect::None,
			WowUi::Fade(C, Alpha));
	}
}

void FWowPen::Turned(FVector2f Middle, FVector2f Extent, float Degrees, const FLinearColor& C, const FSlateBrush* Brush, int32 Up) const
{
	if (C.A * Alpha > 0.002f)
	{
		FSlateDrawElement::MakeRotatedBox(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(Middle - Extent * 0.5f)), Brush ? Brush : WowUi::Flat(),
			ESlateDrawEffect::None, FMath::DegreesToRadians(Degrees), TOptional<FVector2f>(), FSlateDrawElement::RelativeToElement, WowUi::Fade(C, Alpha));
	}
}

void FWowPen::Icon(FName Picture, FVector2f Middle, float Side, const FLinearColor& C, int32 Up, bool bShade) const
{
	const FSlateBrush* B = WowUi::PictureOf(Picture);
	const FVector2f Extent = B->ImageSize.X > 0.f ? FVector2f(Side, Side * B->ImageSize.Y / B->ImageSize.X) : FVector2f(Side, Side);
	if (bShade)
	{
		Box(Middle - Extent * 0.5f + FVector2f(1.f, 1.5f), Extent, FLinearColor(0.f, 0.f, 0.f, 0.6f * C.A), B, Up);
	}
	Box(Middle - Extent * 0.5f, Extent, C, B, Up);
}

void FWowPen::Haze(FVector2f Middle, FVector2f Half, float Dark, int32 Up) const
{
	Box(Middle - Half, Half * 2.f, FLinearColor(0.f, 0.f, 0.f, Dark), WowUi::PictureOf("haze"), Up);
}

void FWowPen::Line(const TArray<FVector2f>& Points, const FLinearColor& C, float Thickness, int32 Up) const
{
	if (C.A * Alpha > 0.002f)
	{
		FSlateDrawElement::MakeLines(Out, Layer + Up, Geo.ToPaintGeometry(), Points, ESlateDrawEffect::None, WowUi::Fade(C, Alpha), true, Thickness);
	}
}

void FWowPen::Text(const FWowLabel& Words, FVector2f At, const FLinearColor& C, FVector2f Anchor, int32 Up, bool bShade) const
{
	const FShapedGlyphSequencePtr S = C.A * Alpha > 0.002f ? Words.Shape(Geo.Scale) : nullptr;
	if (!S || S->GetGlyphsToRender().Num() == 0)
	{
		return;
	}
	const FVector2f Extent = Words.Measure(Geo.Scale);
	const FVector2f Start = At - Extent * Anchor;
	const FLinearColor Tint = WowUi::Fade(C, Alpha);
	if (bShade)
	{
		FSlateDrawElement::MakeShapedText(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(Start + FVector2f(1.2f, 1.6f))), S.ToSharedRef(),
			ESlateDrawEffect::None, FLinearColor(0.f, 0.f, 0.f, 0.7f * Tint.A), FLinearColor::Transparent);
	}
	FSlateDrawElement::MakeShapedText(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(Start)), S.ToSharedRef(), ESlateDrawEffect::None, Tint,
		FLinearColor::Transparent);
}

void FWowPen::Part(const FSlateBrush* Brush, FVector2f At, FVector2f Extent, FBox2f Uv, const FLinearColor& C, int32 Up) const
{
	if (!Brush || Extent.X <= 0.f || Extent.Y <= 0.f)
	{
		return;
	}
	FSlateBrush Piece = *Brush;
	Piece.SetUVRegion(Uv);
	FSlateDrawElement::MakeBox(Out, Layer + Up, Geo.ToPaintGeometry(Extent, FSlateLayoutTransform(At)), &Piece, ESlateDrawEffect::None, WowUi::Fade(C, Alpha));
}

void FWowPen::Mirrored(FName Picture, FVector2f Middle, float Side, bool bMirror, const FLinearColor& C, int32 Up, bool bShade) const
{
	const FSlateBrush* B = WowUi::PictureOf(Picture);
	const FVector2f Extent = B->ImageSize.X > 0.f ? FVector2f(Side, Side * B->ImageSize.Y / B->ImageSize.X) : FVector2f(Side, Side);
	FBox2f Uv(FVector2f(bMirror ? 1.f : 0.f, 0.f), FVector2f(bMirror ? 0.f : 1.f, 1.f));
	Uv.bIsValid = true;
	if (bShade)
	{
		Part(B, Middle - Extent * 0.5f + FVector2f(1.f, 1.5f), Extent, Uv, FLinearColor(0.f, 0.f, 0.f, 0.6f * C.A), Up);
	}
	Part(B, Middle - Extent * 0.5f, Extent, Uv, C, Up);
}

void FWowPen::Disc(const FSlateBrush* Brush, FVector2f Middle, float Radius, FVector2f UvMiddle, float UvRadius, float Heading, const FLinearColor& C, int32 Up) const
{
	const FSlateResourceHandle Handle = Brush ? FSlateApplication::Get().GetRenderer()->GetResourceHandle(*Brush) : FSlateResourceHandle();
	if (!Handle.IsValid() || C.A * Alpha <= 0.002f)
	{
		return;
	}
	constexpr int32 Sides = 64;
	const FSlateRenderTransform& Way = Geo.GetAccumulatedRenderTransform();
	const FColor Tint = WowUi::Fade(C, Alpha).ToFColorSRGB();
	const float Turn = FMath::DegreesToRadians(Heading);
	const float Cos = FMath::Cos(Turn), Sin = FMath::Sin(Turn);
	TArray<FSlateVertex> Verts;
	TArray<SlateIndex> Order;
	Verts.Reserve(Sides + 1);
	Order.Reserve(Sides * 3);
	const auto Put = [&](FVector2f Off) {
		// (The picture's right is east and its foot south: forward is (sin, -cos), right (cos, sin).)
		const FVector2f World(Cos * Off.X - Sin * Off.Y, Sin * Off.X + Cos * Off.Y);
		const FVector2f Uv = UvMiddle + World * (UvRadius / Radius);
		Verts.Add(FSlateVertex::Make<ESlateVertexRounding::Disabled>(Way, Middle + Off, Uv, Tint));
	};
	Put(FVector2f::ZeroVector);
	for (int32 I = 0; I < Sides; ++I)
	{
		const float A = UE_TWO_PI * I / Sides;
		Put(FVector2f(FMath::Cos(A), FMath::Sin(A)) * Radius);
		Order.Append({static_cast<SlateIndex>(0), static_cast<SlateIndex>(I + 1), static_cast<SlateIndex>(I + 1 == Sides ? 1 : I + 2)});
	}
	FSlateDrawElement::MakeCustomVerts(Out, Layer + Up, Handle, Verts, Order, nullptr, 0, 0);
}

void FWowPen::Ring(FVector2f Middle, float Radius, const FLinearColor& C, float Thickness, float From, float To, int32 Up) const
{
	const int32 Steps = FMath::Clamp(FMath::CeilToInt(FMath::Abs(To - From) / 360.f * FMath::Clamp(Radius * 0.9f, 16.f, 96.f)), 2, 96);
	TArray<FVector2f> Points;
	Points.Reserve(Steps + 1);
	for (int32 I = 0; I <= Steps; ++I)
	{
		// (Clockwise from the top.)
		const float A = FMath::DegreesToRadians(FMath::Lerp(From, To, static_cast<float>(I) / Steps) - 90.f);
		Points.Add(Middle + FVector2f(FMath::Cos(A), FMath::Sin(A)) * Radius);
	}
	Line(Points, C, Thickness, Up);
}

namespace WowKey
{

FName Picture(const FKey& Key)
{
	static const TMap<FKey, FName> Pictures = {
		{EKeys::LeftMouseButton, FName("mouse_left")}, {EKeys::RightMouseButton, FName("mouse_right")}, {EKeys::MiddleMouseButton, FName("mouse_middle")},
		{EKeys::MouseScrollUp, FName("mouse_wheel")}, {EKeys::MouseScrollDown, FName("mouse_wheel")}, {EKeys::MouseWheelAxis, FName("mouse_wheel")},
		{EKeys::Mouse2D, FName("ui_mouse")}, {EKeys::Gamepad_DPad_Up, FName("pad_up")}, {EKeys::Gamepad_DPad_Down, FName("pad_down")},
		{EKeys::Gamepad_DPad_Left, FName("pad_left")}, {EKeys::Gamepad_DPad_Right, FName("pad_right")}, {EKeys::Gamepad_Special_Left, FName("pad_view")},
		{EKeys::Gamepad_Special_Right, FName("pad_menu")}, {EKeys::Gamepad_Left2D, FName("pad_stick")}, {EKeys::Gamepad_Right2D, FName("pad_stick")}};
	const FName* Found = Pictures.Find(Key);
	return Found && WowUi::HasPicture(*Found) ? *Found : NAME_None;
}

FText Words(const FKey& Key)
{
	static const TMap<FKey, const TCHAR*> Short = {
		{EKeys::LeftShift, TEXT("Shift")}, {EKeys::RightShift, TEXT("R Shift")}, {EKeys::LeftControl, TEXT("Ctrl")}, {EKeys::RightControl, TEXT("R Ctrl")},
		{EKeys::LeftAlt, TEXT("Alt")}, {EKeys::RightAlt, TEXT("R Alt")}, {EKeys::LeftCommand, TEXT("Cmd")}, {EKeys::RightCommand, TEXT("R Cmd")},
		{EKeys::Escape, TEXT("Esc")}, {EKeys::SpaceBar, TEXT("Space")}, {EKeys::Enter, TEXT("Enter")}, {EKeys::BackSpace, TEXT("Back")},
		{EKeys::CapsLock, TEXT("Caps")}, {EKeys::PageUp, TEXT("PgUp")}, {EKeys::PageDown, TEXT("PgDn")}, {EKeys::Delete, TEXT("Del")}, {EKeys::Insert, TEXT("Ins")},
		{EKeys::Up, TEXT("\u2191")}, {EKeys::Down, TEXT("\u2193")}, {EKeys::Left, TEXT("\u2190")}, {EKeys::Right, TEXT("\u2192")},
		{EKeys::One, TEXT("1")}, {EKeys::Two, TEXT("2")}, {EKeys::Three, TEXT("3")}, {EKeys::Four, TEXT("4")}, {EKeys::Five, TEXT("5")},
		{EKeys::Six, TEXT("6")}, {EKeys::Seven, TEXT("7")}, {EKeys::Eight, TEXT("8")}, {EKeys::Nine, TEXT("9")}, {EKeys::Zero, TEXT("0")},
		{EKeys::ThumbMouseButton, TEXT("M4")}, {EKeys::ThumbMouseButton2, TEXT("M5")},
		{EKeys::Gamepad_FaceButton_Bottom, TEXT("A")}, {EKeys::Gamepad_FaceButton_Right, TEXT("B")}, {EKeys::Gamepad_FaceButton_Left, TEXT("X")},
		{EKeys::Gamepad_FaceButton_Top, TEXT("Y")}, {EKeys::Gamepad_LeftShoulder, TEXT("LB")}, {EKeys::Gamepad_RightShoulder, TEXT("RB")},
		{EKeys::Gamepad_LeftTrigger, TEXT("LT")}, {EKeys::Gamepad_RightTrigger, TEXT("RT")}, {EKeys::Gamepad_LeftThumbstick, TEXT("L3")},
		{EKeys::Gamepad_RightThumbstick, TEXT("R3")}, {EKeys::Tilde, TEXT("~")}};
	if (const TCHAR* const* Found = Short.Find(Key))
	{
		return FText::AsCultureInvariant(*Found);
	}
	return Key.IsValid() ? FText::AsCultureInvariant(Key.GetFName().ToString()) : FText::AsCultureInvariant(TEXT("\u2014"));
}

FText LongName(const FKey& Key)
{
	const FString Id = TEXT("ui.key.") + Key.GetFName().ToString();
	return WowUi::HasStr(Id) ? WowUi::Str(Id) : Words(Key);
}

namespace
{
	// The caps' words, shaped once each and kept (a handful of keys at a few heights).
	const FWowLabel& CapWords(const FKey& Key, float Height)
	{
		static TMap<TPair<FName, int32>, FWowLabel> Kept;
		const FText W = Words(Key);
		const int32 Letters = W.ToString().Len();
		const float Size = Height * (Letters > 5 ? 0.36f : Letters > 2 ? 0.42f : 0.5f) * 0.75f;
		FWowLabel& L = Kept.FindOrAdd({Key.GetFName(), FMath::RoundToInt(Height * 4.f)}, FWowLabel(Size, true));
		L.Set(W);
		return L;
	}
}

float Width(const FKey& Key, float Height, float Scale)
{
	return !Picture(Key).IsNone() ? Height : FMath::Max(Height, CapWords(Key, Height).Measure(Scale).X + Height * 0.55f);
}

float Paint(const FWowPen& Pen, const FKey& Key, FVector2f At, float Height, float Alpha, int32 Up)
{
	const FName Shape = Picture(Key);
	if (!Shape.IsNone())
	{
		Pen.Icon(Shape, At + FVector2f(Height, Height) * 0.5f, Height, WowUi::Fade(WowUi::Colour::Sand, Alpha), Up, true);
		return Height;
	}
	const float W = Width(Key, Height, Pen.Geo.Scale);
	const FString Name = Key.GetFName().ToString();
	const bool bFace = Name.StartsWith(TEXT("Gamepad_FaceButton"));
	const float Radius = bFace ? Height * 0.5f : Height * 0.2f;
	if (bFace)
	{
		// The gamepad's four, in the colours a hand knows them by.
		const uint32 Tint = Key == EKeys::Gamepad_FaceButton_Bottom ? 0x7CC36A : Key == EKeys::Gamepad_FaceButton_Right ? 0xD9614E : Key == EKeys::Gamepad_FaceButton_Left ? 0x5B93D6 : 0xE2B84B;
		Pen.Box(At, {W, Height}, WowUi::Fade(WowUi::Rgb(0x101614), 0.92f * Alpha), WowUi::Round(Radius), Up);
		Pen.Box(At, {W, Height}, FLinearColor(1.f, 1.f, 1.f, Alpha), WowUi::Frame(Radius, FMath::Max(1.5f, Height * 0.06f), WowUi::Rgb(Tint)), Up);
		Pen.Text(CapWords(Key, Height), At + FVector2f(W, Height) * 0.5f, WowUi::Fade(WowUi::Rgb(Tint), Alpha), {0.5f, 0.5f}, Up, false);
		return W;
	}
	// A key: a light cap over its darker side.
	Pen.Box(At, {W, Height}, WowUi::Fade(WowUi::Rgb(0x8C826C), Alpha), WowUi::Round(Radius), Up);
	Pen.Box(At, {W, Height - FMath::Max(1.5f, Height * 0.1f)}, WowUi::Fade(WowUi::Rgb(0xEFE6D2), Alpha), WowUi::Round(Radius), Up);
	Pen.Text(CapWords(Key, Height), At + FVector2f(W, Height * 0.92f) * 0.5f, WowUi::Fade(WowUi::Rgb(0x1A1F1C), Alpha), {0.5f, 0.5f}, Up, false);
	return W;
}

}  // namespace WowKey

void WowUi::Crosshair(const FWowPen& Pen, FVector2f Middle, float Open, float Alpha, int32 Up)
{
	const UWowUserSettings& S = UWowUserSettings::Get();
	const FLinearColor C = Fade(UWowUserSettings::CrosshairTint(S.CrosshairColour), Alpha);
	const FLinearColor Dark(0.f, 0.f, 0.f, 0.55f * Alpha);
	const float K = S.CrosshairSize;
	const float Long = 11.f * K, Thick = FMath::Max(2.f, 2.2f * K);
	Open = FMath::Max(Open, 4.f * K);
	// A dark edge of a pixel round every part: seen on the sky and on the sand alike.
	const auto Bar = [&](FVector2f At, FVector2f Extent) {
		Pen.Box(Middle + At - FVector2f(1.f, 1.f), Extent + FVector2f(2.f, 2.f), Dark, nullptr, Up);
		Pen.Box(Middle + At, Extent, C, nullptr, Up + 1);
	};
	const auto Spot = [&]() {
		const float R = 2.2f * K;
		Pen.Box(Middle - FVector2f(R + 1.f, R + 1.f), FVector2f(R + 1.f, R + 1.f) * 2.f, Dark, Round(R + 1.f), Up);
		Pen.Box(Middle - FVector2f(R, R), FVector2f(R, R) * 2.f, C, Round(R), Up + 1);
	};
	const float H = Thick * 0.5f;
	switch (S.Crosshair)
	{
	case EWowCrosshair::CrossDot:
		Spot();
		[[fallthrough]];
	case EWowCrosshair::Cross:
		Bar({-Open - Long, -H}, {Long, Thick});
		Bar({Open, -H}, {Long, Thick});
		Bar({-H, -Open - Long}, {Thick, Long});
		Bar({-H, Open}, {Thick, Long});
		break;
	case EWowCrosshair::Circle:
	{
		const float R = Open + 5.f * K;
		Pen.Box(Middle - FVector2f(R + 1.f, R + 1.f), FVector2f(R + 1.f, R + 1.f) * 2.f, FLinearColor(1.f, 1.f, 1.f, 0.55f * Alpha), Frame(R + 1.f, Thick + 2.f, FLinearColor::Black), Up);
		TArray<FVector2f> Ring;
		for (int32 I = 0; I <= 32; ++I)
		{
			const float A = UE_TWO_PI * I / 32.f;
			Ring.Add(Middle + FVector2f(FMath::Cos(A), FMath::Sin(A)) * R);
		}
		Pen.Line(Ring, C, Thick, Up + 1);
		Spot();
		break;
	}
	case EWowCrosshair::Dot:
		Spot();
		break;
	default:
	{
		// The four corners of a square.
		const float R = Open + 4.f * K, L = 8.f * K;
		for (const FVector2f& W : {FVector2f(-1.f, -1.f), FVector2f(1.f, -1.f), FVector2f(-1.f, 1.f), FVector2f(1.f, 1.f)})
		{
			Bar({W.X < 0.f ? -R : R - L, W.Y * R - H}, {L, Thick});
			Bar({W.X * R - H, W.Y < 0.f ? -R : R - L}, {Thick, L});
		}
		Spot();
		break;
	}
	}
}
