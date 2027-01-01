// The menus' pages: home, play, weapons, the soldier, the credits, and the pause menu's first page.
// The settings have a file of their own (UI/WowSettingsPage.cpp).
#include "UI/WowShell.h"

#include "Combat/WowWeaponComponent.h"
#include "Data/WowWeaponRow.h"
#include "Engine/DataTable.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "Game/WowUserSettings.h"
#include "HAL/PlatformMisc.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Misc/App.h"
#include "Misc/ConfigCacheIni.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Online/WowAccountSubsystem.h"
#include "Online/WowOnline.h"
#include "Online/WowPacks.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Styling/SlateTypes.h"
#include "UI/WowUiSubsystem.h"
#include "Widgets/Input/SEditableText.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SGridPanel.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

FName WowPages::GunSeen;

namespace
{
	using namespace WowUi;

	// A small heading over a group of choices.
	TSharedRef<SWidget> Heading(const TCHAR* Key)
	{
		return Words(Str(Key), 20.f, true, Colour::Brass);
	}

	FText HourName(FName Hour)
	{
		const FWowOffer* O = UWowUiSubsystem::Hours().FindByPredicate([Hour](const FWowOffer& H) { return H.Id == Hour; });
		return O ? Str(O->NameKey) : FText::GetEmpty();
	}

	FText MapName(FName Map)
	{
		const TArray<FWowOffer> All = UWowUiSubsystem::Maps();
		const FWowOffer* O = All.FindByPredicate([Map](const FWowOffer& M) { return M.Id == Map; });
		return O ? Str(O->NameKey) : FText::GetEmpty();
	}

	FText BotsName(int32 Level)
	{
		static const TCHAR* Keys[] = {TEXT("ui.bots.easy"), TEXT("ui.bots.normal"), TEXT("ui.bots.hard")};
		return Str(Keys[FMath::Clamp(Level, 0, 2)]);
	}

	FText SquadName(int32 N)
	{
		return Fill(TEXT("ui.squad.n"), {{TEXT("n"), Number(N)}});
	}

	// The last choice, brought back to what is there now.
	FWowMatchChoice LastChoice()
	{
		const UWowUserSettings& S = UWowUserSettings::Get();
		FWowMatchChoice C;
		C.Mode = UWowUiSubsystem::FindMode(S.LastMode) ? S.LastMode : UWowUiSubsystem::Modes()[0].Id;
		const TArray<FWowOffer> Maps = UWowUiSubsystem::Maps();
		C.Map = Maps.ContainsByPredicate([&S](const FWowOffer& M) { return M.Id == S.LastMap; }) || Maps.IsEmpty() ? S.LastMap : Maps[0].Id;
		C.Time = UWowUiSubsystem::Hours().ContainsByPredicate([&S](const FWowOffer& H) { return H.Id == S.LastTime; }) ? S.LastTime : FName("noon");
		C.Squad = UWowUiSubsystem::Squads().Contains(S.LastSquad) ? S.LastSquad : 4;
		C.Bots = FMath::Clamp(S.LastBots, 0, 2);
		const TArray<FWowOffer>& Missions = UWowUiSubsystem::Missions();
		C.Mission = Missions.ContainsByPredicate([&S](const FWowOffer& M) { return M.Id == S.LastMission; }) || Missions.IsEmpty() ? S.LastMission : Missions[0].Id;
		return C;
	}

	void KeepChoice(const FWowMatchChoice& C)
	{
		if (UWowUserSettings* S = UWowUserSettings::Mutable())
		{
			S->LastMode = C.Mode;
			S->LastMap = C.Map;
			S->LastTime = C.Time;
			S->LastSquad = C.Squad;
			S->LastBots = C.Bots;
			S->LastMission = C.Mission;
			S->Changed();
		}
	}

	const FWowOffer* MissionOf(const FWowMatchChoice& C)
	{
		return C.Mode == FName("story") ? UWowUiSubsystem::Missions().FindByPredicate([&C](const FWowOffer& M) { return M.Id == C.Mission; }) : nullptr;
	}

	// Where it is played, a mission's own place or the player's choice.
	FName PlaceOf(const FWowMatchChoice& C)
	{
		const FWowOffer* M = MissionOf(C);
		return M ? M->Level : C.Map;
	}

	// The match in a line: the place, the hour and, where they are the player's to choose, the sides.
	FText LineOf(const FWowMatchChoice& C)
	{
		if (const FWowOffer* M = MissionOf(C))
		{
			return FText::Format(INVTEXT("{0}  \u00B7  {1}"), Str(M->NameKey), MapName(M->Level));
		}
		if (C.Mode == FName("life"))
		{
			return MapName(C.Map);
		}
		if (C.Mode == FName("ffa"))
		{
			return FText::Format(INVTEXT("{0}  \u00B7  {1}  \u00B7  {2}"), MapName(C.Map), HourName(C.Time), BotsName(C.Bots));
		}
		return FText::Format(INVTEXT("{0}  \u00B7  {1}  \u00B7  {2}  \u00B7  {3}"), MapName(C.Map), HourName(C.Time), SquadName(C.Squad), BotsName(C.Bots));
	}

	void AskQuit(SWowShell& Shell)
	{
		SWowShell* S = &Shell;
		Shell.Ask(Str(TEXT("ui.quit.ask")), Str(TEXT("ui.quit.body")), Str(TEXT("menu.quit")), Str(TEXT("ui.stay")), [S]() {
			UKismetSystemLibrary::QuitGame(S->Owner(), S->Owner(), EQuitPreference::Quit, false);
		});
	}
}

// ---------------------------------------------------------------- Home

class SWowHome : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowHome) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		SWowShell* S = &Of;
		const TSharedRef<SVerticalBox> List = SNew(SVerticalBox);
		const auto Add = [this, &List](FName Icon, const TCHAR* Key, TFunction<void()> Do) {
			TSharedRef<SWowEntry> E = SNew(SWowEntry).Icon(Icon).Text(Str(Key)).OnPress(MoveTemp(Do));
			List->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)[E];
			if (!Start)
			{
				Start = E;
			}
		};
		Add("ui_play", TEXT("ui.home.play"), [S]() { S->Go(EWowPage::Play); });
		Add("ui_globe", TEXT("ui.home.together"), [S]() { S->Go(EWowPage::Together); });
		Add("wpn_assault_rifle", TEXT("ui.home.weapons"), [S]() { S->Go(EWowPage::Weapons); });
		Add("ui_soldier", TEXT("ui.home.soldier"), [S]() { S->Go(EWowPage::Soldier); });
		Add("star8", TEXT("lobby.shop"), [S]() { S->Go(EWowPage::Store); });
		Add("btn_settings", TEXT("menu.settings"), [S]() { S->Go(EWowPage::Settings); });
		Add("ui_credits", TEXT("ui.home.credits"), [S]() { S->Go(EWowPage::Credits); });
		Add("ui_quit", TEXT("menu.quit"), [S]() { AskQuit(*S); });

		// The match as it was last played: one press and it starts.
		const FWowMatchChoice Last = LastChoice();
		const FWowOffer* Mode = UWowUiSubsystem::FindMode(Last.Mode);
		const FWowOffer* Mission = MissionOf(Last);
		FString Version;
		GConfig->GetString(TEXT("/Script/EngineSettings.GeneralProjectSettings"), TEXT("ProjectVersion"), Version, GGameIni);
		TSharedRef<FWowLabel> Name = MakeShared<FWowLabel>(43.f, true), Motto = MakeShared<FWowLabel>(15.f);
		Name->Set(Str(TEXT("game.title")));
		Motto->Set(Str(TEXT("ui.motto")));
		ChildSlot
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth()
			[
				SNew(SBox).WidthOverride(560.f)
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().AutoHeight()
					[
						SNew(SBox).HeightOverride(250.f)
						[
							SNew(SWowDrawing).Draw([Name, Motto](const FWowPen& Pen, double) {
								const FSlateBrush* Emblem = PictureOf("logo_emblem");
								const float Wide = 116.f * Emblem->ImageSize.X / FMath::Max(1.f, Emblem->ImageSize.Y);
								Pen.Box(Pen.Side(0.f, 0.f, Wide), {Wide, 116.f}, FLinearColor::White, Emblem, 1);
								Pen.Text(*Name, Pen.Side(2.f, 158.f), FLinearColor::White, {Pen.Lead(), 0.5f}, 2);
								Pen.Text(*Motto, Pen.Side(4.f, 206.f), Colour::Bright, {Pen.Lead(), 0.5f}, 2);
								Pen.Box(Pen.Side(4.f, 230.f, 168.f), {168.f, 12.f}, Colour::Brass, PictureOf("band_najdi"), 2);
							})
						]
					]
					+ SVerticalBox::Slot().FillHeight(1.f).VAlign(VAlign_Center)[List]
					+ SVerticalBox::Slot().AutoHeight()[Words(FText::Format(INVTEXT("{0} {1}"), Str(TEXT("ui.version")), InDigits(Version)), 18.f, false, Colour::Faint)]
				]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f)[SNew(SSpacer)]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Bottom)
			[
				SNew(SBox).WidthOverride(540.f).HeightOverride(270.f)
				[
					SNew(SWowTile).Picture(Mission ? Mission->Picture : UWowUiSubsystem::PictureOfMap(Last.Map)).Icon(Mode->Icon).Text(Str(Mode->NameKey)).Note(LineOf(Last))
						.Caption(Str(TEXT("ui.home.again"))).Aspect(0.f).OnPress([S, Last]() {
							UWowUiSubsystem::Play("confirm");
							if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(S->Owner()))
							{
								Ui->StartMatch(Last);
							}
						})
				]
			]
		];
	}
	virtual TSharedPtr<SWidget> First() const override { return Start; }

