// Playing with others: the squad and its code, friends on the same network, a quick match, rooms to open
// and to join; and, over a match, who plays in it (muting, reporting, the room's code). What all of it
// does is UWowOnline's (Online/WowOnline.h); these pages show it and press its buttons.
#include "UI/WowShell.h"

#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowUserSettings.h"
#include "Online/WowOnline.h"
#include "Online/WowPacks.h"
#include "Player/WowPlayerController.h"
#include "Styling/SlateTypes.h"
#include "UI/WowHudGlass.h"
#include "UI/WowUiSubsystem.h"
#include "Widgets/Input/SEditableText.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#include <algorithm>

namespace
{
	using namespace WowUi;

	TSharedRef<SWidget> Head(const TCHAR* Key) { return Words(Str(Key), 20.f, true, Colour::Brass); }

	// The cities a match can be opened in now: those on the disk.
	TArray<FWowOffer> Ready()
	{
		TArray<FWowOffer> All = UWowUiSubsystem::Maps();
		const UWowPacks* Packs = GEngine && GEngine->GameViewport ? UWowPacks::Of(GEngine->GameViewport->GetWorld()) : nullptr;
		All.RemoveAll([Packs](const FWowOffer& M) { return Packs && !Packs->IsHere(M.Id); });
		return All;
	}

	// A code as it is read out: three and three. (A space that does not break: with a plain one the two
	// halves change places in Arabic.)
	FText CodeText(const FString& Code)
	{
		return FText::AsCultureInvariant(Code.Len() == 6 ? Code.Left(3) + TEXT("\u00A0") + Code.Mid(3) : Code);
	}

	FText Of(const TArray<FWowOffer>& All, const FString& Id)
	{
		const FWowOffer* O = All.FindByPredicate([&Id](const FWowOffer& M) { return M.Id.ToString().Equals(Id, ESearchCase::IgnoreCase); });
		return O ? Str(O->NameKey) : FText::GetEmpty();
	}

	// The modes several may play: a mission is one man's, and life needs its own server.
	TArray<FWowOffer> Kinds()
	{
		return UWowUiSubsystem::Modes().FilterByPredicate([](const FWowOffer& M) { return M.Id != FName("story") && M.Id != FName("life"); });
	}

	// A line of a list: somebody, or a room. What it is, a word on it, and at its end how it stands.
	class SWowLine : public SWowItem
	{
	public:
		SLATE_BEGIN_ARGS(SWowLine) : _bFaint(false), _EndTint(Colour::Dim) {}
			SLATE_ARGUMENT(FName, Icon)
			SLATE_ARGUMENT(FText, Name)
			SLATE_ARGUMENT(FText, Note)
			SLATE_ARGUMENT(FText, End)
			SLATE_ARGUMENT(FName, EndIcon)
			SLATE_ARGUMENT(bool, bFaint)
			SLATE_ARGUMENT(FLinearColor, EndTint)
			SLATE_ARGUMENT(TFunction<void()>, OnPress)
		SLATE_END_ARGS()

		void Construct(const FArguments& Args)
		{
			Icon = Args._Icon;
			EndIcon = Args._EndIcon;
			bFaint = Args._bFaint;
			EndTint = Args._EndTint;
			Name.Set(Args._Name);
			Note.Set(Args._Note);
			End.Set(Args._End);
			OnPress = Args._OnPress;
			Tall = 58.f;
			SetCanTick(true);
		}

