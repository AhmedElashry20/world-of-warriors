#include "UI/WowBriefing.h"

#include "AI/WowCoverMap.h"
#include "Core/WowConvert.h"
#include "Engine/FontFace.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "Fonts/CompositeFont.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Internationalization/StringTableCore.h"
#include "Internationalization/StringTableRegistry.h"
#include "Kismet/GameplayStatics.h"
#include "Player/WowHands.h"
#include "Player/WowPlayerController.h"
#include "Styling/CoreStyle.h"
#include "UI/WowHudGlass.h"
#include "UI/WowStyle.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SCompoundWidget.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"
#include "World/WowPlane.h"
#include "World/WowPlayArea.h"

// (Named: the module's files are compiled several in one.)
namespace WowBriefingPage
{
	const FName WordsTable(TEXT("WowStrings"));
	const FLinearColor Sand = FLinearColor::FromSRGBColor(FColor(0xF1, 0xE7, 0xD3));
	const FLinearColor Dim = FLinearColor::FromSRGBColor(FColor(0xB9, 0xAE, 0x98));
	const FLinearColor Brass = FLinearColor::FromSRGBColor(FColor(0xC5, 0x9A, 0x4E));
	const FLinearColor Leaf = FLinearColor::FromSRGBColor(FColor(0x6F, 0xBF, 0x8B));
	const FLinearColor Red = FLinearColor::FromSRGBColor(FColor(0xD8, 0x59, 0x4A));
	constexpr int32 Lines = 4;         // of the radio at once
	constexpr double Spoken = 5.5;     // seconds a line stays
	constexpr double Between = 0.45;   // seconds between two lines of the briefing
	constexpr double After = 2.4;      // seconds the briefing stays once they move out

	bool HasWords(const FString& Key)
	{
		const FStringTableConstPtr Table = FStringTableRegistry::Get().FindStringTable(WordsTable);
		return Table.IsValid() && Table->FindEntry(Key).IsValid();
	}

	FText Str(const FString& Key)
	{
		return HasWords(Key) ? FText::FromStringTable(WordsTable, Key) : FText::GetEmpty();
	}

	bool IsArabic()
	{
		return FInternationalization::Get().GetCurrentLanguage()->GetTwoLetterISOLanguageName() == TEXT("ar");
	}

	// The interface's own typeface where it has been brought in (Tools/import_ui.py), else the engine's.
	FSlateFontInfo Face(float Size, bool bBold)
	{
		static TSharedPtr<const FCompositeFont> Made;
		static bool bAsked = false;
		if (!bAsked)
		{
			bAsked = true;
			UFontFace* Kept[2] = {LoadObject<UFontFace>(nullptr, TEXT("/Game/UI/Fonts/PlexArabic_Regular.PlexArabic_Regular"), nullptr, LOAD_NoWarn | LOAD_Quiet),
				LoadObject<UFontFace>(nullptr, TEXT("/Game/UI/Fonts/PlexArabic_Bold.PlexArabic_Bold"), nullptr, LOAD_NoWarn | LOAD_Quiet)};
			if (Kept[0] && Kept[1])
			{
				TSharedRef<FStandaloneCompositeFont> Font = MakeShared<FStandaloneCompositeFont>();
				for (int32 I = 0; I < 2; ++I)
				{
					FTypefaceEntry& Entry = Font->DefaultTypeface.Fonts.AddDefaulted_GetRef();
					Entry.Name = I == 0 ? TEXT("Regular") : TEXT("Bold");
					Kept[I]->AddToRoot();
					Entry.Font = FFontData(Kept[I]);
				}
				Made = Font;
			}
		}
		return Made ? FSlateFontInfo(Made, Size, bBold ? FName("Bold") : FName("Regular")) : FCoreStyle::GetDefaultFontStyle(bBold ? "Bold" : "Regular", FMath::RoundToInt(Size * 0.8f));
	}

