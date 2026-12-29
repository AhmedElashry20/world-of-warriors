// The pieces the menus are built of: a panel, a menu entry, a button, a picture tile, a tab, the rows of
// the settings (a choice, a slider, a switch, a key), a column that scrolls with what is chosen, the
// line of key prompts at the foot. Each paints itself with WowStyle and is moved to, pressed and
// changed alike by the mouse, the keyboard and the gamepad: what the mouse touches is what is chosen.
#pragma once

#include "CoreMinimal.h"
#include "UI/WowStyle.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Widgets/SCompoundWidget.h"
#include "Widgets/SLeafWidget.h"

class SScrollBox;
class STextBlock;
class SWowRow;

namespace WowUi
{
	TSharedRef<STextBlock> Words(TAttribute<FText> Text, float Size, bool bBold = false, FLinearColor Colour = Colour::Sand, bool bWrap = false);
	// Slate flows from the side the language is read from.
	void FollowLanguage(const TSharedRef<SWidget>& Root);
}

// ---- Something that can be chosen and pressed ----
class SWowItem : public SLeafWidget
{
public:
	TFunction<void()> OnPress;
	TFunction<void()> OnLit;       // the player moved to it
	TFunction<bool()> IsChosen;    // the one in use of its group
	FName PressSound = FName("click");
	// Off for a button over the match itself: a click must not leave Space, or the pad's A, pressing it again.
	bool bTakesKeys = true;

	virtual bool SupportsKeyboardFocus() const override { return bTakesKeys; }
	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override;
	virtual FReply OnMouseMove(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual void OnMouseLeave(const FPointerEvent& Event) override;
	virtual FReply OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnMouseButtonDoubleClick(const FGeometry& Geo, const FPointerEvent& Event) override { return OnMouseButtonDown(Geo, Event); }
	virtual FReply OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnTouchEnded(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event) override;
	virtual FReply OnFocusReceived(const FGeometry& Geo, const FFocusEvent& Event) override;
	virtual void OnFocusLost(const FFocusEvent& Event) override;
	virtual FNavigationReply OnNavigation(const FGeometry& Geo, const FNavigationEvent& Event) override;
	virtual const FSlateBrush* GetFocusBrush() const override { return nullptr; }
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override final;
	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(Wide, Tall); }

	float Wide = 320.f;
	float Tall = 60.f;

protected:
	virtual void Draw(const FWowPen& Pen) const = 0;
	// Pressed at a place of its own, or by the accept key (`Local` unset).
	virtual void Pressed(TOptional<FVector2f> Local);
	// Moved left (-1) or right (+1) on; true when that meant something to it.
	virtual bool Stepped(int32 /*Way*/) { return false; }
	bool IsActive() const { return IsEnabled(); }

	float Lit = 0.f;     // 0 .. 1: chosen by the player's hand
	float Held = 0.f;    // pressed down
	float On = 0.f;      // IsChosen
	bool bDown = false;
	bool bFirstTick = true;
};

// ---- An entry of the main list ----
class SWowEntry : public SWowItem
{
public:
	SLATE_BEGIN_ARGS(SWowEntry) {}
		SLATE_ARGUMENT(FName, Icon)
		SLATE_ARGUMENT(FText, Text)
		SLATE_ARGUMENT(TFunction<void()>, OnPress)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);

protected:
	virtual void Draw(const FWowPen& Pen) const override;
	FName Icon;
	FWowLabel Label{30.f, true};
};

// ---- A button in a box ----
class SWowButton : public SWowItem
{
public:
	enum class ELook : uint8 { Main, Plain, Danger };
	SLATE_BEGIN_ARGS(SWowButton) : _Look(ELook::Plain), _Width(280.f), _Height(60.f), _TextSize(22.f) {}
		SLATE_ARGUMENT(ELook, Look)
		SLATE_ARGUMENT(FName, Icon)
		SLATE_ATTRIBUTE(FText, Text)
		SLATE_ARGUMENT(float, Width)
		SLATE_ARGUMENT(float, Height)
		SLATE_ARGUMENT(float, TextSize)
		SLATE_ARGUMENT(TFunction<void()>, OnPress)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);

protected:
	virtual void Draw(const FWowPen& Pen) const override;
	ELook Look = ELook::Plain;
	FName Icon;
	TAttribute<FText> Text;
	mutable FWowLabel Label{22.f, true};
};

// ---- A picture that is chosen: a mode, a map ----
class SWowTile : public SWowItem
{
public:
	SLATE_BEGIN_ARGS(SWowTile) : _Width(300.f), _Height(300.f), _Aspect(1.f) {}
		SLATE_ARGUMENT(FName, Picture)
		SLATE_ARGUMENT(FName, Icon)
		SLATE_ARGUMENT(FText, Text)
		SLATE_ARGUMENT(FText, Note)
		SLATE_ARGUMENT(FText, Caption)    // what pressing it does, small over its head
		SLATE_ARGUMENT(float, Width)
		SLATE_ARGUMENT(float, Height)
		SLATE_ARGUMENT(float, Aspect)     // the picture's own (width by height)
		SLATE_ARGUMENT(TFunction<void()>, OnPress)
		SLATE_ARGUMENT(TFunction<bool()>, IsChosen)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);