	protected:
		virtual void Draw(const FWowPen& Pen) const override
		{
			const float H = Pen.Size.Y, There = bFaint ? 0.5f : 1.f;
			Pen.Box({0.f, 0.f}, Pen.Size, FMath::Lerp(Fade(Colour::Raised, 0.42f), Fade(Rgb(0x2B3A33), 0.94f), Lit), Round(6.f), 0);
			const float Bar = (H - 16.f) * Smooth(Lit);
			Pen.Box(Pen.Side(0.f, (H - Bar) * 0.5f, 4.f), {4.f, Bar}, Colour::Bright, nullptr, 1);
			Pen.Icon(Icon, Pen.Side(36.f, H * 0.5f), 28.f, Fade(FMath::Lerp(Colour::Dim, Colour::Bright, Lit), There), 1);
			const bool bNote = !Note.IsEmpty();
			Pen.Text(Name, Pen.Side(66.f, bNote ? H * 0.34f : H * 0.5f), Fade(FLinearColor::White, There), {Pen.Lead(), 0.5f}, 1, false);
			if (bNote)
			{
				Pen.Text(Note, Pen.Side(66.f, H * 0.72f), Fade(Colour::Dim, There), {Pen.Lead(), 0.5f}, 1, false);
			}
			float From = Pen.Size.X - 20.f;
			if (!EndIcon.IsNone())
			{
				Pen.Icon(EndIcon, Pen.Side(From - 12.f, H * 0.5f), 24.f, Fade(EndTint, There), 1);
				From -= 36.f;
			}
			Pen.Text(End, Pen.Side(From, H * 0.5f), Fade(EndTint, There), {1.f - Pen.Lead(), 0.5f}, 1, false);
		}

		FName Icon, EndIcon;
		bool bFaint = false;
		FLinearColor EndTint;
		FWowLabel Name{16.f, true};
		FWowLabel Note{12.f};
		FWowLabel End{14.f, true};
	};

	FText PingText(int32 Ms) { return Ms < 0 ? FText::GetEmpty() : Fill(TEXT("together.ping"), {{TEXT("n"), Number(Ms)}}); }

	FName HandIcon(Wow::Online::Hand Hand)
	{
		return Hand == Wow::Online::Hand::Touch ? FName("btn_fire") : Hand == Wow::Online::Hand::Pad ? FName("ui_gamepad") : FName("ui_mouse");
	}
}

// ---------------------------------------------------------------- Together

class SWowTogetherPage : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowTogetherPage) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& InShell)
	{
		Shell = &InShell;
		Online = UWowOnline::Get(InShell.Owner());
		const UWowUserSettings& S = UWowUserSettings::Get();
		const TArray<FWowOffer> All = Kinds();
		Mode = FMath::Max(0, All.IndexOfByPredicate([&S](const FWowOffer& M) { return M.Id == S.LastMode; }));
		Hour = FMath::Max(0, UWowUiSubsystem::Hours().IndexOfByPredicate([&S](const FWowOffer& H) { return H.Id == S.LastTime; }));
		Side = FMath::Max(0, UWowUiSubsystem::Squads().IndexOfByKey(S.LastSquad));
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().FillHeight(1.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(0.62f).Padding(0.f, 0.f, 24.f, 0.f)
				[
					SNew(SWowPanel).Padding(FMargin(26.f, 20.f)).Shade(0.88f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 10.f)[Head(TEXT("together.code"))]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 18.f)[CodeBox()]
						+ SVerticalBox::Slot().AutoHeight()[SAssignNew(SquadPlace, SVerticalBox)]
						+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 14.f, 4.f, 8.f)[Head(TEXT("together.friends"))]
						+ SVerticalBox::Slot().FillHeight(1.f)[SAssignNew(FriendList, SWowColumn)]
					]
				]
				+ SHorizontalBox::Slot().FillWidth(1.f)
				[
					SNew(SWowPanel).Padding(FMargin(26.f, 20.f)).Shade(0.88f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().AutoHeight()[Wishes()]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 12.f, 0.f, 0.f)
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.2f).Padding(0.f, 0.f, 8.f, 0.f)[QuickButton.ToSharedRef()]
							+ SHorizontalBox::Slot().FillWidth(1.f).Padding(8.f, 0.f, 0.f, 0.f)
							[
								SNew(SWowButton).Icon("ui_globe").Text(Str(TEXT("together.open"))).Height(64.f).OnPress([this]() { if (Online) { Online->OpenRoom(Wish(false)); } })
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 16.f, 4.f, 8.f)[Head(TEXT("together.rooms"))]
						+ SVerticalBox::Slot().FillHeight(1.f)[SAssignNew(RoomList, SWowColumn)]
					]
				]
			]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)[Standing()]
		];
		if (Online)
		{
			Online->WatchRooms(true);
			Told = Online->OnChanged.AddSP(this, &SWowTogetherPage::Refresh);
		}
		Refresh();
	}

	virtual ~SWowTogetherPage() override { Closing(); }
	virtual void Closing() override
	{
		if (Online && Told.IsValid())
		{
			Online->OnChanged.Remove(Told);
			Told.Reset();
			Online->WatchRooms(false);
			Online->ClearTrouble();
		}
	}
	virtual TSharedPtr<SWidget> First() const override { return QuickButton; }
	virtual FText Title() const override { return Str(TEXT("ui.home.together")); }