	FText TwoNumbers(int32 A, int32 B)
	{
		return WowUi::InDigits(FString::Printf(TEXT("%02d:%02d"), A, B));
	}

	float Smooth(double T)
	{
		const float X = static_cast<float>(FMath::Clamp(T, 0.0, 1.0));
		return X * X * (3.f - 2.f * X);
	}
}

class SWowBriefing : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SWowBriefing) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&)
	{
		SetVisibility(EVisibility::HitTestInvisible);
		// (Everything on the other side in Arabic.)
		SetFlowDirectionPreference(EFlowDirectionPreference::Culture);
		const auto Line = [this](TSharedPtr<STextBlock>& Out, float Size, bool bBold, const FLinearColor& C) {
			return SAssignNew(Out, STextBlock)
				.Font(WowBriefingPage::Face(Size, bBold))
				.ColorAndOpacity(C)
				.ShadowOffset(FVector2D(1.3, 1.6))
				.ShadowColorAndOpacity(FLinearColor(0.f, 0.f, 0.f, 0.75f))
				.WrapTextAt(520.f)
				.RenderOpacity(0.f);
		};
		TSharedPtr<SVerticalBox> Said;
		ChildSlot
		[
			SNew(SOverlay)
			+ SOverlay::Slot().Expose(BriefSlot).HAlign(HAlign_Left).VAlign(VAlign_Bottom).Padding(44.f, 0.f, 44.f, 250.f)
			[
				SAssignNew(BriefBox, SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth().Padding(0.f, 6.f, 16.f, 4.f)
				[
					// (A bar at the side reading starts at.)
					SNew(SBox).WidthOverride(4.f)
					[
						SNew(SImage).Image(FCoreStyle::Get().GetBrush("WhiteBrush")).ColorAndOpacity(WowBriefingPage::Brass)
					]
				]
				+ SHorizontalBox::Slot().AutoWidth()
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().AutoHeight()[Line(Brief[0], 22.f, true, WowBriefingPage::Brass)]
					+ SVerticalBox::Slot().AutoHeight()[Line(Brief[1], 46.f, true, WowBriefingPage::Sand)]
					+ SVerticalBox::Slot().AutoHeight()[Line(Brief[2], 23.f, false, WowBriefingPage::Sand)]
					+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 8.f, 0.f, 0.f)[Line(Brief[3], 21.f, false, WowBriefingPage::Dim)]
				]
			]
			+ SOverlay::Slot().Expose(ChiefSlot).HAlign(HAlign_Center).VAlign(VAlign_Bottom).Padding(0.f, 0.f, 0.f, 150.f)
			[
				SAssignNew(ChiefBox, SBorder)
				.BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
				.BorderBackgroundColor(FLinearColor(0.004f, 0.006f, 0.005f, 0.55f))
				.Padding(FMargin(26.f, 10.f, 26.f, 14.f))
				.RenderOpacity(0.f)
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Center)
					[
						SAssignNew(ChiefName, STextBlock).Font(WowBriefingPage::Face(19.f, true)).ColorAndOpacity(WowBriefingPage::Brass)
					]
					+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Center)
					[
						SAssignNew(ChiefLine, STextBlock).Font(WowBriefingPage::Face(28.f, false)).ColorAndOpacity(WowBriefingPage::Sand)
						.Justification(ETextJustify::Center).WrapTextAt(1240.f)
					]
				]
			]
			+ SOverlay::Slot().Expose(SaidSlot).HAlign(HAlign_Left).VAlign(VAlign_Center).Padding(30.f, 0.f, 30.f, 60.f)
			[
				SAssignNew(Said, SVerticalBox)
			]
		];
		BriefBox->SetRenderOpacity(0.f);
		for (int32 I = 0; I < WowBriefingPage::Lines; ++I)
		{
			Said->AddSlot().AutoHeight().Padding(0.f, 3.f)
			[
				SAssignNew(Plates[I], SBorder)
				.BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
				.BorderBackgroundColor(FLinearColor(0.004f, 0.006f, 0.005f, 0.5f))
				.Padding(FMargin(12.f, 5.f))
				.RenderOpacity(0.f)
				[
					SAssignNew(Radio[I], STextBlock).Font(WowBriefingPage::Face(19.f, false)).ColorAndOpacity(WowBriefingPage::Sand).WrapTextAt(520.f)
				]
			];
		}
	}

	// By fingers: both at the top, beside the small map; everywhere else on that side is a button's.
	void Fingers(bool bNow)
	{
		if (bNow == bFingers)
		{
			return;
		}
		bFingers = bNow;
		// (The small map is at the left in either language; what is said starts at the right in Arabic.)
		const EHorizontalAlignment Side = bNow && FInternationalization::Get().GetCurrentCulture()->IsRightToLeft() ? HAlign_Right : HAlign_Left;
		BriefSlot->SetHorizontalAlignment(Side);
		BriefSlot->SetVerticalAlignment(bNow ? VAlign_Top : VAlign_Bottom);
		BriefSlot->SetPadding(bNow ? FMargin(310.f, 24.f, 310.f, 0.f) : FMargin(44.f, 0.f, 44.f, 250.f));
		// (What the radio says: in the middle under the clock, above where the eye aims.)
		SaidSlot->SetHorizontalAlignment(bNow ? HAlign_Center : HAlign_Left);
		SaidSlot->SetVerticalAlignment(bNow ? VAlign_Top : VAlign_Center);
		SaidSlot->SetPadding(bNow ? FMargin(0.f, 150.f, 0.f, 0.f) : FMargin(30.f, 0.f, 30.f, 60.f));
		// (The commander's words there too: the bottom is the thumbs'.)
		ChiefSlot->SetVerticalAlignment(bNow ? VAlign_Top : VAlign_Bottom);
		ChiefSlot->SetPadding(bNow ? FMargin(0.f, 150.f, 0.f, 0.f) : FMargin(0.f, 0.f, 0.f, 150.f));
	}

	// What the commander says now (empty: nothing, the last of it fades).
	void Command(const FText& Text, float DeltaTime)
	{
		const bool bNew = !Text.IsEmpty() && !Text.EqualTo(ChiefSays);
		if (bNew)
		{
			ChiefSays = Text;
			ChiefName->SetText(WowBriefingPage::Str(TEXT("chief.name")));
			ChiefLine->SetText(Text);
			ChiefIn = FMath::Min(ChiefIn, 0.35f);
		}
		ChiefIn = FMath::FInterpConstantTo(ChiefIn, Text.IsEmpty() ? 0.f : 1.f, DeltaTime, 4.f);
		ChiefBox->SetRenderOpacity(ChiefIn);
	}

	void ShowBrief(const FText& Mode, const FText& Place, const FText& Where, const FText& Order, double Now)
	{
		const FText* Text[4] = {&Mode, &Place, &Where, &Order};
		for (int32 I = 0; I < 4; ++I)
		{
			Brief[I]->SetText(*Text[I]);
			Brief[I]->SetVisibility(Text[I]->IsEmpty() ? EVisibility::Collapsed : EVisibility::HitTestInvisible);
		}
		BriefFrom = Now;
		BriefTill = 1.0e12;
	}

	void EndBrief(double Now) { BriefTill = FMath::Min(BriefTill, Now + WowBriefingPage::After); }

	void AddLine(const FText& Text, uint8 Tone, double Now)
	{
		// The newest at the bottom; the others move up.
		for (int32 I = 0; I + 1 < WowBriefingPage::Lines; ++I)
		{
			Told[I] = Told[I + 1];
		}
		Told[WowBriefingPage::Lines - 1] = {Text, Tone == 1 ? WowBriefingPage::Leaf : (Tone == 2 ? WowBriefingPage::Red : WowBriefingPage::Sand), Now};
		for (int32 I = 0; I < WowBriefingPage::Lines; ++I)
		{
			Radio[I]->SetText(Told[I].Text);
			Radio[I]->SetColorAndOpacity(Told[I].Colour);
		}
	}

	void Step(double Now)
	{
		const double For = Now - BriefFrom;
		const float Out = 1.f - WowBriefingPage::Smooth((Now - BriefTill) / 0.8);
		BriefBox->SetRenderOpacity(BriefFrom < 0.0 ? 0.f : Out);
		for (int32 I = 0; I < 4; ++I)
		{
			Brief[I]->SetRenderOpacity(WowBriefingPage::Smooth((For - 0.5 - WowBriefingPage::Between * I) / 0.5));
		}
		for (int32 I = 0; I < WowBriefingPage::Lines; ++I)
		{
			const double T = Now - Told[I].At;
			Plates[I]->SetRenderOpacity(WowBriefingPage::Smooth(T / 0.18) * (1.f - WowBriefingPage::Smooth((T - WowBriefingPage::Spoken) / 0.7)));
		}
	}