private:
	TSharedPtr<SWidget> Start;
};

// ---------------------------------------------------------------- The pause menu's first page

class SWowPauseHome : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowPauseHome) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		SWowShell* S = &Of;
		const TSharedRef<SVerticalBox> List = SNew(SVerticalBox);
		const auto Add = [this, &List](FName Icon, const FText& Name, TFunction<void()> Do) {
			TSharedRef<SWowEntry> E = SNew(SWowEntry).Icon(Icon).Text(Name).OnPress(MoveTemp(Do));
			List->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)[E];
			if (!Start)
			{
				Start = E;
			}
		};
		Add("ui_play", Str(TEXT("pause.resume")), [S]() { S->Resume(); });
		UWowOnline* Online = UWowOnline::Get(S->Owner());
		const bool bOthers = Online && Online->IsPlaying();
		if (bOthers)
		{
			Add("hud_ally", Str(TEXT("together.players")), [S]() { S->Go(EWowPage::Players); });
		}
		Add("btn_settings", Str(TEXT("menu.settings")), [S]() { S->Go(EWowPage::Settings); });
		const FText Told = Str(!bOthers ? TEXT("ui.leave.body") : Online->IsHosting() ? TEXT("together.leave_host") : TEXT("together.leave_guest"));
		Add("ui_leave", Str(TEXT("ui.pause.leave")), [S, Told]() {
			S->Ask(Str(TEXT("ui.leave.ask")), Told, Str(TEXT("ui.pause.leave")), Str(TEXT("ui.stay")), [S]() {
				if (UWowOnline* With = UWowOnline::Get(S->Owner()); With && With->IsPlaying())
				{
					With->LeaveMatch(With->Squad().Leads());
				}
				else if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(S->Owner()))
				{
					Ui->GoToMenu();
				}
			});
		});
		Add("ui_quit", Str(TEXT("menu.quit")), [S]() { AskQuit(*S); });
		TSharedRef<FWowLabel> Name = MakeShared<FWowLabel>(43.f, true);
		Name->Set(Str(TEXT("pause.title")));
		ChildSlot
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth()
			[
				SNew(SBox).WidthOverride(560.f)
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().FillHeight(0.7f)[SNew(SSpacer)]
					+ SVerticalBox::Slot().AutoHeight()
					[
						SNew(SBox).HeightOverride(120.f)
						[
							SNew(SWowDrawing).Draw([Name](const FWowPen& Pen, double) {
								Pen.Text(*Name, Pen.Side(2.f, 34.f), FLinearColor::White, {Pen.Lead(), 0.5f}, 2);
								Pen.Box(Pen.Side(4.f, 82.f, 168.f), {168.f, 12.f}, Colour::Brass, PictureOf("band_najdi"), 2);
							})
						]
					]
					+ SVerticalBox::Slot().AutoHeight()[List]
					+ SVerticalBox::Slot().FillHeight(1.f)[SNew(SSpacer)]
				]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f)[SNew(SSpacer)]
		];
	}
	virtual TSharedPtr<SWidget> First() const override { return Start; }

private:
	TSharedPtr<SWidget> Start;
};

// ---------------------------------------------------------------- Play

// The mode above, the place (or the mission) and the match's terms under it, the start at the end.
class SWowPlay : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowPlay) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		Choice = LastChoice();
		Shell = &Of;
		const TSharedRef<SHorizontalBox> Modes = SNew(SHorizontalBox);
		const TArray<FWowOffer>& All = UWowUiSubsystem::Modes();
		for (int32 I = 0; I < All.Num(); ++I)
		{
			const FName Id = All[I].Id;
			TSharedRef<SWowTile> T = SNew(SWowTile).Picture(All[I].Picture).Icon(All[I].Icon).Text(Str(All[I].NameKey)).Aspect(0.f)
				.IsChosen([this, Id]() { return Choice.Mode == Id; }).OnPress([this, Id]() {
					Choose([Id](FWowMatchChoice& C) { C.Mode = Id; });
					Fill();
				});
			if (Choice.Mode == Id)
			{
				Start = T;
			}
			Modes->AddSlot().FillWidth(1.f).Padding(I == 0 ? 0.f : 9.f, 0.f, I + 1 == All.Num() ? 0.f : 9.f, 0.f)[T];
		}
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().FillHeight(0.96f)[Modes]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 16.f, 0.f, 16.f)
			[
				// What the chosen mode is, in a line.
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(4.f, 0.f, 12.f, 0.f)
				[
					SNew(SWowPicture).Picture_Lambda([this]() { const FWowOffer* M = UWowUiSubsystem::FindMode(Choice.Mode); return M ? M->Icon : FName(); })
						.Tint(Colour::Bright).bWhole(true).Extent(FVector2D(32.0, 32.0))
				]
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
				[
					SNew(STextBlock).Font(Font(15.f)).ColorAndOpacity(Colour::Sand).Text_Lambda([this]() { const FWowOffer* M = UWowUiSubsystem::FindMode(Choice.Mode); return M ? Str(M->NoteKey) : FText::GetEmpty(); })
				]
			]
			+ SVerticalBox::Slot().FillHeight(1.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(1.f).Padding(0.f, 0.f, 24.f, 0.f)[SAssignNew(Where, SBox)]
				+ SHorizontalBox::Slot().FillWidth(1.f)
				[
					SNew(SWowPanel).Padding(FMargin(24.f, 18.f, 24.f, 20.f)).Shade(0.88f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().FillHeight(1.f)[SAssignNew(Terms, SBox)]
						+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 14.f, 4.f, 0.f)
						[
							SNew(SWowButton).Look(SWowButton::ELook::Main).Icon("ui_play").Height(72.f).TextSize(28.f).Text_Lambda([this]() {
								// (A city that is not here yet: how far it is, and the press fetches it.)
								const UWowPacks* Packs = UWowPacks::Of(Shell->Owner());
								return Packs && !Packs->IsHere(PlaceOf(Choice)) ? Packs->WordsOf(PlaceOf(Choice)) : Str(TEXT("ui.play.start"));
							}).OnPress([this]() {
								KeepChoice(Choice);
								if (UWowPacks* Packs = UWowPacks::Of(Shell->Owner()); Packs && !Packs->IsHere(PlaceOf(Choice)))
								{
									Packs->Press(PlaceOf(Choice));
									return;
								}
								if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell->Owner()))
								{
									Ui->StartMatch(Choice);
								}
							})
						]
					]
				]
			]
		];
		Fill();
		if (Of.CameFrom() == EWowPage::Maps && City)
		{
			Start = City;  // (back from the cities: the hand is where it left)
		}
	}
	virtual TSharedPtr<SWidget> First() const override { return Start; }
	virtual FText Title() const override { return Str(TEXT("ui.home.play")); }