private:
	// ---- What is wanted ----
	FWowWish Wish(bool bQuick) const
	{
		FWowWish W;
		const TArray<FWowOffer> All = Kinds();
		const TArray<FWowOffer> Maps = Ready();
		W.Mode = All.IsValidIndex(Mode) ? All[Mode].Id.ToString() : FString(TEXT("tdm"));
		W.City = Maps.IsValidIndex(City - 1) ? Maps[City - 1].Id.ToString() : FString(TEXT("any"));
		W.Time = UWowUiSubsystem::Hours().IsValidIndex(Hour) ? UWowUiSubsystem::Hours()[Hour].Id.ToString() : FString();
		const TArray<int32>& Sides = UWowUiSubsystem::Squads();
		// (Every man for himself has no sides to size.)
		W.Size = W.Mode == TEXT("ffa") || !Sides.IsValidIndex(Side) ? 0 : Sides[Side] * 2;
		W.bPrivate = !bQuick && bPrivate;
		W.bMixed = Online && Online->IsMixed();
		return W;
	}

	void Keep() const
	{
		if (UWowUserSettings* S = UWowUserSettings::Mutable())
		{
			const TArray<FWowOffer> All = Kinds();
			S->LastMode = All.IsValidIndex(Mode) ? All[Mode].Id : S->LastMode;
			S->LastTime = UWowUiSubsystem::Hours().IsValidIndex(Hour) ? UWowUiSubsystem::Hours()[Hour].Id : S->LastTime;
			S->LastSquad = UWowUiSubsystem::Squads().IsValidIndex(Side) ? UWowUiSubsystem::Squads()[Side] : S->LastSquad;
			S->Changed();
		}
	}

	TSharedRef<SWidget> Wishes()
	{
		SAssignNew(QuickButton, SWowButton).Look(SWowButton::ELook::Main).Icon("ui_play").Text(Str(TEXT("together.quick"))).Height(64.f).TextSize(26.f)
			.OnPress([this]() { if (Online) { Online->Quick(Wish(true)); } });
		const TSharedRef<SVerticalBox> Rows = SNew(SVerticalBox);
		const auto Row = [this, &Rows](const TCHAR* Key, TFunction<int32()> Count, TFunction<FText(int32)> NameOf, int32 SWowTogetherPage::*Which) {
			Rows->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 5.f)
			[
				SNew(SBox).HeightOverride(50.f)
				[
					SNew(SWowChoiceRow).Name(Str(Key)).bLoops(true).Count(MoveTemp(Count)).NameOf(MoveTemp(NameOf)).Get([this, Which]() { return this->*Which; })
						.Set([this, Which](int32 I) { this->*Which = I; Keep(); })
				]
			];
		};
		Row(TEXT("together.mode"), []() { return Kinds().Num(); }, [](int32 I) { const TArray<FWowOffer> K = Kinds(); return K.IsValidIndex(I) ? Str(K[I].NameKey) : FText::GetEmpty(); }, &SWowTogetherPage::Mode);
		Row(TEXT("together.city"), []() { return Ready().Num() + 1; }, [](int32 I) {
			const TArray<FWowOffer> M = Ready();
			return M.IsValidIndex(I - 1) ? Str(M[I - 1].NameKey) : Str(TEXT("together.any_city"));
		}, &SWowTogetherPage::City);
		Row(TEXT("ui.play.time"), []() { return UWowUiSubsystem::Hours().Num(); }, [](int32 I) { return UWowUiSubsystem::Hours().IsValidIndex(I) ? Str(UWowUiSubsystem::Hours()[I].NameKey) : FText::GetEmpty(); }, &SWowTogetherPage::Hour);
		Row(TEXT("ui.play.squad"), []() { return UWowUiSubsystem::Squads().Num(); }, [](int32 I) {
			const TArray<int32>& N = UWowUiSubsystem::Squads();
			return N.IsValidIndex(I) ? WowUi::Fill(TEXT("ui.squad.vs"), {{TEXT("n"), Number(N[I])}}) : FText::GetEmpty();
		}, &SWowTogetherPage::Side);
		Rows->AddSlot().AutoHeight()
		[
			SNew(SBox).HeightOverride(50.f)
			[
				SNew(SWowSwitchRow).Name(Str(TEXT("together.private"))).Get([]() { return bPrivate; }).Set([](bool bOn) { bPrivate = bOn; })
			]
		];
		return Rows;
	}

	// ---- The code somebody read out (or a computer's address) ----
	TSharedRef<SWidget> CodeBox()
	{
		static FEditableTextStyle Style;
		Style.SetFont(Font(20.f, true)).SetColorAndOpacity(FLinearColor::White).SetBackgroundImageSelected(*Flat()).SetCaretImage(*Flat());
		return SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f).Padding(0.f, 0.f, 10.f, 0.f)
			[
				SNew(SBox).HeightOverride(58.f)
				[
					SNew(SOverlay)
					+ SOverlay::Slot()
					[
						SNew(SWowDrawing).Draw([this](const FWowPen& Pen, double) {
							const bool bWriting = Box && Box->HasAnyUserFocus().IsSet();
							Pen.Box({0.f, 0.f}, Pen.Size, Rgb(0x070B0A, 0.8f), Round(6.f), 0);
							Pen.Box({0.f, 0.f}, Pen.Size, FLinearColor::White, Frame(6.f, 1.5f, bWriting ? Colour::Bright : Colour::Edge), 1);
						})
					]
					+ SOverlay::Slot().Padding(18.f, 0.f).VAlign(VAlign_Center)
					[
						SAssignNew(Box, SEditableText).Style(&Style).HintText(Str(TEXT("together.code_hint"))).SelectAllTextWhenFocused(true).ClearKeyboardFocusOnCommit(false)
							.OnTextCommitted_Lambda([this](const FText&, ETextCommit::Type How) { if (How == ETextCommit::OnEnter) { Use(); } })
					]
				]
			]
			+ SHorizontalBox::Slot().AutoWidth()[SNew(SWowButton).Text(Str(TEXT("together.enter"))).Width(130.f).Height(58.f).OnPress([this]() { Use(); })];
	}

	void Use()
	{
		const FString Said = Box ? Box->GetText().ToString().TrimStartAndEnd() : FString();
		if (!Online || Said.IsEmpty())
		{
			return;
		}
		// (A dot or a colon: a computer's address, not a code.)
		if (Said.Contains(TEXT(".")) || Said.Contains(TEXT(":")))
		{
			Online->JoinByAddress(Said);
		}
		else
		{
			Online->UseCode(Said);
		}
	}

	// ---- How it stands: looking, joining, the way back, what went wrong ----
	bool IsBusy() const { return Online && (Online->Seek().State != FWowSeek::EState::None || Online->IsReturning() || Online->IsUsingCode() || Online->Squad().bAsking); }

	FText Said() const
	{
		if (!Online)
		{
			return Str(TEXT("together.idle"));
		}
		if (Online->IsReturning())
		{
			return WowUi::Fill(TEXT("together.returning"), {{TEXT("n"), Number(FMath::CeilToInt(Online->ReturnSeconds()))}});
		}
		const FWowSeek& Seek = Online->Seek();
		const FText For = Number(FMath::Max(0, FMath::FloorToInt(FPlatformTime::Seconds() - Seek.Since)));
		switch (Seek.State)
		{
		case FWowSeek::EState::Looking: return WowUi::Fill(Seek.bNobody ? TEXT("together.no_server") : TEXT("together.looking"), {{TEXT("n"), For}});
		case FWowSeek::EState::Starting: return Str(TEXT("together.starting"));
		case FWowSeek::EState::Going: return Str(TEXT("together.going"));
		default: break;
		}
		if (Online->IsUsingCode() || Online->Squad().bAsking)
		{
			return Str(TEXT("together.asking"));
		}
		if (!Online->Trouble().IsEmpty())
		{
			return Str(Online->Trouble());
		}
		return Online->CanReturn() ? Str(TEXT("together.kept")) : Str(TEXT("together.idle"));
	}

	TSharedRef<SWidget> Standing()
	{
		return SNew(SBox).HeightOverride(64.f)
		[
			SNew(SWowPanel).Padding(FMargin(24.f, 6.f, 8.f, 6.f)).Shade(0.92f).bPattern(false)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 14.f, 0.f)
				[
					SNew(SWowDrawing).Extent(FVector2D(30.0, 30.0)).Draw([this](const FWowPen& Pen, double Now) {
						const bool bBad = !IsBusy() && Online && !Online->Trouble().IsEmpty();
						if (IsBusy())
						{
							const float A = static_cast<float>(FMath::Fmod(Now * 300.0, 360.0));
							Pen.Ring(Pen.Size * 0.5f, 11.f, Colour::Bright, 3.f, A, A + 250.f, 1);
							return;
						}
						Pen.Icon(bBad ? "ui_warning" : "ui_globe", Pen.Size * 0.5f, 28.f, bBad ? Colour::Red : Colour::Dim, 1);
					})
				]
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[Words(TAttribute<FText>::CreateSP(this, &SWowTogetherPage::Said), 20.f, false, Colour::Sand)]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
				[
					SNew(SBox).Visibility_Lambda([this]() { return IsBusy() || (Online && Online->CanReturn()) ? EVisibility::Visible : EVisibility::Hidden; })
					[
						SNew(SWowButton).Width(220.f).Height(48.f)
							.Text(TAttribute<FText>::CreateLambda([this]() { return Str(!IsBusy() ? TEXT("together.return") : Online->IsReturning() ? TEXT("together.give_up") : TEXT("together.cancel")); }))
							.OnPress([this]() { Stop(); })
					]
				]
			]
		];
	}

	void Stop()
	{
		if (!Online)
		{
			return;
		}
		if (Online->IsReturning())
		{
			Online->GiveUpReturning();
		}
		else if (IsBusy())
		{
			Online->StopLooking();
			if (Online->Squad().bAsking)
			{
				Online->LeaveSquad();
			}
		}
		else
		{
			Online->Return();
		}
	}

	// ---- The squad, the friends, the rooms: made again when they are others ----
	void Refresh()
	{
		if (!Online)
		{
			return;
		}
		FString Now;
		const FWowSquad& Squad = Online->Squad();
		Now += Squad.bIn ? Squad.Code : FString(TEXT("-"));
		for (const FWowMate& M : Squad.Mates)
		{
			Now += FString::Printf(TEXT("|%s,%s,%d%d%d"), *M.Id, *M.Name, static_cast<int32>(M.Hand), M.bLeads, M.bMe);
		}
		if (Now != SquadShown)
		{
			SquadShown = Now;
			FillSquad(Squad);
		}
		Now.Reset();
		// Those on this network now, then those played with before who are not.
		std::vector<Wow::Online::Friend> People = Online->Friends().Near();
		const size_t Near = People.size();
		for (const Wow::Online::Friend& F : Online->Friends().Known())
		{
			if (std::none_of(People.begin(), People.end(), [&F](const Wow::Online::Friend& N) { return N.Id == F.Id; }))
			{
				People.push_back(F);
			}
		}
		for (size_t I = 0; I < People.size(); ++I)
		{
			const FString Id = UTF8_TO_TCHAR(People[I].Id.c_str());
			Now += FString::Printf(TEXT("|%s,%s,%d%d%d"), *Id, UTF8_TO_TCHAR(People[I].Name.c_str()), I < Near, People[I].bBusy, Online->WasInvited(Id));
		}
		if (Now != FriendsShown || !bFilled)
		{
			FriendsShown = Now;
			FillFriends(People, Near);
		}
		Now.Reset();
		const TArray<FWowRoom> Rooms = Online->Rooms();
		for (const FWowRoom& R : Rooms)
		{
			Now += FString::Printf(TEXT("|%s,%s,%s,%s,%d/%d,%d,%d%d"), *R.Id, *R.Name, *R.Mode, *R.City, R.Players, R.Size, R.PingMs / 10, R.bPrivate, R.bOtherVersion);
		}
		if (Now != RoomsShown || !bFilled)
		{
			RoomsShown = Now;
			FillRooms(Rooms);
		}
		bFilled = true;
	}

	void FillSquad(const FWowSquad& Squad)
	{
		SquadPlace->ClearChildren();
		SquadPlace->AddSlot().AutoHeight().Padding(4.f, 0.f, 4.f, 8.f)[Head(TEXT("together.squad"))];
		if (!Squad.bIn)
		{
			SquadPlace->AddSlot().AutoHeight()[SNew(SWowButton).Icon("hud_ally").Text(Str(TEXT("together.make"))).Height(58.f).OnPress([this]() { Online->MakeSquad(); })];
			SquadPlace->AddSlot().AutoHeight().Padding(4.f, 8.f, 4.f, 0.f)[Words(Str(TEXT("together.make_hint")), 17.f, false, Colour::Dim, true)];
			return;
		}
		SquadPlace->AddSlot().AutoHeight().Padding(4.f, 0.f, 4.f, 8.f)
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[Words(Str(TEXT("together.tell_code")), 18.f, false, Colour::Sand)]
			+ SHorizontalBox::Slot().AutoWidth()[Words(CodeText(Squad.Code), 40.f, true, Colour::Bright)]
		];
		for (const FWowMate& M : Squad.Mates)
		{
			const FString Id = M.Id;
			const bool bMay = !M.bMe && Online->CanKick();
			SquadPlace->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)
			[
				SNew(SWowLine).Icon(HandIcon(M.Hand)).Name(FText::AsCultureInvariant(M.Name)).EndTint(M.bLeads ? Colour::Bright : Colour::Dim)
					.End(M.bLeads ? Str(TEXT("together.leader")) : bMay ? Str(TEXT("together.kick")) : M.bMe ? Str(TEXT("together.you")) : FText::GetEmpty())
					.OnPress([this, Id, bMay]() { if (bMay) { Online->KickMate(Id); } })
			];
		}
		SquadPlace->AddSlot().AutoHeight().Padding(0.f, 4.f, 0.f, 0.f)[SNew(SWowButton).Look(SWowButton::ELook::Danger).Icon("ui_leave").Text(Str(TEXT("together.leave_squad"))).Height(52.f).OnPress([this]() { Online->LeaveSquad(); })];
	}

	void FillFriends(const std::vector<Wow::Online::Friend>& People, size_t Near)
	{
		FriendList->Clear();
		if (People.empty())
		{
			FriendList->Add(Words(Str(TEXT("together.no_friends")), 17.f, false, Colour::Dim, true), false);
			return;
		}
		for (size_t I = 0; I < People.size(); ++I)
		{
			const Wow::Online::Friend& F = People[I];
			const FString Id = UTF8_TO_TCHAR(F.Id.c_str());
			const bool bNear = I < Near, bAsked = Online->WasInvited(Id), bMay = bNear && !bAsked && !F.bBusy;
			FriendList->Add(SNew(SWowLine).Icon("ui_soldier").Name(FText::AsCultureInvariant(FString(UTF8_TO_TCHAR(F.Name.c_str())))).bFaint(!bNear)
				.EndTint(bMay ? Colour::Bright : Colour::Dim)
				.End(Str(!bNear ? TEXT("together.away") : bAsked ? TEXT("together.invited") : F.bBusy ? TEXT("together.busy") : TEXT("together.invite")))
				.OnPress([this, Id, bMay]() { if (bMay) { Online->Invite(Id); } }));
		}
	}

	void FillRooms(const TArray<FWowRoom>& Rooms)
	{
		RoomList->Clear();
		if (Rooms.IsEmpty())
		{
			RoomList->Add(Words(Str(TEXT("together.no_rooms")), 17.f, false, Colour::Dim, true), false);
			return;
		}
		const TArray<FWowOffer> Maps = UWowUiSubsystem::Maps();
		for (const FWowRoom& R : Rooms)
		{
			const FWowOffer* Kind = UWowUiSubsystem::FindMode(FName(*R.Mode));
			const bool bFull = R.Players >= R.Size;
			const FText Count = WowUi::Fill(TEXT("together.count"), {{TEXT("n"), Number(R.Players)}, {TEXT("of"), Number(R.Size)}});
			const FText Ping = PingText(R.PingMs);
			RoomList->Add(SNew(SWowLine).Icon(Kind ? Kind->Icon : FName("mode_tdm")).Name(WowUi::Fill(TEXT("together.room_of"), {{TEXT("who"), FText::AsCultureInvariant(R.Name)}}))
				.Note(FText::Format(INVTEXT("{0}  \u00B7  {1}"), Kind ? Str(Kind->NameKey) : FText::AsCultureInvariant(R.Mode), Of(Maps, R.City))).bFaint(R.bOtherVersion || bFull)
				.EndIcon(R.bPrivate ? FName("ui_lock") : FName()).EndTint(R.bOtherVersion ? Colour::Red : Colour::Bright)
				.End(R.bOtherVersion ? Str(TEXT("together.other_version")) : Ping.IsEmpty() ? Count : FText::Format(INVTEXT("{0}  \u00B7  {1}"), Count, Ping))
				.OnPress([this, R]() {
					if (R.bPrivate)
					{
						Online->SetTrouble(TEXT("together.needs_code"));
						FSlateApplication::Get().SetAllUserFocus(Box, EFocusCause::SetDirectly);
						return;
					}
					Online->JoinRoom(R);
				}));
		}
	}

	UWowOnline* Online = nullptr;
	FDelegateHandle Told;
	int32 Mode = 0;
	int32 City = 0;   // 0: any of them
	int32 Hour = 0;
	int32 Side = 0;
	static bool bPrivate;
	bool bFilled = false;
	FString SquadShown = TEXT("?"), FriendsShown, RoomsShown;
	TSharedPtr<SWowButton> QuickButton;
	TSharedPtr<SEditableText> Box;
	TSharedPtr<SVerticalBox> SquadPlace;
	TSharedPtr<SWowColumn> FriendList;
	TSharedPtr<SWowColumn> RoomList;
};