private:
	SOverlay::FOverlaySlot* BriefSlot = nullptr;
	SOverlay::FOverlaySlot* SaidSlot = nullptr;
	SOverlay::FOverlaySlot* ChiefSlot = nullptr;
	TSharedPtr<SBorder> ChiefBox;
	TSharedPtr<STextBlock> ChiefName;
	TSharedPtr<STextBlock> ChiefLine;
	FText ChiefSays;
	float ChiefIn = 0.f;
	bool bFingers = false;
	TSharedPtr<SHorizontalBox> BriefBox;
	TSharedPtr<STextBlock> Brief[4];
	TSharedPtr<SBorder> Plates[WowBriefingPage::Lines];
	TSharedPtr<STextBlock> Radio[WowBriefingPage::Lines];
	struct FTold
	{
		FText Text;
		FLinearColor Colour = FLinearColor::White;
		double At = -100.0;
	};
	FTold Told[WowBriefingPage::Lines];
	double BriefFrom = -1.0;
	double BriefTill = 0.0;
};

bool UWowBriefingSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	const UWorld* World = Cast<UWorld>(Outer);
	return Super::ShouldCreateSubsystem(Outer) && World && World->IsGameWorld() && !IsRunningDedicatedServer();
}

TStatId UWowBriefingSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowBriefingSubsystem, STATGROUP_Tickables);
}