private:
	void Choose(TFunction<void(FWowMatchChoice&)> Do)
	{
		Do(Choice);
		KeepChoice(Choice);
	}

	// What there is to choose under the mode: made again when a mode of another kind is taken.
	void Fill()
	{
		const bool bStory = Choice.Mode == FName("story"), bLife = Choice.Mode == FName("life"), bEach = Choice.Mode == FName("ffa");
		const int32 Kind = bStory ? 1 : bLife ? 2 : bEach ? 3 : 0;
		if (Kind == Filled)
		{
			return;
		}
		Filled = Kind;
		City.Reset();
		if (bStory)
		{
			// A few side by side; the whole campaign in lines as long as there are lines (4 x 4).
			const TSharedRef<SVerticalBox> Table = SNew(SVerticalBox);
			TSharedPtr<SHorizontalBox> Row;
			const TArray<FWowOffer>& All = UWowUiSubsystem::Missions();
			const int32 Across = All.Num() <= 4 ? FMath::Max(1, All.Num()) : FMath::CeilToInt(FMath::Sqrt(static_cast<float>(All.Num())));
			for (int32 I = 0; I < All.Num(); ++I)
			{
				if (I % Across == 0)
				{
					Table->AddSlot().FillHeight(1.f).Padding(0.f, I == 0 ? 0.f : 9.f, 0.f, 0.f)[SAssignNew(Row, SHorizontalBox)];
				}
				const FName Id = All[I].Id;
				Row->AddSlot().FillWidth(1.f).Padding(I % Across == 0 ? 0.f : 9.f, 0.f, I % Across == Across - 1 ? 0.f : 9.f, 0.f)
				[
					SNew(SWowTile).Picture(All[I].Picture).Text(Str(All[I].NameKey)).Note(MapName(All[I].Level)).Aspect(0.f).IsChosen([this, Id]() { return Choice.Mission == Id; })
						.OnPress([this, Id]() { Choose([Id](FWowMatchChoice& C) { C.Mission = Id; }); })
				];
			}
			Where->SetContent(Table);
			Terms->SetContent(StoryTerms());
			return;
		}
		// The city, large: pressed, the page of all of them opens.
		const TArray<FWowOffer> Places = UWowUiSubsystem::Maps();
		const FWowOffer* At = Places.FindByPredicate([this](const FWowOffer& M) { return M.Id == Choice.Map; });
		SAssignNew(City, SWowTile).Picture(UWowUiSubsystem::PictureOfMap(Choice.Map)).Icon("btn_map").Text(MapName(Choice.Map)).Note(At ? Str(At->NoteKey) : FText::GetEmpty())
			.Caption(Str(TEXT("ui.play.change"))).Aspect(0.f).OnPress([this]() { Shell->Go(EWowPage::Maps); });
		Where->SetContent(City.ToSharedRef());
		if (bLife)
		{
			Terms->SetContent(LifeTerms());
			return;
		}
		Terms->SetContent(MatchTerms(!bEach));
	}

	// The hour, the sides' size and how good the enemy is.
	TSharedRef<SWidget> MatchTerms(bool bSides)
	{
		const TSharedRef<SHorizontalBox> Hours = SNew(SHorizontalBox);
		for (const FWowOffer& H : UWowUiSubsystem::Hours())
		{
			const FName Id = H.Id;
			Hours->AddSlot().FillWidth(1.f).Padding(4.f, 0.f)
			[
				SNew(SWowChip).Icon(H.Icon).Text(Str(H.NameKey)).Height(92.f).IsChosen([this, Id]() { return Choice.Time == Id; })
					.OnPress([this, Id]() { Choose([Id](FWowMatchChoice& C) { C.Time = Id; }); })
			];
		}
		const TSharedRef<SHorizontalBox> Squads = SNew(SHorizontalBox);
		for (const int32 N : UWowUiSubsystem::Squads())
		{
			Squads->AddSlot().FillWidth(1.f).Padding(4.f, 0.f)
			[
				SNew(SWowChip).Text(WowUi::Fill(TEXT("ui.squad.vs"), {{TEXT("n"), Number(N)}})).Height(56.f).IsChosen([this, N]() { return Choice.Squad == N; })
					.OnPress([this, N]() { Choose([N](FWowMatchChoice& C) { C.Squad = N; }); })
			];
		}
		const TSharedRef<SHorizontalBox> Bots = SNew(SHorizontalBox);
		for (int32 L = 0; L < 3; ++L)
		{
			Bots->AddSlot().FillWidth(1.f).Padding(4.f, 0.f)
			[
				SNew(SWowChip).Text(BotsName(L)).Height(56.f).IsChosen([this, L]() { return Choice.Bots == L; })
					.OnPress([this, L]() { Choose([L](FWowMatchChoice& C) { C.Bots = L; }); })
			];
		}
		const TSharedRef<SHorizontalBox> Sides = SNew(SHorizontalBox);
		if (bSides)
		{
			Sides->AddSlot().FillWidth(1.35f).Padding(0.f, 0.f, 12.f, 0.f)
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 8.f)[Heading(TEXT("ui.play.squad"))]
				+ SVerticalBox::Slot().AutoHeight()[Squads]
			];
		}
		Sides->AddSlot().FillWidth(1.f).Padding(bSides ? 12.f : 0.f, 0.f, 0.f, 0.f)
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 8.f)[Heading(TEXT("ui.play.bots"))]
			+ SVerticalBox::Slot().AutoHeight()[Bots]
		];
		return SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 8.f)[Heading(TEXT("ui.play.time"))]
			+ SVerticalBox::Slot().AutoHeight()[Hours]
			+ SVerticalBox::Slot().FillHeight(1.f)[SNew(SSpacer)]
			+ SVerticalBox::Slot().AutoHeight()[Sides]
			+ SVerticalBox::Slot().FillHeight(1.f)[SNew(SSpacer)];
	}

	// The mission taken: its name, what is told of it, and that it has an hour of its own.
	TSharedRef<SWidget> StoryTerms()
	{
		return SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 6.f)[Heading(TEXT("ui.play.mission"))]
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 10.f)
			[
				Words(TAttribute<FText>::CreateLambda([this]() { const FWowOffer* M = MissionOf(Choice); return M ? Str(M->NameKey) : FText::GetEmpty(); }), 32.f, true, FLinearColor::White)
			]
			+ SVerticalBox::Slot().FillHeight(1.f).Padding(4.f, 0.f)
			[
				Words(TAttribute<FText>::CreateLambda([this]() { const FWowOffer* M = MissionOf(Choice); return M ? Str(M->NoteKey) : FText::GetEmpty(); }), 21.f, false, Colour::Sand, true)
			]
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f)
			[
				Words(TAttribute<FText>::CreateLambda([this]() {
					const FWowOffer* M = MissionOf(Choice);
					return M ? FText::Format(INVTEXT("{0}  \u00B7  {1}"), HourName(M->Hour), Str(TEXT("ui.play.own_time"))) : FText::GetEmpty();
				}), 19.f, false, Colour::Dim)
			];
	}

	TSharedRef<SWidget> LifeTerms()
	{
		return SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 10.f)[Words(Str(TEXT("ui.mode.life")), 32.f, true, FLinearColor::White)]
			+ SVerticalBox::Slot().FillHeight(1.f).Padding(4.f, 0.f)[Words(Str(TEXT("ui.mode.life_line")), 21.f, false, Colour::Sand, true)];
	}

	FWowMatchChoice Choice;
	int32 Filled = -1;
	TSharedPtr<SWidget> Start;
	TSharedPtr<SWidget> City;
	TSharedPtr<SBox> Where;
	TSharedPtr<SBox> Terms;
};