protected:
	virtual void Draw(const FWowPen& Pen) const override;
	FName Picture;
	FName Icon;
	float Aspect = 1.f;
	mutable FWowLabel Label{26.f, true};
	mutable FWowLabel Note{17.f};
	mutable FWowLabel Caption{17.f, true};
};

// ---- One of a line of choices with a picture each: the hours, the squad, the tabs ----
class SWowChip : public SWowItem
{
public:
	SLATE_BEGIN_ARGS(SWowChip) : _Width(120.f), _Height(84.f), _bTab(false) {}
		SLATE_ARGUMENT(FName, Icon)
		SLATE_ARGUMENT(FText, Text)
		SLATE_ARGUMENT(float, Width)
		SLATE_ARGUMENT(float, Height)
		SLATE_ARGUMENT(bool, bTab)        // the icon beside the words, a line under the one chosen
		SLATE_ARGUMENT(TFunction<void()>, OnPress)
		SLATE_ARGUMENT(TFunction<bool()>, IsChosen)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);

protected:
	virtual void Draw(const FWowPen& Pen) const override;
	FName Icon;
	bool bTab = false;
	FWowLabel Label{18.f, true};
};

// ---- The settings' rows ----
class SWowRow : public SWowItem
{
public:
	FText Hint;
	FText Name;
	// Something of its own drawn in the page's side panel while it is chosen ("crosshair", "keys").
	FName Preview;

protected:
	void Set(const FText& InName, const FText& InHint);
	virtual void Draw(const FWowPen& Pen) const override final;
	virtual void Value(const FWowPen& Pen, float X, float W) const = 0;  // the value's place
	void Arrow(const FWowPen& Pen, float X, bool bRightward, bool bCan) const;
	FWowLabel Label{21.f};
	static constexpr float ValueWide = 440.f;
	static constexpr float ArrowWide = 46.f;
};

class SWowChoiceRow : public SWowRow
{
public:
	SLATE_BEGIN_ARGS(SWowChoiceRow) : _bLoops(false) {}
		SLATE_ARGUMENT(FText, Name)
		SLATE_ARGUMENT(FText, Hint)
		SLATE_ARGUMENT(TFunction<int32()>, Count)
		SLATE_ARGUMENT(TFunction<FText(int32)>, NameOf)
		SLATE_ARGUMENT(TFunction<FLinearColor(int32)>, TintOf)
		SLATE_ARGUMENT(TFunction<int32()>, Get)         // below 0: none of them ("custom")
		SLATE_ARGUMENT(TFunction<void(int32)>, Set)
		SLATE_ARGUMENT(bool, bLoops)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);

protected:
	virtual void Value(const FWowPen& Pen, float X, float W) const override;
	virtual void Pressed(TOptional<FVector2f> Local) override;
	virtual bool Stepped(int32 Way) override;
	TFunction<int32()> Count;
	TFunction<FText(int32)> NameOf;
	TFunction<FLinearColor(int32)> TintOf;
	TFunction<int32()> Get;
	TFunction<void(int32)> SetTo;
	bool bLoops = false;
	mutable FWowLabel Shown{20.f, true};
	mutable float Slide = 0.f;
};

class SWowSwitchRow : public SWowRow
{
public:
	SLATE_BEGIN_ARGS(SWowSwitchRow) {}
		SLATE_ARGUMENT(FText, Name)
		SLATE_ARGUMENT(FText, Hint)
		SLATE_ARGUMENT(TFunction<bool()>, Get)
		SLATE_ARGUMENT(TFunction<void(bool)>, Set)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override;

protected:
	virtual void Value(const FWowPen& Pen, float X, float W) const override;
	virtual void Pressed(TOptional<FVector2f> Local) override;
	virtual bool Stepped(int32 Way) override;
	TFunction<bool()> Get;
	TFunction<void(bool)> SetTo;
	mutable FWowLabel Shown{18.f};
	float Knob = 0.f;
};

class SWowSliderRow : public SWowRow
{
public:
	SLATE_BEGIN_ARGS(SWowSliderRow) : _Min(0.f), _Max(1.f), _Step(0.05f) {}
		SLATE_ARGUMENT(FText, Name)
		SLATE_ARGUMENT(FText, Hint)
		SLATE_ARGUMENT(float, Min)
		SLATE_ARGUMENT(float, Max)
		SLATE_ARGUMENT(float, Step)
		SLATE_ARGUMENT(TFunction<float()>, Get)
		SLATE_ARGUMENT(TFunction<void(float)>, Set)
		SLATE_ARGUMENT(TFunction<FText(float)>, Shown)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual FReply OnMouseMove(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& Event) override;

protected:
	virtual void Value(const FWowPen& Pen, float X, float W) const override;
	virtual void Pressed(TOptional<FVector2f>) override {}
	virtual bool Stepped(int32 Way) override;
	void Drag(const FGeometry& Geo, const FPointerEvent& Event);
	void Put(float V);
	float Min = 0.f, Max = 1.f, Step = 0.05f;
	TFunction<float()> Get;
	TFunction<void(float)> SetTo;
	TFunction<FText(float)> Said;
	mutable FWowLabel Shown{20.f, true};
	bool bDragging = false;
	static constexpr float NumberWide = 92.f;
};