bool SWowTogetherPage::bPrivate = false;

// ---------------------------------------------------------------- Who plays in this match

class SWowPlayersPage : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowPlayersPage) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& InShell)
	{
		Shell = &InShell;
		Online = UWowOnline::Get(InShell.Owner());
		const FString Code = !Online ? FString() : !Online->RoomCode().IsEmpty() ? Online->RoomCode() : Online->Squad().Code;
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 4.f, 12.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[Words(Str(TEXT("together.players_hint")), 18.f, false, Colour::Sand)]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 16.f, 0.f)[Words(Code.IsEmpty() ? FText::GetEmpty() : Str(TEXT("together.tell_code")), 18.f, false, Colour::Sand)]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[Words(CodeText(Code), 40.f, true, Colour::Bright)]
			]
			+ SVerticalBox::Slot().FillHeight(1.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(1.f).Padding(0.f, 0.f, 12.f, 0.f)[SNew(SWowPanel).Padding(FMargin(22.f, 18.f)).Shade(0.86f)[SAssignNew(Lists[0], SWowColumn)]]
				+ SHorizontalBox::Slot().FillWidth(1.f).Padding(12.f, 0.f, 0.f, 0.f)[SNew(SWowPanel).Padding(FMargin(22.f, 18.f)).Shade(0.86f)[SAssignNew(Lists[1], SWowColumn)]]
			]
		];
		Fill();
		RegisterActiveTimer(1.f, FWidgetActiveTimerDelegate::CreateLambda([this](double, float) { Fill(); return EActiveTimerReturnType::Continue; }));
	}
	virtual TSharedPtr<SWidget> First() const override { return Lists[0]->First() ? Lists[0]->First() : Lists[1]->First(); }
	virtual FText Title() const override { return Str(TEXT("together.players")); }