// ---------------------------------------------------------------- The cities

// One of them: dark with what is to be said of it while it is not on the disk, and a line that fills.
class SWowPlaceTile : public SWowTile
{
public:
	SLATE_BEGIN_ARGS(SWowPlaceTile) {}
		SLATE_ARGUMENT(FWowOffer, Place)
		SLATE_ARGUMENT(TFunction<void()>, OnPress)
		SLATE_ARGUMENT(TFunction<bool()>, IsChosen)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args, const UObject* World)
	{
		City = Args._Place.Id;
		Packs = UWowPacks::Of(World);
		SWowTile::Construct(SWowTile::FArguments().Picture(Args._Place.Picture).Text(Str(Args._Place.NameKey)).Aspect(0.f).OnPress(Args._OnPress).IsChosen(Args._IsChosen));
		Look();
	}
	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override
	{
		SWowTile::Tick(Geo, Now, Dt);
		Look();
	}

protected:
	virtual void Draw(const FWowPen& Pen) const override
	{
		SWowTile::Draw(Pen);
		if (State == EWowPack::Here)
		{
			return;
		}
		const FVector2f S = Pen.Size;
		const bool bComes = State == EWowPack::Coming || State == EWowPack::Checking;
		Pen.Box({0.f, 0.f}, S, Rgb(0x050807, bComes ? 0.35f : 0.55f), Round(8.f), 3);
		Pen.Icon(State == EWowPack::Failed ? FName("ui_warning") : FName("ui_down"), {S.X * 0.5f, S.Y * 0.34f}, FMath::Min(54.f, S.Y * 0.28f), State == EWowPack::Failed ? Colour::Brass : Colour::Bright, 4, true);
		Line.Fit(Pen.Geo.Scale, S.X - 24.f, 17.f);
		Pen.Text(Line, {S.X * 0.5f, S.Y * 0.58f}, FLinearColor::White, {0.5f, 0.5f}, 5);
		if (Share > 0.f)
		{
			const float Long = S.X - 40.f, At = S.Y * 0.68f;
			Pen.Box({20.f, At}, {Long, 6.f}, FLinearColor(1.f, 1.f, 1.f, 0.22f), Round(3.f), 4);
			Pen.Box(Pen.Side(20.f, At, Long * Share), {Long * Share, 6.f}, Colour::Brass, Round(3.f), 5);
		}
	}

private:
	void Look()
	{
		const UWowPacks* P = Packs.Get();
		State = P ? P->StateOf(City) : EWowPack::Here;
		Share = State == EWowPack::Here ? 0.f : P->ShareOf(City);
		const FText Now = State == EWowPack::Here ? FText::GetEmpty() : P->WordsOf(City);
		if (const FString Told = Now.ToString(); Told != Was)
		{
			Was = Told;
			Line.Set(Now);
		}
	}

	FName City;
	TWeakObjectPtr<UWowPacks> Packs;
	EWowPack State = EWowPack::Here;
	float Share = 0.f;
	FString Was;
	mutable FWowLabel Line{17.f, true};
};

class SWowPlaces : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowPlaces) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		SWowShell* S = &Of;
		const FName Now = LastChoice().Map;
		Packs = UWowPacks::Of(Of.Owner());
		All = UWowUiSubsystem::Maps();
		// Up to six in a line, and no more lines than they need: few cities, larger pictures.
		const int32 Across = All.Num() <= 4 ? FMath::Max(1, All.Num()) : All.Num() <= 8 ? 4 : All.Num() <= 10 ? 5 : 6;
		const int32 Lines = FMath::DivideAndRoundUp(All.Num(), Across);
		const TSharedRef<SVerticalBox> Table = SNew(SVerticalBox);
		for (int32 L = 0; L < Lines; ++L)
		{
			const TSharedRef<SHorizontalBox> Row = SNew(SHorizontalBox);
			for (int32 C = 0; C < Across; ++C)
			{
				const int32 I = L * Across + C;
				const FMargin Room(C == 0 ? 0.f : 8.f, L == 0 ? 0.f : 8.f, C + 1 == Across ? 0.f : 8.f, L + 1 == Lines ? 0.f : 8.f);
				if (!All.IsValidIndex(I))
				{
					Row->AddSlot().FillWidth(1.f).Padding(Room)[SNew(SSpacer)];
					continue;
				}
				const FName Id = All[I].Id;
				TSharedRef<SWowPlaceTile> T = SNew(SWowPlaceTile, Of.Owner()).Place(All[I]).IsChosen([Now, Id]() { return Now == Id; }).OnPress([S, Id]() {
					if (UWowPacks* Fetched = UWowPacks::Of(S->Owner()); Fetched && !Fetched->IsHere(Id))
					{
						Fetched->Press(Id);
						return;
					}
					FWowMatchChoice Choice = LastChoice();
					Choice.Map = Id;
					KeepChoice(Choice);
					S->Go(EWowPage::Play);
				});
				T->OnLit = [this, I]() { Lit = I; };
				if (Id == Now || !Start)
				{
					Start = T;
					Lit = I;
				}
				Row->AddSlot().FillWidth(1.f).Padding(Room)[T];
			}
			Table->AddSlot().FillHeight(1.f)[Row];
		}
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().FillHeight(1.f).MaxHeight(Lines == 1 ? 520.f : 900.f)[Table]
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 18.f, 4.f, 0.f)
			[
				// What there is in the one under his hand.
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 16.f, 0.f)
				[
					Words(TAttribute<FText>::CreateLambda([this]() { return All.IsValidIndex(Lit) ? Str(All[Lit].NameKey) : FText::GetEmpty(); }), 26.f, true, Colour::Bright)
				]
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
				[
					Words(TAttribute<FText>::CreateLambda([this]() { return All.IsValidIndex(Lit) ? Str(All[Lit].NoteKey) : FText::GetEmpty(); }), 20.f, false, Colour::Sand)
				]
				// One that was fetched, off the disk again.
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(16.f, 0.f, 0.f, 0.f)
				[
					SNew(SBox).Visibility_Lambda([this]() { return MayRemove() ? EVisibility::Visible : EVisibility::Hidden; })
					[
						SNew(SWowButton).Width(380.f).Height(48.f).TextSize(17.f).Text_Lambda([this]() { return MayRemove() ? Fill(TEXT("packs.remove"), {{TEXT("size"), Packs->SizeHere(All[Lit].Id)}}) : FText::GetEmpty(); })
							.OnPress([this]() { AskRemove(); })
					]
				]
			]
		];
	}
	virtual TSharedPtr<SWidget> First() const override { return Start; }
	virtual FText Title() const override { return Str(TEXT("ui.play.places")); }
	virtual bool Pressed(const FKey& Key) override
	{
		if ((Key == EKeys::Delete || Key == EKeys::Gamepad_FaceButton_Left) && MayRemove())
		{
			AskRemove();
			return true;
		}
		return false;
	}
	virtual void AddPrompts(TArray<FWowPrompt>& Out) const override
	{
		if (MayRemove())
		{
			Out.Add({EKeys::Delete, EKeys::Gamepad_FaceButton_Left, Str(TEXT("packs.do_remove"))});
		}
	}

