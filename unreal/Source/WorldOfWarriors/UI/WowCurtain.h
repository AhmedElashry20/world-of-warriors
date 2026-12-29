// What is over the screen while a map loads: the city's picture moving slowly, its name, the mode and
// the hour, a word of advice, and how far along it is.
#pragma once

#include "CoreMinimal.h"
#include "UI/WowStyle.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Widgets/SLeafWidget.h"

class SWowCurtain : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SWowCurtain) {}
		SLATE_ARGUMENT(FName, Picture)
		SLATE_ARGUMENT(FText, Title)
		SLATE_ARGUMENT(FText, Under)
		SLATE_ARGUMENT(FName, Icon)
		SLATE_ARGUMENT(bool, bAtOnce)      // whole from its first frame (the game's start)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);

	// How far along (0..1): the bar goes there smoothly and never back.
	void SetShare(float Now) { To = FMath::Max(To, Now); }
	void Lift() { bLifting = true; }
	bool IsUp() const { return Seen > 0.99f; }
	bool IsGone() const { return bLifting && Seen <= 0.01f; }

	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override;
	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(1920.0, 1080.0); }
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override;

	// One of the game's words of advice that hold for this version.
	static FText Tip();

private:
	FName Picture;
	FName Icon;
	FWowLabel Title{54.f, true};
	FWowLabel Under{20.f};
	FWowLabel TipHead{15.f, true};
	TArray<FWowLabel> TipLines;
	FWowLabel Loading{14.f, true};
	mutable FWowLabel Share{14.f, true};
	FString TipText;
	float Seen = 0.f;
	float At = 0.f;
	float To = 0.f;
	double Began = -1.0;
	double Clock = 0.0;
	bool bLifting = false;
};