void UWowBriefingSubsystem::Deinitialize()
{
	if (AWowGameState* GS = Heard.Get())
	{
		GS->OnRadio.Remove(Ear);
	}
	if (Page)
	{
		if (UGameViewportClient* Viewport = GetWorld() ? GetWorld()->GetGameViewport() : nullptr)
		{
			Viewport->RemoveViewportWidgetContent(Page.ToSharedRef());
		}
		Page.Reset();
	}
	Super::Deinitialize();
}

FText UWowBriefingSubsystem::Words(const FWowRadioCall& Call, const AWowGameState& GS)
{
	if (!WowBriefingPage::HasWords(Call.Key.ToString()))
	{
		return FText::GetEmpty();
	}
	// The place it is about, by its own name.
	const bool bAr = WowBriefingPage::IsArabic();
	FString Place;
	if (GS.Flags.IsValidIndex(Call.Place))
	{
		Place = bAr ? GS.Flags[Call.Place].NameAr : GS.Flags[Call.Place].NameEn;
	}
	else if (GS.HardpointRadius > 0.f)
	{
		const bool bNext = FVector::Dist2D(Call.At, GS.HardpointNext) < FVector::Dist2D(Call.At, GS.HardpointCentre);
		Place = bAr ? (bNext ? GS.HardpointNextAr : GS.HardpointAr) : (bNext ? GS.HardpointNextEn : GS.HardpointEn);
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("place"), FText::FromString(Place));
	FString Key = Call.Key.ToString();
	if (Place.IsEmpty() && WowBriefingPage::Str(Key).ToString().Contains(TEXT("{place}")))
	{
		// No place of the match's own there: which way from him, and how far. Else nothing worth saying.
		const APlayerController* PC = GetWorld()->GetFirstPlayerController();
		const APawn* Me = PC ? PC->GetPawn() : nullptr;
		Key += TEXT("_way");
		if (!Me || Call.At.IsNearlyZero() || !WowBriefingPage::HasWords(Key))
		{
			return FText::GetEmpty();
		}
		const FVector Off = FVector(Call.At) - Me->GetActorLocation();
		const int32 Way = (FMath::RoundToInt(FMath::RadiansToDegrees(FMath::Atan2(Off.Y, Off.X)) / 45.0) + 8) % 8;
		Args.Add(TEXT("way"), WowBriefingPage::Str(FString::Printf(TEXT("radio.way_%d"), Way)));
		Args.Add(TEXT("metres"), WowUi::Number(FMath::Max(10, FMath::RoundToInt(Off.Size2D() / 1000.0) * 10)));
	}
	const FText Said = FText::Format(WowBriefingPage::Str(Key), Args);
	const FText Who = Call.By ? WowHud::NameOf(Call.By->GetPlayerName()) : WowBriefingPage::Str(TEXT("radio.command"));
	return Who.IsEmpty() ? Said : FText::Format(INVTEXT("{0}: {1}"), Who, Said);
}