private:
	bool MayRemove() const { return Packs.IsValid() && All.IsValidIndex(Lit) && Packs->MayRemove(All[Lit].Id); }
	void AskRemove()
	{
		if (!MayRemove())
		{
			return;
		}
		const FName City = All[Lit].Id;
		TWeakObjectPtr<UWowPacks> Of = Packs;
		Shell->Ask(Str(All[Lit].NameKey), Fill(TEXT("packs.remove_sure"), {{TEXT("size"), Packs->SizeHere(City)}}), Str(TEXT("packs.remove_yes")), Str(TEXT("packs.remove_no")), [Of, City]() {
			if (Of.IsValid() && Of->Remove(City))
			{
				UWowUiSubsystem::Play("confirm");
			}
		});
	}

	TWeakObjectPtr<UWowPacks> Packs;
	TArray<FWowOffer> All;
	int32 Lit = INDEX_NONE;
	TSharedPtr<SWidget> Start;
};

// ---------------------------------------------------------------- Weapons

namespace
{
	struct FGunClass
	{
		const TCHAR* Category;
		const TCHAR* Key;
		FName Icon;
	};
	const FGunClass GunClasses[] = {
		{TEXT("assault_rifle"), TEXT("ui.gun.assault_rifle"), "wpn_assault_rifle"}, {TEXT("smg"), TEXT("ui.gun.smg"), "wpn_smg"},
		{TEXT("lmg"), TEXT("ui.gun.lmg"), "wpn_lmg"}, {TEXT("dmr"), TEXT("ui.gun.dmr"), "scope_4x"}, {TEXT("sniper"), TEXT("ui.gun.sniper"), "wpn_sniper"},
		{TEXT("shotgun"), TEXT("ui.gun.shotgun"), "wpn_shotgun"}, {TEXT("pistol"), TEXT("ui.gun.pistol"), "wpn_pistol"},
	};
}

// A weapon in the list: its silhouette, its name, a mark on the one the soldier carries.
class SWowGunRow : public SWowItem
{
public:
	SLATE_BEGIN_ARGS(SWowGunRow) {}
		SLATE_ARGUMENT(FName, Row)
		SLATE_ARGUMENT(FText, Name)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args)
	{
		Gun = GunPicture(Args._Row);
		Label.Set(Args._Name);
		Wide = 560.f;
		Tall = 84.f;
		SetCanTick(true);
	}

protected:
	virtual void Draw(const FWowPen& Pen) const override
	{
		const FVector2f S = Pen.Size;
		const float Warm = FMath::Max(Lit, On);
		Pen.Box({0.f, 0.f}, S, FMath::Lerp(Fade(Colour::Panel, 0.84f), Fade(Rgb(0x2B3A33), 0.95f), Lit), Round(7.f), 0);
		Pen.Box({0.f, 0.f}, S, FLinearColor(1.f, 1.f, 1.f, 0.35f + 0.65f * Warm), Frame(7.f, On > 0.5f ? 2.f : 1.25f, On > 0.5f ? Colour::Brass : Lit > 0.5f ? Colour::Sand : Colour::Edge), 2);
		const FSlateBrush* B = PictureOf(Gun);
		const float Its = B->ImageSize.X / FMath::Max(1.f, B->ImageSize.Y);
		const FVector2f Room(210.f, S.Y - 24.f);
		const FVector2f Fit = Room.X / Room.Y > Its ? FVector2f(Room.Y * Its, Room.Y) : FVector2f(Room.X, Room.X / Its);
		const FVector2f Mid = Pen.Side(S.X - 126.f, S.Y * 0.5f);
		Pen.Box(Mid - Fit * 0.5f, Fit, FMath::Lerp(Rgb(0xC9BFA9), FLinearColor::White, Warm), B, 1);
		Pen.Text(Label, Pen.Side(On > 0.01f ? 24.f + 34.f * On : 24.f, S.Y * 0.5f), FMath::Lerp(Colour::Sand, FLinearColor::White, Warm), {Pen.Lead(), 0.5f}, 3);
		if (On > 0.01f)
		{
			Pen.Icon("star8", Pen.Side(30.f, S.Y * 0.5f), 30.f * On, Colour::Brass, 3);
			Pen.Icon("ui_check", Pen.Side(30.f, S.Y * 0.5f), 16.f * On, Rgb(0x17120A), 4);
		}
	}

private:
	FName Gun;
	FWowLabel Label{17.f, true};
};

class SWowGuns : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowGuns) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		Table = LoadObject<UDataTable>(nullptr, TEXT("/Game/Data/DT_Weapons.DT_Weapons"), nullptr, LOAD_NoWarn | LOAD_Quiet);
		const FWowWeaponRow* Mine = RowOf(UWowUserSettings::Get().Primary);
		Class = 0;
		for (int32 I = 0; I < UE_ARRAY_COUNT(GunClasses); ++I)
		{
			Class = Mine && Mine->Category == GunClasses[I].Category ? I : Class;
		}
		const TSharedRef<SHorizontalBox> Tabs = SNew(SHorizontalBox);
		for (int32 I = 0; I < UE_ARRAY_COUNT(GunClasses); ++I)
		{
			Tabs->AddSlot().FillWidth(1.f)
			[
				SNew(SWowChip).bTab(true).Icon(GunClasses[I].Icon).Text(Str(GunClasses[I].Key)).Height(62.f).IsChosen([this, I]() { return Class == I; }).OnPress([this, I]() { Open(I, true); })
			];
		}
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 20.f)[Tabs]
			+ SVerticalBox::Slot().FillHeight(1.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(560.f)[SAssignNew(List, SWowColumn)]]
				+ SHorizontalBox::Slot().FillWidth(1.f)[SNew(SSpacer)]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Bottom)
				[
					SNew(SBox).WidthOverride(560.f)
					[
						SNew(SWowPanel).Padding(FMargin(28.f, 22.f, 28.f, 24.f)).Shade(0.9f)
						[
							SNew(SVerticalBox)
							+ SVerticalBox::Slot().AutoHeight()[SNew(SBox).HeightOverride(424.f)[SNew(SWowDrawing).Draw([this](const FWowPen& Pen, double) { DrawNumbers(Pen); })]]
							+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 18.f, 0.f, 0.f)
							[
								SAssignNew(Take, SWowButton).Look(SWowButton::ELook::Main).Text_Lambda([this]() { return TakeWords(); }).OnPress([this]() { Equip(); })
							]
						]
					]
				]
			]
		];
		Open(Class, false);
	}
	virtual TSharedPtr<SWidget> First() const override { return Start.Pin() ? Start.Pin() : List->First(); }
	virtual FText Title() const override { return Str(TEXT("ui.home.weapons")); }
	virtual bool StepTab(int32 Way) override
	{
		const int32 N = UE_ARRAY_COUNT(GunClasses);
		Open((Class + Way + N) % N, true);
		return true;
	}
	virtual void AddPrompts(TArray<FWowPrompt>& Out) const override
	{
		Out.Add({EKeys::Q, EKeys::Gamepad_LeftShoulder, FText::GetEmpty()});
		Out.Add({EKeys::E, EKeys::Gamepad_RightShoulder, Str(TEXT("ui.do.tabs"))});
	}

