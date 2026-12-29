// The phone's controls over the match: takes every finger on the glass (each captured by itself, so two
// to ten work at once), gives them to the hands (Player/WowHands.h, whose rules are Wow::Touch), and draws
// the stick, the buttons and what lies in reach. It draws and carries; it decides nothing.
#pragma once

#include "CoreMinimal.h"
#include "UI/WowGlass.h"
#include "Widgets/SLeafWidget.h"

class UWowHands;

class SWowTouchLayer : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SWowTouchLayer) {}
		SLATE_ARGUMENT(UWowHands*, Hands)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(1280.0, 720.0); }
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Cull, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool bEnabled) const override;

	virtual FReply OnTouchStarted(const FGeometry& Geo, const FPointerEvent& E) override;
	virtual FReply OnTouchMoved(const FGeometry& Geo, const FPointerEvent& E) override;
	virtual FReply OnTouchFirstMove(const FGeometry& Geo, const FPointerEvent& E) override { return OnTouchMoved(Geo, E); }
	virtual FReply OnTouchEnded(const FGeometry& Geo, const FPointerEvent& E) override;
	virtual void OnMouseCaptureLost(const FCaptureLostEvent& E) override;
	virtual bool SupportsKeyboardFocus() const override { return false; }

private:
	bool IsOn() const;
	// The rows of what lies in reach, in the glass's units.
	FBox2f RowAt(int32 Index, float Width) const;

	TWeakObjectPtr<UWowHands> Hands;
	mutable TArray<FWowGlassText> Names;
	mutable TArray<FWowGlassText> Amounts;
	mutable FWowGlassText Say{34.f, true};
};