void UWowBriefingSubsystem::Say(const FWowRadioCall& Call)
{
	const AWowGameState* GS = Heard.Get();
	const FText Text = GS ? Words(Call, *GS) : FText::GetEmpty();
	if (Page && !Text.IsEmpty())
	{
		Page->AddLine(Text, Call.Tone, GetWorld()->GetRealTimeSeconds());
	}
}

void UWowBriefingSubsystem::Brief(const AWowGameState& GS)
{
	const bool bAr = WowBriefingPage::IsArabic();
	FString Place = bAr ? GS.PlaceAr : GS.PlaceEn;
	FString City;
	if (const AWowCoverMap* Map = AWowCoverMap::In(GetWorld(), false))
	{
		City = bAr ? Map->CityAr : Map->CityEn;
	}
	const double Clock = Hour(GS);
	const int32 Minutes = FMath::RoundToInt(Clock * 60.0) % (24 * 60);
	const FText Time = Clock >= 0.0 ? WowBriefingPage::TwoNumbers(Minutes / 60, Minutes % 60) : FText::GetEmpty();
	Page->ShowBrief(WowBriefingPage::Str(GS.ModeKey.ToString()), FText::FromString(Place),
		City.IsEmpty() ? Time : Time.IsEmpty() ? FText::FromString(City) : FText::Format(INVTEXT("{0}  \u2022  {1}"), FText::FromString(City), Time),
		WowBriefingPage::Str(GS.OrderKey.ToString()), GetWorld()->GetRealTimeSeconds());
}

double UWowBriefingSubsystem::Hour(const AWowGameState& GS) const
{
	// (Below nought: the match has the map's own light, whose hour nobody named.)
	static const Wow::Balance Rules;
	return GS.MatchHour >= 0.f ? GS.MatchHour : GS.HourNow(Rules);
}