private:
	const FWowWeaponRow* RowOf(FName Row) const { return Table.IsValid() && !Row.IsNone() ? Table->FindRow<FWowWeaponRow>(Row, TEXT("WowGuns"), false) : nullptr; }
	bool IsPistol() const { return FCString::Strcmp(GunClasses[Class].Category, TEXT("pistol")) == 0; }

	void Open(int32 Which, bool bHand)
	{
		Class = Which;
		List->Clear();
		Start.Reset();
		if (!Table.IsValid())
		{
			return;
		}
		TArray<FName> Rows = Table->GetRowNames();
		// The built-in one of the class first, the rest as their owner listed them.
		for (const FName& Row : Rows)
		{
			const FWowWeaponRow* R = RowOf(Row);
			if (!R || R->Category != GunClasses[Class].Category)
			{
				continue;
			}
			TSharedRef<SWowGunRow> Item = SNew(SWowGunRow).Row(Row).Name(Str(R->NameKey));
			Item->OnLit = [this, Row]() { Look(Row); };
			Item->OnPress = [this, Row]() { Look(Row); Equip(); };
			Item->IsChosen = [Row]() { return UWowUserSettings::Get().Primary == Row; };
			List->Add(Item, true, 8.f);
			if (UWowUserSettings::Get().Primary == Row || !Start.IsValid())
			{
				Start = Item;
				Look(Row);
			}
		}
		if (bHand && Start.IsValid())
		{
			FSlateApplication::Get().SetAllUserFocus(Start.Pin(), EFocusCause::SetDirectly);
		}
	}

	void Look(FName Row)
	{
		Seen = Row;
		WowPages::GunSeen = Row;
		const FWowWeaponRow* R = RowOf(Row);
		if (!R)
		{
			return;
		}
		Name.Set(Str(R->NameKey));
		const auto Unit = [](const TCHAR* Key, const FText& N) { return Fill(Key, {{TEXT("n"), N}}); };
		// The bars' ends are the list's own strongest, fastest, furthest; a bar is longer for better.
		const double Hurt = R->Damage * FMath::Max(1, R->Pellets);
		Put(0, TEXT("loadout.damage"), R->Pellets > 1 ? Fill(TEXT("ui.stat.pellets"), {{TEXT("n"), Number(FMath::RoundToInt(R->Damage))}, {TEXT("p"), Number(R->Pellets)}}) : Number(FMath::RoundToInt(R->Damage)));
		Put(1, TEXT("loadout.rate"), Unit(TEXT("ui.stat.rpm"), Number(FMath::RoundToInt(R->RoundsPerMinute))));
		Put(2, TEXT("loadout.range"), Unit(TEXT("ui.stat.m"), Number(FMath::RoundToInt(R->FalloffEnd))));
		Put(3, TEXT("ui.stat.steady"), Percent(Steady(*R)));
		Put(4, TEXT("loadout.magazine"), Number(R->Magazine));
		Put(5, TEXT("ui.stat.reload"), Unit(TEXT("ui.stat.s"), Decimal(R->ReloadTime, 1)));
		Put(6, TEXT("ui.stat.weight"), Unit(TEXT("ui.stat.kg"), Decimal(R->WeightKg, 1)));
		Shares(*R, Hurt, To);
		if (const FWowWeaponRow* Mine = RowOf(UWowUserSettings::Get().Primary))
		{
			Shares(*Mine, Mine->Damage * FMath::Max(1, Mine->Pellets), Carried);
		}
		bAuto = R->bAutomatic;
		Fire.Set(Str(bAuto ? TEXT("ui.fire.auto") : TEXT("ui.fire.single")));
	}

	static float Steady(const FWowWeaponRow& R)
	{
		// How little it climbs and wanders: of the list's wildest kick.
		return FMath::Clamp(1.f - (R.RecoilUp + R.RecoilSide * 0.6f - 0.5f) / 3.6f, 0.05f, 1.f);
	}

	static void Shares(const FWowWeaponRow& R, double Hurt, float (&Out)[7])
	{
		const float All[7] = {static_cast<float>(FMath::Sqrt(Hurt / 130.0)), R.RoundsPerMinute / 1000.f, FMath::Sqrt(R.FalloffEnd / 330.f), Steady(R), FMath::Sqrt(R.Magazine / 110.f),
			1.f - (R.ReloadTime - 0.4f) / 6.6f, 1.f - (R.WeightKg - 0.6f) / 8.4f};
		for (int32 I = 0; I < 7; ++I)
		{
			Out[I] = FMath::Clamp(All[I], 0.03f, 1.f);
		}
	}

	void Put(int32 I, const TCHAR* Key, const FText& Value)
	{
		Named[I].Set(Str(Key));
		Valued[I].Set(Value);
	}

	void DrawNumbers(const FWowPen& Pen) const
	{
		const float Dt = static_cast<float>(FSlateApplication::Get().GetDeltaTime());
		const FVector2f S = Pen.Size;
		Pen.Text(Name, Pen.Side(0.f, 22.f), FLinearColor::White, {Pen.Lead(), 0.5f}, 2);
		Pen.Icon(bAuto ? "fire_auto" : "fire_single", Pen.Side(13.f, 62.f), 24.f, Colour::Bright, 2);
		Pen.Text(Fire, Pen.Side(36.f, 62.f), Colour::Dim, {Pen.Lead(), 0.5f}, 2);
		constexpr float From = 98.f, Each = 47.f;
		for (int32 I = 0; I < 7; ++I)
		{
			Share[I] = Ease(Share[I], To[I], Dt, 0.22f);
			const float Y = From + Each * I;
			Pen.Text(Named[I], Pen.Side(0.f, Y + 10.f), Colour::Dim, {Pen.Lead(), 0.5f}, 2);
			Pen.Text(Valued[I], Pen.Side(S.X, Y + 10.f), Colour::Sand, {1.f - Pen.Lead(), 0.5f}, 2);
			const float BarY = Y + 27.f;
			Pen.Box({0.f, BarY}, {S.X, 6.f}, Rgb(0x070B0A, 0.9f), Round(3.f), 1);
			const float Full = S.X * Share[I];
			Pen.Box(Pen.Side(0.f, BarY, Full), {Full, 6.f}, Colour::Brass, Round(3.f), 2);
			// Where the carried weapon's bar ends: better in green, worse in red.
			if (Seen != UWowUserSettings::Get().Primary && !IsPistol())
			{
				const float His = S.X * Carried[I];
				if (FMath::Abs(Full - His) > 3.f)
				{
					const float A = FMath::Min(Full, His), B = FMath::Max(Full, His);
					Pen.Box(Pen.Side(A, BarY, B - A), {B - A, 6.f}, Full > His ? Colour::Leaf : Fade(Colour::Red, 0.75f), Round(3.f), 3);
				}
				Pen.Box(Pen.Side(His - 1.f, BarY - 4.f, 2.f), {2.f, 14.f}, Colour::Sand, nullptr, 4);
			}
		}
	}

	FText TakeWords() const
	{
		return Str(IsPistol() ? TEXT("ui.gun.sidearm") : UWowUserSettings::Get().Primary == Seen ? TEXT("ui.gun.carried") : TEXT("ui.gun.take"));
	}

	void Equip()
	{
		UWowUserSettings* S = UWowUserSettings::Mutable();
		if (!S || IsPistol() || !RowOf(Seen) || S->Primary == Seen)
		{
			return;
		}
		S->Primary = Seen;
		S->Changed();
		UWowUiSubsystem::Play("confirm");
		Look(Seen);
	}

	TWeakObjectPtr<UDataTable> Table;
	int32 Class = 0;
	TSharedPtr<SWowColumn> List;
	TWeakPtr<SWidget> Start;
	TSharedPtr<SWowButton> Take;
	FName Seen;
	bool bAuto = true;
	FWowLabel Name{25.f, true};
	FWowLabel Fire{14.f};
	FWowLabel Named[7] = {FWowLabel(14.f), FWowLabel(14.f), FWowLabel(14.f), FWowLabel(14.f), FWowLabel(14.f), FWowLabel(14.f), FWowLabel(14.f)};
	FWowLabel Valued[7] = {FWowLabel(14.f, true), FWowLabel(14.f, true), FWowLabel(14.f, true), FWowLabel(14.f, true), FWowLabel(14.f, true), FWowLabel(14.f, true), FWowLabel(14.f, true)};
	mutable float Share[7] = {};
	float To[7] = {};
	float Carried[7] = {};
};