private:
	void Fill()
	{
		const TArray<FWowSomeone> All = Online ? Online->Players() : TArray<FWowSomeone>();
		FString Now;
		int32 Mine = 0;
		for (const FWowSomeone& S : All)
		{
			Now += FString::Printf(TEXT("|%d,%s,%d,%d,%d,%d,%d%d%d"), S.PlayerId, *S.Name, S.Team, S.Kills, S.Deaths, S.PingMs / 10, S.bMuted, S.bReported, S.bTalks);
			Mine = S.bMe ? S.Team : Mine;
		}
		if (Now == Shown)
		{
			return;
		}
		// (The hand stays on the same one of the list.)
		const bool bHand = Lists[0]->HasFocusedDescendants() || Lists[1]->HasFocusedDescendants();
		Shown = Now;
		TSharedPtr<SWidget> Again;
		for (int32 Side = 0; Side < 2; ++Side)
		{
			Lists[Side]->Clear();
			Lists[Side]->Add(Head(Side == 0 ? TEXT("together.my_side") : TEXT("together.their_side")), false);
			for (const FWowSomeone& S : All)
			{
				if ((S.Team == Mine) != (Side == 0))
				{
					continue;
				}
				const int32 Id = S.PlayerId;
				const bool bPerson = !S.bBot && !S.bMe;
				const FText Score = WowUi::Fill(TEXT("together.score"), {{TEXT("k"), Number(S.Kills)}, {TEXT("d"), Number(S.Deaths)}});
				const FText Note = S.bBot ? Str(TEXT("together.bot")) : S.bMe ? Str(TEXT("together.you")) : S.bReported ? Str(TEXT("together.reported")) : S.bMuted ? Str(TEXT("together.muted")) : PingText(S.PingMs);
				TSharedRef<SWowLine> Line = SNew(SWowLine).Icon(S.bTalks ? FName("btn_mic") : S.bBot ? FName("ui_soldier") : HandIcon(S.Hand)).Name(WowHud::NameOf(S.Name)).Note(Note).End(Score)
					.EndIcon(S.bMuted ? FName("ui_close") : FName()).bFaint(S.bBot).OnPress([this, Id, bPerson, S]() { if (bPerson) { AskAbout(S); } });
				Lists[Side]->Add(Line);
				Again = LastAsked == Id ? TSharedPtr<SWidget>(Line) : Again;
			}
		}
		if (bHand)
		{
			FSlateApplication::Get().SetAllUserFocus(Again ? Again : First(), EFocusCause::SetDirectly);
		}
	}

	// Muting is undone the same way; a report is asked about after it.
	void AskAbout(const FWowSomeone& S)
	{
		const int32 Id = S.PlayerId;
		LastAsked = Id;
		const bool bMute = !S.bMuted;
		Online->Mute(Id, bMute);
		Fill();
		if (bMute && !S.bReported)
		{
			Shell->Ask(WowHud::NameOf(S.Name), Str(TEXT("together.report_ask")), Str(TEXT("together.report")), Str(TEXT("together.only_mute")), [this, Id]() { Online->Report(Id, 2); });
		}
	}

	UWowOnline* Online = nullptr;
	TSharedPtr<SWowColumn> Lists[2];
	FString Shown = TEXT("?");
	int32 LastAsked = -1;
};

// ----------------------------------------------------------------

TSharedRef<SWowPage> WowPages::Together(SWowShell& Shell) { return SNew(SWowTogetherPage, Shell); }
TSharedRef<SWowPage> WowPages::Players(SWowShell& Shell) { return SNew(SWowPlayersPage, Shell); }