// An action's keys: one on the keyboard or mouse, one on the gamepad; pressed, it listens for the new one.
class SWowKeyRow : public SWowRow
{
public:
	struct FPlace
	{
		FString Slot;      // Wow::Keys::Slot::Id, empty: none here
		bool bPad = false;
	};
	SLATE_BEGIN_ARGS(SWowKeyRow) {}
		SLATE_ARGUMENT(FText, Name)
		SLATE_ARGUMENT(FText, Hint)
		SLATE_ARGUMENT(TArray<FPlace>, Places)
		SLATE_ARGUMENT(TFunction<FKey(const FString&)>, KeyOf)
		SLATE_ARGUMENT(TFunction<void(const FString&, const FKey&)>, Bind)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	bool IsListening() const { return bListening; }
	virtual FReply OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event) override;
	virtual FReply OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnMouseWheel(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual void OnFocusLost(const FFocusEvent& Event) override;

protected:
	virtual void Value(const FWowPen& Pen, float X, float W) const override;
	virtual void Pressed(TOptional<FVector2f> Local) override;
	virtual bool Stepped(int32 Way) override;
	bool Take(const FKey& Key);
	TArray<FPlace> Places;
	TFunction<FKey(const FString&)> KeyOf;
	TFunction<void(const FString&, const FKey&)> Bind;
	int32 Picked = 0;
	bool bListening = false;
	FWowLabel Press{18.f, true};
};

// ---- A column of things to choose, that scrolls to the one chosen ----
class SWowColumn : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SWowColumn) {}
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	void Clear();
	void Add(const TSharedRef<SWidget>& Item, bool bCanChoose = true, float Gap = 6.f);
	TSharedPtr<SWidget> First() const { return Items.Num() > 0 ? Items[0].Pin() : nullptr; }
	virtual FNavigationReply OnNavigation(const FGeometry& Geo, const FNavigationEvent& Event) override;

private:
	TSharedPtr<SWidget> Beside(EUINavigation Way);
	TSharedPtr<SScrollBox> Scroll;
	TArray<TWeakPtr<SWidget>> Items;
};

// ---- A panel: dark, its corners round, the star pattern faint in it, a brass hair along its top ----
class SWowPanel : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SWowPanel) : _Padding(FMargin(28.f)), _Shade(0.9f), _bPattern(true) {}
		SLATE_ARGUMENT(FMargin, Padding)
		SLATE_ARGUMENT(float, Shade)
		SLATE_ARGUMENT(bool, bPattern)
		SLATE_DEFAULT_SLOT(FArguments, Content)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override;

private:
	float Shade = 0.9f;
	bool bPattern = true;
};

// ---- A picture filling its place, cut to it ----
class SWowPicture : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SWowPicture) : _Aspect(0.f), _Tint(FLinearColor::White), _Radius(0.f), _Extent(FVector2D(100.0, 100.0)), _bWhole(false) {}
		SLATE_ATTRIBUTE(FName, Picture)
		SLATE_ARGUMENT(float, Aspect)     // the picture's own (0: its texture's)
		SLATE_ATTRIBUTE(FLinearColor, Tint)
		SLATE_ARGUMENT(float, Radius)
		SLATE_ARGUMENT(FVector2D, Extent)
		SLATE_ARGUMENT(bool, bWhole)      // all of it seen, inside its place
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual FVector2D ComputeDesiredSize(float) const override { return Extent; }
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override;

private:
	TAttribute<FName> Picture;
	TAttribute<FLinearColor> Tint;
	float Aspect = 0.f;
	float Radius = 0.f;
	FVector2D Extent;
	bool bWhole = false;
};

// A widget that is only its painting, given as a function (`Now`: seconds, for motion).
class SWowDrawing : public SLeafWidget
{
public:
	using FDraw = TFunction<void(const FWowPen& Pen, double Now)>;
	SLATE_BEGIN_ARGS(SWowDrawing) : _Extent(FVector2D(100.0, 100.0)) {}
		SLATE_ARGUMENT(FVector2D, Extent)
		SLATE_ARGUMENT(FDraw, Draw)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual FVector2D ComputeDesiredSize(float) const override { return Extent; }
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override;

private:
	FVector2D Extent;
	FDraw Draw;
};

// ---- The keys and what they do here ----
struct FWowPrompt
{
	FKey Key;
	FKey Pad;
	FText Does;
};

class SWowPrompts : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SWowPrompts) {}
		SLATE_ARGUMENT(TFunction<TArray<FWowPrompt>()>, Prompts)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args) { Prompts = Args._Prompts; SetCanTick(false); }
	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(600.0, 36.0); }
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override;

private:
	TFunction<TArray<FWowPrompt>()> Prompts;
	mutable TArray<FWowLabel> Labels;
};