// ---------------------------------------------------------------- The soldier

class SWowSoldierPage : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowSoldierPage) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		SWowShell* S = &Of;
		static FEditableTextStyle Style;
		Style.SetFont(Font(20.f, true)).SetColorAndOpacity(FLinearColor::White).SetBackgroundImageSelected(*Flat()).SetCaretImage(*Flat());
		const TSharedRef<SVerticalBox> Side = SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 10.f)[Heading(TEXT("ui.soldier.name"))]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 28.f)
			[
				SNew(SBox).HeightOverride(64.f)
				[
					SNew(SOverlay)
					+ SOverlay::Slot()
					[
						SNew(SWowDrawing).Draw([this](const FWowPen& Pen, double) {
							const bool bWriting = NameBox && NameBox->HasAnyUserFocus().IsSet();
							Pen.Box({0.f, 0.f}, Pen.Size, Rgb(0x070B0A, 0.8f), Round(6.f), 0);
							Pen.Box({0.f, 0.f}, Pen.Size, FLinearColor::White, Frame(6.f, 1.5f, bWriting ? Colour::Bright : Colour::Edge), 1);
						})
					]
					+ SOverlay::Slot().Padding(20.f, 0.f).VAlign(VAlign_Center)
					[
						SAssignNew(NameBox, SEditableText).Style(&Style).HintText(Str(TEXT("ui.soldier.name_hint"))).Text(FText::AsCultureInvariant(UWowUserSettings::Get().PlayerName))
							.SelectAllTextWhenFocused(true).ClearKeyboardFocusOnCommit(false)
							.OnTextChanged_Lambda([this](const FText& T) {
								if (T.ToString().Len() > MaxName)
								{
									NameBox->SetText(FText::AsCultureInvariant(T.ToString().Left(MaxName)));
								}
							})
							.OnTextCommitted_Lambda([this](const FText& T, ETextCommit::Type) { Rename(T); })
					]
				]
			];
		// His face and clothes, where the look has more than one of them (UWowUserSettings::Faces, Cloths).
		const auto Pick = [this, &Side](const TCHAR* Key, const TArray<FString>& All, int32 UWowUserSettings::*Which) {
			if (All.Num() < 2)
			{
				return;
			}
			TSharedRef<SWowChoiceRow> Row = SNew(SWowChoiceRow).Name(Str(Key)).bLoops(true).Count([&All]() { return All.Num(); }).NameOf([&All](int32 I) { return Str(All[FMath::Clamp(I, 0, All.Num() - 1)]); })
				.Get([Which]() { return UWowUserSettings::Get().*Which; }).Set([Which](int32 I) {
					if (UWowUserSettings* U = UWowUserSettings::Mutable())
					{
						U->*Which = I;
						U->Changed();
					}
				});
			Side->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)[Row];
			if (!Start)
			{
				Start = Row;
			}
		};
		Pick(TEXT("ui.soldier.face"), UWowUserSettings::Faces(), &UWowUserSettings::SoldierFace);
		Pick(TEXT("ui.soldier.cloth"), UWowUserSettings::Cloths(), &UWowUserSettings::SoldierCloth);
		TSharedRef<SWowButton> Arms = SNew(SWowButton).Icon("wpn_assault_rifle").Text(Str(TEXT("ui.soldier.arms"))).OnPress([S]() { S->Go(EWowPage::Weapons); });
		if (!Start)
		{
			Start = Arms;
		}
		Side->AddSlot().AutoHeight().Padding(0.f, 14.f, 0.f, 10.f)[Heading(TEXT("ui.soldier.kit"))];
		Side->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 18.f)[SNew(SBox).HeightOverride(238.f)[SNew(SWowDrawing).Draw([this, S](const FWowPen& Pen, double) { DrawKit(Pen, *S); })]];
		Side->AddSlot().AutoHeight()[Arms];
		Side->AddSlot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)[SNew(SWowButton).Icon("vest_2").Text(Str(TEXT("wardrobe.title"))).OnPress([S]() { WowPages::StoreSide = 0; S->Go(EWowPage::Store); })];
		// (Where nothing keeps accounts there is nothing to show of one.)
		if (const UWowAccountSubsystem* Kept = UWowAccountSubsystem::Of(Of.Owner()); Kept && Kept->IsOn())
		{
			Side->AddSlot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)[SNew(SWowButton).Icon("ui_soldier").Text(Str(TEXT("account.title"))).OnPress([S]() { S->Go(EWowPage::Account); })];
		}
		ChildSlot
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBox).WidthOverride(600.f)[SNew(SWowPanel).Padding(FMargin(32.f, 28.f)).Shade(0.86f)[Side]]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f)[SNew(SSpacer)]
		];
	}
	virtual TSharedPtr<SWidget> First() const override { return Start; }
	virtual FText Title() const override { return Str(TEXT("ui.home.soldier")); }
	virtual void Closing() override
	{
		if (NameBox)
		{
			Rename(NameBox->GetText());
		}
	}
	virtual void AddPrompts(TArray<FWowPrompt>& Out) const override
	{
		Out.Add({EKeys::LeftMouseButton, EKeys::Gamepad_Right2D, Str(TEXT("ui.do.turn"))});
	}
	virtual bool Turned(float Degrees) override
	{
		if (const AWowMenuController* PC = Shell ? Cast<AWowMenuController>(Shell->Owner()) : nullptr)
		{
			if (PC->GetStage())
			{
				PC->GetStage()->Turn(Degrees);
			}
			return true;
		}
		return false;
	}