FText UWowBriefingSubsystem::Command(const AWowGameState& GS) const
{
	using namespace Wow::Drop;
	const AWowPlane* Plane = AWowPlane::In(GetWorld());
	double Into = 0.0;
	const Talk::Line Now = Plane ? Plane->Says(Into) : Talk::Nothing;
	// (Each line up a little before the next, so that one is seen to follow another.)
	if (Now == Talk::Nothing || Into > Talk::Takes(Now) - 0.12)
	{
		return FText::GetEmpty();
	}
	switch (Now)
	{
	case Talk::Gather:
		return WowBriefingPage::Str(TEXT("chief.gather"));
	case Talk::Where:
	{
		// The place by its own name, and the city's; the city's alone where they are the same.
		const bool bAr = WowBriefingPage::IsArabic();
		const AWowCoverMap* Map = AWowCoverMap::In(GetWorld(), false);
		const FString City = Map ? (bAr ? Map->CityAr : Map->CityEn) : FString();
		const FString Place = bAr ? GS.PlaceAr : GS.PlaceEn;
		const bool bOne = City.IsEmpty() || Place.IsEmpty() || Place == City;
		if (bOne && City.IsEmpty() && Place.IsEmpty())
		{
			return FText::GetEmpty();
		}
		const double At = Hour(GS);
		const bool bNight = At >= 0.0 && (At < 5.0 || At >= 18.5);
		FFormatNamedArguments Args;
		Args.Add(TEXT("place"), FText::FromString(Place.IsEmpty() ? City : Place));
		Args.Add(TEXT("city"), FText::FromString(City));
		return FText::Format(WowBriefingPage::Str(FString(bNight ? TEXT("chief.where_night") : TEXT("chief.where")) + (bOne ? TEXT("_one") : TEXT(""))), Args);
	}
	case Talk::Ground:
	{
		const FString Own = TEXT("chief.at_") + UGameplayStatics::GetCurrentLevelName(GetWorld());
		return WowBriefingPage::Str(WowBriefingPage::HasWords(Own) ? Own : TEXT("chief.at"));
	}
	case Talk::Job:
		return WowBriefingPage::Str(FString::Printf(TEXT("chief.job_%d"), Plane->Job()));
	case Talk::Storm:
		return WowBriefingPage::Str(TEXT("chief.storm"));
	default:
		return WowBriefingPage::Str(TEXT("chief.go"));
	}
}

void UWowBriefingSubsystem::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	UGameViewportClient* Viewport = GetWorld()->GetGameViewport();
	// (Life mode and the story have their own ways of saying things; behind the menu there is no mission.)
	if (!GS || !PC || PC->IsA<AWowMenuController>() || !PC->IsLocalController() || !Viewport || GS->bWorld || GS->StoryState >= 0)
	{
		return;
	}
	if (!Page)
	{
		Page = SNew(SWowBriefing);
		Viewport->AddViewportWidgetContent(Page.ToSharedRef(), 9);
	}
	if (Heard.Get() != GS)
	{
		Heard = GS;
		Ear = GS->OnRadio.AddUObject(this, &UWowBriefingSubsystem::Say);
	}
	const UWowHands* Hands = UWowHands::Of(PC);
	Page->Fingers(Hands && Hands->OnGlass());
	const bool bReady = GS->Phase == EWowMatchPhase::Warmup && GS->Round > 0 && !GS->ModeKey.IsNone();
	if (bReady && ToldRound != GS->Round)
	{
		ToldRound = GS->Round;
		bToldBefore = true;
		Brief(*GS);
	}
	else if (bToldBefore && GS->Phase != EWowMatchPhase::Warmup)
	{
		bToldBefore = false;
		Page->EndBrief(GetWorld()->GetRealTimeSeconds());
	}
	const AWowPlane* Plane = AWowPlane::In(GetWorld());
	double Into = 0.0;
	if (bToldBefore && Plane && Plane->Says(Into) >= Wow::Drop::Talk::Ground)
	{
		// (He has said where: the card of it goes, the words need the room.)
		bToldBefore = false;
		Page->EndBrief(GetWorld()->GetRealTimeSeconds());
	}
	Page->Command(Command(*GS), DeltaTime);
	Page->Step(GetWorld()->GetRealTimeSeconds());
	// (Not over the score table, nor over how it ended.)
	const AWowPlayerController* Own = Cast<AWowPlayerController>(PC);
	Page->SetRenderOpacity(GS->Phase == EWowMatchPhase::Results || (Own && Own->IsBoardOpen()) ? 0.f : 1.f);
}