private:
	void Rename(const FText& T)
	{
		UWowUserSettings* S = UWowUserSettings::Mutable();
		const FString Name = T.ToString().TrimStartAndEnd().Left(MaxName);
		if (S && S->PlayerName != Name)
		{
			S->PlayerName = Name;
			S->Changed();
			if (UWowOnline* Online = Shell && Shell->Owner() ? UWowOnline::Get(Shell->Owner()) : nullptr)
			{
				Online->SetName(Name);
			}
		}
	}

	void DrawKit(const FWowPen& Pen, const SWowShell& S) const
	{
		const AWowMenuController* PC = Cast<AWowMenuController>(S.Owner());
		const AWowCharacter* Man = PC && PC->GetStage() ? PC->GetStage()->Soldier() : nullptr;
		if (!Man || !Man->GetWeapon())
		{
			return;
		}
		const FWowWeaponState& St = Man->GetWeapon()->GetState();
		const float W = Pen.Size.X;
		const auto Gun = [&Pen](FName Row, float From, float Wide, float High) {
			Pen.Box(Pen.Side(From, 0.f, Wide), {Wide, High}, Fade(Colour::Raised, 0.6f), Round(6.f), 0);
			const FSlateBrush* B = PictureOf(GunPicture(Row));
			const float Its = B->ImageSize.X / FMath::Max(1.f, B->ImageSize.Y);
			const FVector2f Room(Wide - 40.f, High - 30.f);
			const FVector2f Fit = Room.X / Room.Y > Its ? FVector2f(Room.Y * Its, Room.Y) : FVector2f(Room.X, Room.X / Its);
			Pen.Box(Pen.Side(From + Wide * 0.5f, High * 0.5f) - Fit * 0.5f, Fit, Colour::Sand, B, 1);
		};
		Gun(UWowUserSettings::Get().Primary, 0.f, W * 0.66f, 118.f);
		Gun("pistol", W * 0.66f + 10.f, W * 0.34f - 10.f, 118.f);
		const TPair<FName, int32> Kit[] = {{FName("grenade_frag"), St.Grenades}, {FName("grenade_smoke"), St.Smokes}, {FName("flashbang"), St.Flashes}, {FName("bandage"), St.Bandages},
			{FName("first_aid"), St.Kits}};
		const float Each = (W - 10.f * 4.f) / 5.f;
		for (int32 I = 0; I < UE_ARRAY_COUNT(Kit); ++I)
		{
			const float From = (Each + 10.f) * I;
			const float There = Kit[I].Value > 0 ? 1.f : 0.35f;
			Pen.Box(Pen.Side(From, 130.f, Each), {Each, 104.f}, Fade(Colour::Raised, 0.6f), Round(6.f), 0);
			Pen.Icon(Kit[I].Key, Pen.Side(From + Each * 0.5f, 130.f + 40.f), 46.f, Fade(Colour::Sand, There), 1);
			Counts[I].SetNumber(Kit[I].Value);
			Pen.Text(Counts[I], Pen.Side(From + Each * 0.5f, 130.f + 82.f), Fade(Colour::Bright, There), {0.5f, 0.5f}, 2);
		}
	}

	static constexpr int32 MaxName = 18;
	TSharedPtr<SEditableText> NameBox;
	TSharedPtr<SWidget> Start;
	mutable FWowLabel Counts[5] = {FWowLabel(15.f, true), FWowLabel(15.f, true), FWowLabel(15.f, true), FWowLabel(15.f, true), FWowLabel(15.f, true)};
};

// ---------------------------------------------------------------- Credits

class SWowCredits : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowCredits) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell&)
	{
		static const FScrollBoxStyle Plain = FScrollBoxStyle().SetBottomShadowBrush(FSlateNoResource()).SetTopShadowBrush(FSlateNoResource());
		ChildSlot.HAlign(HAlign_Center)
		[
			SNew(SBox).WidthOverride(1240.f)
			[
				SAssignNew(Roll, SScrollBox).Style(&Plain).ScrollBarVisibility(EVisibility::Collapsed).WheelScrollMultiplier(3.f)
			]
		];
		// Content/Data/Credits/credits.json, made by Tools/make_data.py from the list both games share.
		FString Text;
		TSharedPtr<FJsonObject> Root;
		if (!FFileHelper::LoadFileToString(Text, *(FPaths::ProjectContentDir() / TEXT("Data/Credits/credits.json")))
			|| !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Root) || !Root)
		{
			return;
		}
		Add(SNew(SBox).HAlign(HAlign_Center)[SNew(SWowPicture).Picture(FName("logo_emblem")).bWhole(true).Extent(FVector2D(170.0, 170.0))], 24.f);
		Add(Centred(Str(TEXT("game.title")), 46.f, true, FLinearColor::White), 8.f);
		Add(Centred(Str(TEXT("ui.credits.lead")), 20.f, false, Colour::Dim), 40.f);
		for (const TSharedPtr<FJsonValue>& SectionValue : Root->GetArrayField(TEXT("sections")))
		{
			const TSharedPtr<FJsonObject> Section = SectionValue->AsObject();
			Add(Centred(Str(Section->GetStringField(TEXT("title"))), 27.f, true, Colour::Bright), 6.f);
			Add(SNew(SBox).HAlign(HAlign_Center)[SNew(SWowPicture).Picture(FName("band_najdi")).Tint(Colour::Brass).Extent(FVector2D(168.0, 12.0))], 18.f);
			for (const TSharedPtr<FJsonValue>& ItemValue : Section->GetArrayField(TEXT("items")))
			{
				const TSharedPtr<FJsonObject> Item = ItemValue->AsObject();
				const FString What = Item->GetStringField(TEXT("what"));
				FString By = Item->GetStringField(TEXT("who"));
				const FString Licence = Item->GetStringField(TEXT("licence"));
				By += (By.IsEmpty() || Licence.IsEmpty() ? TEXT("") : TEXT("  \u00B7  ")) + Licence;
				Add(Centred(FText::AsCultureInvariant(What), 21.f, true, Colour::Sand), By.IsEmpty() ? 2.f : 1.f);
				if (!By.IsEmpty())
				{
					Add(Centred(FText::AsCultureInvariant(By), 19.f, false, Colour::Dim), 1.f);
				}
				Add(Centred(FText::AsCultureInvariant(Item->GetStringField(TEXT("link"))), 18.f, false, Colour::Faint), 18.f);
			}
			Add(SNew(SSpacer).Size(FVector2D(1.0, 26.0)), 0.f);
		}
		Add(SNew(SSpacer).Size(FVector2D(1.0, 200.0)), 0.f);
	}
	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual TSharedPtr<SWidget> First() const override { return ConstCastSharedRef<SWidget>(AsShared()); }
	virtual FText Title() const override { return Str(TEXT("ui.home.credits")); }
	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override
	{
		SWowPage::Tick(Geo, Now, Dt);
		// It rolls by itself, and waits a while after a hand has moved it.
		Rest = FMath::Max(0.f, Rest - Dt);
		if (Rest <= 0.f)
		{
			Roll->SetScrollOffset(Roll->GetScrollOffset() + Dt * 42.f);
		}
	}
	virtual FNavigationReply OnNavigation(const FGeometry&, const FNavigationEvent& Event) override
	{
		const EUINavigation Way = Event.GetNavigationType();
		if (Way == EUINavigation::Up || Way == EUINavigation::Down)
		{
			Rest = 2.5f;
			Roll->SetScrollOffset(FMath::Max(0.f, Roll->GetScrollOffset() + (Way == EUINavigation::Down ? 130.f : -130.f)));
		}
		return FNavigationReply::Stop();
	}
	virtual FReply OnPreviewMouseButtonDown(const FGeometry&, const FPointerEvent&) override
	{
		Rest = 2.5f;
		return FReply::Unhandled();
	}
	virtual void AddPrompts(TArray<FWowPrompt>& Out) const override { Out.RemoveAt(0); }

private:
	static TSharedRef<STextBlock> Centred(const FText& T, float Size, bool bBold, const FLinearColor& C)
	{
		const TSharedRef<STextBlock> Line = Words(T, Size, bBold, C, true);
		Line->SetJustification(ETextJustify::Center);
		return Line;
	}
	void Add(const TSharedRef<SWidget>& W, float Gap) { Roll->AddSlot().Padding(0.f, 0.f, 0.f, Gap)[W]; }

	TSharedPtr<SScrollBox> Roll;
	float Rest = 2.5f;
};

// ----------------------------------------------------------------

TSharedRef<SWowPage> WowPages::Make(EWowPage Which, SWowShell& Shell)
{
	switch (Which)
	{
	case EWowPage::Play:
		return SNew(SWowPlay, Shell);
	case EWowPage::Maps:
		return SNew(SWowPlaces, Shell);
	case EWowPage::Together:
		return Together(Shell);
	case EWowPage::Players:
		return Players(Shell);
	case EWowPage::Weapons:
		return SNew(SWowGuns, Shell);
	case EWowPage::Soldier:
		return SNew(SWowSoldierPage, Shell);
	case EWowPage::Store:
		return Store(Shell);
	case EWowPage::Account:
		return Account(Shell);
	case EWowPage::Settings:
		return Settings(Shell);
	case EWowPage::Credits:
		return SNew(SWowCredits, Shell);
	default:
		if (Shell.IsPause())
		{
			return SNew(SWowPauseHome, Shell);
		}
		return SNew(SWowHome, Shell);
	}
}
