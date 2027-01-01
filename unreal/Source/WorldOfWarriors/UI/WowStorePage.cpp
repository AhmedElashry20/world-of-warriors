// The store and the wardrobe: what he wears, the cities' collection, clothes, weapons' paints, parachutes and
// the season's pass. Whatever the hand is on, the soldier beside the page has on; what it costs is on its card,
// and nothing is bought without a question first. The rules are Rules/WowWardrobe.h's, what he has UWowStore's.
#include "UI/WowShell.h"

#include "Engine/Texture2D.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowMenuMode.h"
#include "Online/WowStore.h"
#include "Player/WowOutfit.h"
#include "Player/WowPlayerController.h"
#include "UI/WowUiSubsystem.h"
#include "UObject/StrongObjectPtr.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/Text/STextBlock.h"

TOptional<Wow::Store::Outfit> WowPages::Trying;
bool WowPages::bGunLook = false;
bool WowPages::bWingLook = false;

namespace
{
	using namespace WowUi;
	namespace St = Wow::Store;

	constexpr int32 Across = 4;

	// The pictures of the cards (/Game/Wardrobe/Cards, made by Tools/wardrobe_cards.py): read when first drawn.
	const FSlateBrush* CardOf(const std::string& Grant)
	{
		static TMap<FString, TSharedPtr<FSlateBrush>> Brushes;
		static TArray<TStrongObjectPtr<UTexture2D>> Held;
		const FString Name = FString(UTF8_TO_TCHAR(Grant.c_str())).Replace(TEXT(":"), TEXT("_"));
		if (const TSharedPtr<FSlateBrush>* Known = Brushes.Find(Name))
		{
			return Known->Get();
		}
		UTexture2D* T = LoadObject<UTexture2D>(nullptr, *FString::Printf(TEXT("/Game/Wardrobe/Cards/C_%s.C_%s"), *Name, *Name), nullptr, LOAD_NoWarn | LOAD_Quiet);
		TSharedPtr<FSlateBrush> B;
		if (T)
		{
			Held.Emplace(T);
			B = MakeShared<FSlateBrush>();
			B->SetResourceObject(T);
			B->ImageSize = FVector2f(static_cast<float>(T->GetSizeX()), static_cast<float>(T->GetSizeY()));
		}
		Brushes.Add(Name, B);
		return B.Get();
	}

	// The outfit with `Grant` put on over it.
	St::Outfit With(const St::Outfit& On, const std::string& Grant)
	{
		St::Outfit Out = On;
		for (const std::string& P : UWowStore::Goods().Pieces(Grant))
		{
			const std::size_t At = P.find(':');
			if (P.substr(0, At) != "set")
			{
				Out[P.substr(0, At)] = P.substr(At + 1);
			}
		}
		if (Grant.compare(0, 4, "set:") == 0)
		{
			for (const char* Bare : {"top", "pants", "shoes", "head", "face"})
			{
				if (const St::Wardrobe::Set* Set = UWowStore::Wardrobe().SetOf(Grant.substr(4)); Set && Set->Pieces.count(Bare) == 0)
				{
					Out.erase(Bare);
				}
			}
		}
		return Out;
	}

	FText Coins(const TCHAR* Key, int64 N) { return Fill(Key, {{TEXT("n"), Number(N)}}); }

	void Coin(const FWowPen& Pen, FVector2f At, float Side, bool bElite, int32 Up = 3)
	{
		// (A star, and for elite a diamond in the brass's own light.)
		Pen.Icon(bElite ? FName("diamond") : FName("star8"), At, Side, bElite ? Rgb(0x8FD3E8) : Colour::Bright, Up, true);
	}
}

// ---------------------------------------------------------------- A card

// Something on a shelf longer than the screen: up and down are the shelf's to say.
class SWowShelved : public SWowItem
{
public:
	TFunction<FNavigationReply(EUINavigation)> OnWay;
	virtual FNavigationReply OnNavigation(const FGeometry& Geo, const FNavigationEvent& Event) override
	{
		const EUINavigation Way = Event.GetNavigationType();
		return OnWay && (Way == EUINavigation::Up || Way == EUINavigation::Down) ? OnWay(Way) : SWowItem::OnNavigation(Geo, Event);
	}
};

class SWowGoods : public SWowShelved
{
public:
	SLATE_BEGIN_ARGS(SWowGoods) {}
		SLATE_ARGUMENT(const St::Item*, Item)
		SLATE_ARGUMENT(TWeakObjectPtr<UWowStore>, Store)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args)
	{
		Item = Args._Item;
		Store = Args._Store;
		Wide = 226.f;
		Tall = 216.f;
		Name.Set(UWowStore::NameOf(Item->Grant));
		SetCanTick(true);
		Look();
	}
	// What he has has changed.
	void Look()
	{
		const UWowStore* S = Store.Get();
		if (!S)
		{
			return;
		}
		bOwned = St::OwnsAll(S->Mine(), S->Goods(), Item->Grant);
		bWorn = bOwned && S->IsWorn(Item->Grant);
		bGoal = S->Mine().Goal == Item->Id;
		const int32 Costs = St::PriceNow(S->Mine(), S->Goods(), *Item);
		bCan = Costs <= (Item->Stars > 0 ? S->Mine().Stars : S->Mine().Elite);
		Price.Set(bWorn ? Str(TEXT("shop.worn")) : bOwned ? Str(TEXT("shop.owned")) : Number(Costs));
	}

protected:
	virtual void Draw(const FWowPen& Pen) const override
	{
		const FVector2f S = Pen.Size;
		Pen.Box({0.f, 0.f}, S, FMath::Lerp(Fade(Colour::Panel, 0.88f), Fade(Rgb(0x2B3A33), 0.96f), Lit), Round(8.f), 0);
		if (const FSlateBrush* B = CardOf(Item->Grant))
		{
			const float Room = S.Y - 78.f, K = FMath::Min((S.X - 20.f) / B->ImageSize.X, Room / B->ImageSize.Y) * (1.f + 0.05f * Lit);
			const FVector2f Its(B->ImageSize.X * K, B->ImageSize.Y * K);
			Pen.Box(FVector2f(S.X * 0.5f, 8.f + Room * 0.5f) - Its * 0.5f, Its, FLinearColor::White, B, 1);
		}
		Pen.Box({0.f, S.Y - 66.f}, {S.X, 66.f}, Rgb(0x070B0A, 0.72f), Round(8.f), 2);
		Name.Fit(Pen.Geo.Scale, S.X - 20.f, 15.f);
		Pen.Text(Name, {S.X * 0.5f, S.Y - 48.f}, FMath::Lerp(Colour::Sand, FLinearColor::White, Lit), {0.5f, 0.5f}, 3);
		const FLinearColor C = bOwned ? Colour::Leaf : bCan ? FLinearColor::White : Colour::Dim;
		const float W = Price.Measure(Pen.Geo.Scale).X, Mark = 20.f, Mid = S.X * 0.5f;
		// (The mark before the words, on the side they are read from.)
		const float From = Mid + (Pen.bRtl ? 1.f : -1.f) * (W + Mark + 6.f) * 0.5f, Way = Pen.bRtl ? -1.f : 1.f;
		if (bOwned)
		{
			Pen.Icon("ui_check", {From + Way * Mark * 0.5f, S.Y - 20.f}, Mark, C, 3);
		}
		else
		{
			Coin(Pen, {From + Way * Mark * 0.5f, S.Y - 20.f}, Mark, Item->Elite > 0);
		}
		Pen.Text(Price, {From + Way * (Mark + 6.f), S.Y - 20.f}, C, {Pen.Lead(), 0.5f}, 3);
		if (bGoal)
		{
			Pen.Icon("hud_objective", Pen.Side(22.f, 22.f), 24.f, Colour::Bright, 3, true);
		}
		Pen.Box({0.f, 0.f}, S, FLinearColor(1.f, 1.f, 1.f, bWorn ? 1.f : 0.35f + 0.65f * Lit), Frame(8.f, bWorn || Lit > 0.5f ? 2.f : 1.f, bWorn ? Colour::Brass : Lit > 0.5f ? Colour::Sand : Colour::Edge), 4);
	}

private:
	const St::Item* Item = nullptr;
	TWeakObjectPtr<UWowStore> Store;
	bool bOwned = false, bWorn = false, bGoal = false, bCan = false;
	mutable FWowLabel Name{15.f, true};
	FWowLabel Price{15.f, true};
};

// ---------------------------------------------------------------- A step of the pass: its number, the free reward, the elite's

class SWowTier : public SWowShelved
{
public:
	SLATE_BEGIN_ARGS(SWowTier) {}
		SLATE_ARGUMENT(int32, Tier)
		SLATE_ARGUMENT(TWeakObjectPtr<UWowStore>, Store)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args)
	{
		Tier = Args._Tier;
		Store = Args._Store;
		Wide = 940.f;
		Tall = 84.f;
		No.Set(Number(Tier));
		for (int32 T = 0; T < 2; ++T)
		{
			const auto& Track = UWowStore::Goods().Now.Track(T == 1);
			const auto At = Track.find(Tier);
			if (At != Track.end())
			{
				Of[T] = &At->second;
				Said[T].Set(!At->second.Grant.empty() ? UWowStore::NameOf(At->second.Grant) : Coins(At->second.Stars > 0 ? TEXT("shop.reward_stars") : TEXT("shop.reward_gold"), FMath::Max(At->second.Stars, At->second.Elite)));
			}
		}
		SetCanTick(true);
		Look();
	}
	void Look()
	{
		for (int32 T = 0; Store.IsValid() && T < 2; ++T)
		{
			How[T] = St::WhyNotTake(Store->Mine(), Store->Goods(), T == 1, Tier);
			State[T].Set(!Of[T] ? FText::GetEmpty() : Str(How[T] == St::No::None ? TEXT("shop.claim") : How[T] == St::No::Taken ? TEXT("shop.claimed") : How[T] == St::No::NeedPaid ? TEXT("shop.need_premium") : TEXT("shop.not_yet")));
		}
		bReached = Store.IsValid() && St::TierOf(Store->Mine(), Store->Goods()) >= Tier;
	}
	const St::Reward* Reward(bool bPaid) const { return Of[bPaid ? 1 : 0]; }

protected:
	virtual void Draw(const FWowPen& Pen) const override
	{
		const FVector2f S = Pen.Size;
		Pen.Box({0.f, 0.f}, S, FMath::Lerp(Fade(Colour::Panel, 0.86f), Fade(Rgb(0x2B3A33), 0.96f), Lit), Round(8.f), 0);
		Pen.Icon("star8", Pen.Side(44.f, S.Y * 0.5f), 54.f, bReached ? Colour::Brass : Colour::Edge, 1);
		Pen.Text(No, Pen.Side(44.f, S.Y * 0.5f), bReached ? Rgb(0x17120A) : Colour::Dim, {0.5f, 0.5f}, 2, false);
		const float Each = (S.X - 96.f) * 0.5f;
		for (int32 T = 0; T < 2; ++T)
		{
			if (!Of[T])
			{
				continue;
			}
			const float From = 92.f + Each * T;
			const bool bNow = How[T] == St::No::None, bGone = How[T] == St::No::Taken;
			const float A = bGone ? 0.5f : 1.f;
			if (const FSlateBrush* B = Of[T]->Grant.empty() ? nullptr : CardOf(Of[T]->Grant))
			{
				const float K = FMath::Min(92.f / B->ImageSize.X, (S.Y - 10.f) / B->ImageSize.Y);
				const FVector2f Its(B->ImageSize.X * K, B->ImageSize.Y * K);
				Pen.Box(Pen.Side(From + 48.f, S.Y * 0.5f) - Its * 0.5f, Its, FLinearColor(1.f, 1.f, 1.f, A), B, 1);
			}
			else
			{
				Coin(Pen, Pen.Side(From + 48.f, S.Y * 0.5f), 38.f, Of[T]->Elite > 0, 2);
			}
			Said[T].Fit(Pen.Geo.Scale, Each - 116.f, 15.f);
			Pen.Text(Said[T], Pen.Side(From + 104.f, S.Y * 0.34f), Fade(T == 1 ? Rgb(0xBFE6F2) : Colour::Sand, A), {Pen.Lead(), 0.5f}, 2);
			Pen.Text(State[T], Pen.Side(From + 104.f, S.Y * 0.70f), bNow ? Colour::Bright : bGone ? Colour::Leaf : Colour::Faint, {Pen.Lead(), 0.5f}, 2);
		}
		Pen.Box({0.f, 0.f}, S, FLinearColor(1.f, 1.f, 1.f, 0.3f + 0.7f * Lit), Frame(8.f, Lit > 0.5f ? 2.f : 1.f, Lit > 0.5f ? Colour::Sand : bReached ? Colour::Brass : Colour::Edge), 3);
	}

private:
	int32 Tier = 0;
	TWeakObjectPtr<UWowStore> Store;
	const St::Reward* Of[2] = {};
	St::No How[2] = {St::No::Unknown, St::No::Unknown};
	bool bReached = false;
	FWowLabel No{17.f, true};
	mutable FWowLabel Said[2] = {FWowLabel(15.f, true), FWowLabel(15.f, true)};
	FWowLabel State[2] = {FWowLabel(13.f), FWowLabel(13.f)};
};

// ---------------------------------------------------------------- The page

class SWowStorePage : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowStorePage) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		Frame = &Of;
		Store = UWowStore::Of(Of.Owner());
		const TSharedRef<SHorizontalBox> Tabs = SNew(SHorizontalBox);
		for (int32 I = 0; I < UE_ARRAY_COUNT(Sides); ++I)
		{
			Tabs->AddSlot().FillWidth(1.f)[SNew(SWowChip).bTab(true).Icon(Sides[I].Icon).Text(Str(Sides[I].Key)).Height(62.f).IsChosen([this, I]() { return Side == I; }).OnPress([this, I]() { Open(I, true); })];
		}
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 12.f)[SNew(SWowPanel).Padding(FMargin(0.f)).Shade(0.72f)[Tabs]]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 14.f)[SNew(SBox).HeightOverride(44.f)[SNew(SWowDrawing).Draw([this](const FWowPen& Pen, double) { DrawPurse(Pen); })]]
			+ SVerticalBox::Slot().FillHeight(1.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(960.f)[SAssignNew(Goods, SBox)]]
				+ SHorizontalBox::Slot().FillWidth(1.f)[SNew(SSpacer)]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Bottom)
				[
					SNew(SBox).WidthOverride(430.f).Visibility_Lambda([this]() { return Sides[Side].What == EWhat::Mine ? EVisibility::Collapsed : EVisibility::SelfHitTestInvisible; })
					[
						SNew(SWowPanel).Padding(FMargin(26.f, 20.f, 26.f, 24.f)).Shade(0.9f)
						[
							SNew(SVerticalBox)
							+ SVerticalBox::Slot().AutoHeight()[SNew(SBox).HeightOverride(118.f)[SNew(SWowDrawing).Draw([this](const FWowPen& Pen, double) { DrawSeen(Pen); })]]
							+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
							[
								SAssignNew(Main, SWowButton).Look(SWowButton::ELook::Main).Text_Lambda([this]() { return MainWords(); }).OnPress([this]() { Do(); })
							]
							+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
							[
								SNew(SBox).Visibility_Lambda([this]() { return MaySave() ? EVisibility::Visible : EVisibility::Collapsed; })
								[
									SNew(SWowButton).Icon("hud_objective").TextSize(18.f).Height(52.f).Text_Lambda([this]() { return Str(Store.IsValid() && Seen && Store->Mine().Goal == Seen->Id ? TEXT("shop.goal_on") : TEXT("shop.goal_set")); })
										.OnPress([this]() { Store->AimFor(Seen->Id); })
								]
							]
						]
					]
				]
			]
		];
		if (Store.IsValid())
		{
			Told = Store->OnChanged.AddSP(this, &SWowStorePage::Changed);
		}
		Changed();
		Open(WowPages::StoreSide, false);
	}
	virtual ~SWowStorePage() override
	{
		if (Store.IsValid())
		{
			Store->OnChanged.Remove(Told);
		}
	}
	virtual TSharedPtr<SWidget> First() const override { return Start.Pin(); }
	virtual FText Title() const override { return Str(TEXT("shop.title")); }
	virtual bool StepTab(int32 Way) override
	{
		constexpr int32 N = UE_ARRAY_COUNT(Sides);
		Open((Side + Way + N) % N, true);
		return true;
	}
	virtual void AddPrompts(TArray<FWowPrompt>& Out) const override
	{
		Out.Add({EKeys::Q, EKeys::Gamepad_LeftShoulder, FText::GetEmpty()});
		Out.Add({EKeys::E, EKeys::Gamepad_RightShoulder, Str(TEXT("ui.do.tabs"))});
		Out.Add({EKeys::LeftMouseButton, EKeys::Gamepad_Right2D, Str(TEXT("ui.do.turn"))});
	}
	virtual bool Turned(float Degrees) override
	{
		const AWowMenuController* PC = Shell ? Cast<AWowMenuController>(Shell->Owner()) : nullptr;
		if (PC && PC->GetStage())
		{
			PC->GetStage()->Turn(Degrees);
		}
		return PC != nullptr;
	}
	virtual void Closing() override
	{
		WowPages::Trying.Reset();
		WowPages::bGunLook = false;
		WowPages::bWingLook = false;
	}

private:
	enum class EWhat : uint8 { Mine, Goods, Pass };
	struct FSide
	{
		const TCHAR* Key;
		FName Icon;
		EWhat What;
		const char* Of;
	};
	static const FSide Sides[7];

	// ---- What is shown ----
	void Open(int32 Which, bool bHand)
	{
		Side = FMath::Clamp(Which, 0, static_cast<int32>(UE_ARRAY_COUNT(Sides)) - 1);
		WowPages::StoreSide = Side;
		WowPages::bGunLook = FCStringAnsi::Strcmp(Sides[Side].Of, "weapons") == 0;
		WowPages::bWingLook = FCStringAnsi::Strcmp(Sides[Side].Of, "chutes") == 0;
		WowPages::Trying.Reset();
		Cards.Reset();
		Tiers.Reset();
		Places.Reset();
		Start.Reset();
		Seen = nullptr;
		SeenTier = 0;
		if (!Store.IsValid())
		{
			return;
		}
		switch (Sides[Side].What)
		{
		case EWhat::Mine:
			Goods->SetContent(Mine());
			break;
		case EWhat::Pass:
			Goods->SetContent(Pass());
			break;
		default:
			Goods->SetContent(Shelf(Sides[Side].Of));
			break;
		}
		if (bHand && Start.IsValid())
		{
			FSlateApplication::Get().SetAllUserFocus(Start.Pin(), EFocusCause::SetDirectly);
		}
	}

	// Up and down through what does not fit the screen, the one reached brought into sight.
	FNavigationReply Walk(int32 From, EUINavigation Way, int32 Step)
	{
		const int32 To = From + (Way == EUINavigation::Down ? Step : -Step);
		const int32 Last = Places.Num() - 1;
		const int32 At = To > Last && From / Step < Last / Step ? Last : To;
		if (TSharedPtr<SWidget> Next = Places.IsValidIndex(At) ? Places[At].Pin() : nullptr)
		{
			return FNavigationReply::Explicit(Next);
		}
		return Way == EUINavigation::Down ? FNavigationReply::Stop() : FNavigationReply::Escape();
	}
	void Reached(const TWeakPtr<SWidget>& It)
	{
		// (Under the mouse it is in sight already.)
		if (Scroll && It.IsValid() && It.Pin()->HasAnyUserFocus().IsSet())
		{
			Scroll->ScrollDescendantIntoView(It.Pin(), true, EDescendantScrollDestination::IntoView, 20.f);
		}
	}

	TSharedRef<SWidget> Shelf(const char* Of)
	{
		const TSharedRef<SVerticalBox> Table = SNew(SVerticalBox);
		TSharedPtr<SHorizontalBox> Row;
		// Whole outfits first, then the rest as their owner listed them.
		TArray<const St::Item*> All;
		for (const bool bSets : {true, false})
		{
			for (const St::Item& I : UWowStore::Goods().Items)
			{
				if (I.Side == Of && (I.Grant.compare(0, 4, "set:") == 0) == bSets && UWowStore::Goods().IsDrawn(I.Grant))
				{
					All.Add(&I);
				}
			}
		}
		for (int32 N = 0; N < All.Num(); ++N)
		{
			if (N % Across == 0)
			{
				Table->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 10.f)[SAssignNew(Row, SHorizontalBox)];
			}
			const St::Item* I = All[N];
			TSharedRef<SWowGoods> Card = SNew(SWowGoods).Item(I).Store(Store);
			const TWeakPtr<SWidget> Its = Card;
			Card->OnLit = [this, I, Its]() { See(I); Reached(Its); };
			Card->OnPress = [this, I]() { See(I); Do(); };
			Card->OnWay = [this, N](EUINavigation Way) { return Walk(N, Way, Across); };
			Row->AddSlot().AutoWidth().Padding(0.f, 0.f, 10.f, 0.f)[Card];
			Cards.Add(Card);
			Places.Add(Card);
			if (!Start.IsValid())
			{
				Start = Card;
				See(I);
			}
		}
		return SAssignNew(Scroll, SScrollBox) + SScrollBox::Slot()[Table];
	}

	TSharedRef<SWidget> Pass()
	{
		const TSharedRef<SVerticalBox> Table = SNew(SVerticalBox);
		const int32 Reached_ = St::TierOf(Store->Mine(), Store->Goods());
		for (int32 T = 1; T <= UWowStore::Goods().Now.Tiers; ++T)
		{
			TSharedRef<SWowTier> Line = SNew(SWowTier).Tier(T).Store(Store);
			const TWeakPtr<SWidget> Its = Line;
			const int32 N = T - 1;
			Line->OnLit = [this, T, Its]() { SeeTier(T); Reached(Its); };
			Line->OnPress = [this, T]() { SeeTier(T); TakeTier(T); };
			Line->OnWay = [this, N](EUINavigation Way) { return Walk(N, Way, 1); };
			Table->AddSlot().AutoHeight().Padding(0.f, 0.f, 10.f, 8.f)[Line];
			Tiers.Add(Line);
			Places.Add(Line);
			if (!Start.IsValid() || T == Reached_)
			{
				Start = Line;
			}
		}
		SeeTier(FMath::Clamp(Reached_, 1, FMath::Max(1, UWowStore::Goods().Now.Tiers)));
		return SAssignNew(Scroll, SScrollBox) + SScrollBox::Slot()[Table];
	}

	// What he wears, a line for each slot: only what is his.
	TSharedRef<SWidget> Mine()
	{
		const TSharedRef<SVerticalBox> Lines = SNew(SVerticalBox);
		const auto Add = [this, &Lines](const TSharedRef<SWidget>& W, float Gap) {
			Lines->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, Gap)[W];
			if (!Start.IsValid())
			{
				Start = W;
			}
		};
		TSharedRef<TArray<std::string>> Sets = MakeShared<TArray<std::string>>();
		for (const St::Wardrobe::Set& S : UWowStore::Wardrobe().Sets)
		{
			if (St::CanWearSet(Store->Mine(), Store->Goods(), S.Name) && UWowStore::Goods().IsDrawn("set:" + S.Name))
			{
				Sets->Add(S.Name);
			}
		}
		TWeakObjectPtr<UWowStore> Of = Store;
		Add(SNew(SWowChoiceRow).Name(Str(TEXT("wardrobe.slot_sets"))).bLoops(true).Count([Sets]() { return Sets->Num(); })
			.NameOf([Sets](int32 I) { return I < 0 ? Str(TEXT("wardrobe.mixed")) : UWowStore::NameOf("set:" + (*Sets)[I]); })
			.Get([Sets, Of]() {
				return Of.IsValid() ? Sets->IndexOfByPredicate([&Of](const std::string& S) {
					// (The uniform as issued is a set too: nothing of it is anything else.)
					const St::Wardrobe::Set* Set = UWowStore::Wardrobe().SetOf(S);
					St::Outfit On = Of->Mine().Worn;
					On.erase("gun");
					On.erase("chute");
					return Set && On == Set->Pieces;
				}) : INDEX_NONE;
			})
			.Set([Sets, Of](int32 I) { if (Of.IsValid() && Sets->IsValidIndex(I)) { Of->WearSet((*Sets)[I]); } }), 16.f);
		for (const std::string& Slot : UWowStore::Wardrobe().Slots)
		{
			TSharedRef<TArray<std::string>> Has = MakeShared<TArray<std::string>>();
			for (const St::Wardrobe::Choice& C : UWowStore::Wardrobe().Choices.at(Slot))
			{
				if (!C.bBody && St::CanWear(Store->Mine(), Store->Goods(), Slot, C.Name))
				{
					Has->Add(C.Name);
				}
			}
			Add(SNew(SWowChoiceRow).Name(Str(UTF8_TO_TCHAR(("wardrobe.slot_" + Slot).c_str()))).bLoops(true).Count([Has]() { return Has->Num(); })
				.NameOf([Has](int32 I) { return Str(UTF8_TO_TCHAR(("wardrobe.c_" + (*Has)[FMath::Clamp(I, 0, Has->Num() - 1)]).c_str())); })
				.TintOf([Has, Slot](int32 I) {
					const St::Wardrobe::Choice* C = UWowStore::Wardrobe().Find(Slot, (*Has)[FMath::Clamp(I, 0, Has->Num() - 1)]);
					return WowOutfit::Colour(C ? C->Shown() : 0x5F6244u);
				})
				.Get([Has, Slot, Of]() {
					const auto On = Of.IsValid() ? Of->Mine().Worn.find(Slot) : St::Outfit::const_iterator();
					return !Of.IsValid() || On == Of->Mine().Worn.end() ? 0 : FMath::Max(0, Has->IndexOfByKey(On->second));
				})
				.Set([Has, Slot, Of](int32 I) { if (Of.IsValid() && Has->IsValidIndex(I)) { Of->Wear(Slot, (*Has)[I]); } }), 6.f);
		}
		Lines->AddSlot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
		[
			SNew(SWowButton).Icon("ui_reset").Text(Str(TEXT("wardrobe.reset"))).OnPress([Of]() {
				for (const std::string& Slot : UWowStore::Wardrobe().Slots)
				{
					if (Of.IsValid() && Of->Mine().Worn.count(Slot) != 0)
					{
						Of->Wear(Slot, "default");
					}
				}
			})
		];
		return SNew(SVerticalBox) + SVerticalBox::Slot().AutoHeight()[SNew(SWowPanel).Padding(FMargin(28.f, 24.f)).Shade(0.88f)[Lines]];
	}

	// ---- What the hand is on ----
	void See(const St::Item* I)
	{
		Seen = I;
		WowPages::Trying = With(Store->Mine().Worn, I->Grant);
		Name.Set(UWowStore::NameOf(I->Grant));
		const int32 Costs = St::PriceNow(Store->Mine(), Store->Goods(), *I);
		const bool bOwned = St::OwnsAll(Store->Mine(), Store->Goods(), I->Grant);
		Cost.Set(bOwned ? Str(TEXT("shop.owned")) : Coins(I->Stars > 0 ? TEXT("shop.price_stars") : TEXT("shop.price_gold"), Costs));
		const int64 Have = I->Stars > 0 ? Store->Mine().Stars : Store->Mine().Elite;
		More.Set(bOwned ? FText::GetEmpty() : I->Elite > 0 ? Str(TEXT("shop.elite_soon"))
			: Costs < I->Stars ? Str(TEXT("shop.set_less")) : Fill(TEXT("shop.have_of"), {{TEXT("have"), Number(FMath::Min<int64>(Have, Costs))}, {TEXT("need"), Number(Costs)}}));
	}

	void SeeTier(int32 T)
	{
		Seen = nullptr;
		SeenTier = T;
		const St::Season& Now = UWowStore::Goods().Now;
		const int32 At = St::TierOf(Store->Mine(), Store->Goods());
		Name.Set(Str(UTF8_TO_TCHAR(Now.Name.c_str())));
		Cost.Set(Fill(TEXT("shop.pass_level"), {{TEXT("tier"), Number(At)}, {TEXT("tiers"), Number(Now.Tiers)}}));
		More.Set(At >= Now.Tiers ? Str(TEXT("shop.pass_open")) : Fill(TEXT("shop.pass_xp"), {{TEXT("xp"), Number(Store->Mine().Pass.Xp % FMath::Max(1, Now.XpPerTier))}, {TEXT("need"), Number(Now.XpPerTier)}}));
		// What this step would put on him, the elite's before the free one's.
		WowPages::Trying.Reset();
		for (const bool bPaid : {false, true})
		{
			const auto& Track = Now.Track(bPaid);
			const auto R = Track.find(T);
			if (R != Track.end() && !R->second.Grant.empty())
			{
				WowPages::Trying = With(Store->Mine().Worn, R->second.Grant);
			}
		}
	}

	void Changed()
	{
		for (const TSharedPtr<SWowGoods>& C : Cards)
		{
			C->Look();
		}
		for (const TSharedPtr<SWowTier>& T : Tiers)
		{
			T->Look();
		}
		if (!Store.IsValid())
		{
			return;
		}
		Stars.Set(Number(Store->Mine().Stars));
		Elite.Set(Number(Store->Mine().Elite));
		const St::LevelAt At = St::LevelOf(Store->Mine().TotalXp);
		Level.Set(FText::Format(INVTEXT("{0}  \u00B7  {1}"), Fill(TEXT("level.short"), {{TEXT("n"), Number(At.Level)}}), Str(FString(TEXT("level.t_")) + UTF8_TO_TCHAR(St::TitleOf(At.Level)))));
		LevelShare = At.Need > 0 ? static_cast<float>(At.Into) / At.Need : 1.f;
		if (Seen)
		{
			See(Seen);
		}
		else if (SeenTier > 0)
		{
			SeeTier(SeenTier);
		}
	}

	// ---- What a press does ----
	bool MaySave() const { return Store.IsValid() && Seen && Seen->Stars > 0 && !St::OwnsAll(Store->Mine(), Store->Goods(), Seen->Grant); }

	FText MainWords() const
	{
		if (!Store.IsValid())
		{
			return FText::GetEmpty();
		}
		if (Sides[Side].What == EWhat::Pass)
		{
			const int32 N = static_cast<int32>(St::Ready(Store->Mine(), Store->Goods()).size());
			return N > 0 ? Fill(TEXT("shop.claim_all"), {{TEXT("n"), Number(N)}}) : Str(TEXT("shop.not_yet"));
		}
		if (!Seen)
		{
			return FText::GetEmpty();
		}
		const St::No Why = St::WhyNotBuy(Store->Mine(), Store->Goods(), Seen->Id);
		return Str(Why == St::No::Owned ? (Store->IsWorn(Seen->Grant) ? TEXT("shop.worn") : TEXT("shop.wear")) : Why == St::No::NoStars ? TEXT("shop.no_stars") : Why == St::No::NoElite ? TEXT("shop.no_gold") : TEXT("shop.buy"));
	}

	void Do()
	{
		if (!Store.IsValid())
		{
			return;
		}
		if (Sides[Side].What == EWhat::Pass)
		{
			bool bAny = false;
			for (const auto& [bPaid, T] : St::Ready(Store->Mine(), Store->Goods()))
			{
				bAny |= Store->Take(bPaid, T);
			}
			if (bAny)
			{
				UWowUiSubsystem::Play("confirm");
			}
			return;
		}
		if (!Seen)
		{
			return;
		}
		const St::No Why = St::WhyNotBuy(Store->Mine(), Store->Goods(), Seen->Id);
		if (Why == St::No::Owned)
		{
			if (Store->WearGrant(Seen->Grant))
			{
				UWowUiSubsystem::Play("confirm");
			}
			return;
		}
		if (Why != St::No::None)
		{
			return;   // (the button says why)
		}
		// Nothing is bought by one slip of the hand.
		const std::string Id = Seen->Id, Grant = Seen->Grant;
		const int32 Costs = St::PriceNow(Store->Mine(), Store->Goods(), *Seen);
		const int64 Have = Seen->Stars > 0 ? Store->Mine().Stars : Store->Mine().Elite;
		const FText Asked = Fill(Seen->Stars > 0 ? TEXT("shop.confirm") : TEXT("shop.confirm_gold"), {{TEXT("look"), UWowStore::NameOf(Grant)}, {TEXT("n"), Number(Costs)}, {TEXT("left"), Number(Have - Costs)}});
		TWeakObjectPtr<UWowStore> Of = Store;
		Frame->Ask(UWowStore::NameOf(Grant), Asked, Str(TEXT("shop.yes_buy")), Str(TEXT("shop.not_now")), [Of, Id, Grant]() {
			if (Of.IsValid() && Of->Buy(Id))
			{
				Of->WearGrant(Grant);
				UWowUiSubsystem::Play("confirm");
			}
		}, nullptr, 0.f, false);
	}

	void TakeTier(int32 T)
	{
		bool bAny = false;
		for (const bool bPaid : {false, true})
		{
			bAny |= Store.IsValid() && Store->Take(bPaid, T);
		}
		if (bAny)
		{
			UWowUiSubsystem::Play("confirm");
		}
	}

	// ---- Drawing ----
	void DrawPurse(const FWowPen& Pen) const
	{
		const FVector2f S = Pen.Size;
		const float Y = S.Y * 0.5f;
		Pen.Text(Level, Pen.Side(2.f, Y), Colour::Sand, {Pen.Lead(), 0.5f}, 2);
		const float From = Level.Measure(Pen.Geo.Scale).X + 24.f;
		Pen.Box(Pen.Side(From, Y - 3.f, 220.f), {220.f, 6.f}, Rgb(0x070B0A, 0.9f), Round(3.f), 1);
		Pen.Box(Pen.Side(From, Y - 3.f, 220.f * LevelShare), {220.f * LevelShare, 6.f}, Colour::Brass, Round(3.f), 2);
		// The purse at the far side: stars, then elite.
		float At = S.X;
		for (const bool bElite : {true, false})
		{
			const FWowLabel& L = bElite ? Elite : Stars;
			const float W = FMath::Max(46.f, L.Measure(Pen.Geo.Scale).X) + 62.f;
			At -= W;
			Pen.Box(Pen.Side(At, 2.f, W), {W, S.Y - 4.f}, Fade(Colour::Raised, 0.8f), Round(8.f), 1);
			Coin(Pen, Pen.Side(At + 24.f, Y), 26.f, bElite);
			Pen.Text(L, Pen.Side(At + 46.f, Y), FLinearColor::White, {Pen.Lead(), 0.5f}, 2);
			At -= 10.f;
		}
	}

	void DrawSeen(const FWowPen& Pen) const
	{
		const float W = Pen.Size.X;
		Name.Fit(Pen.Geo.Scale, W, 25.f);
		Pen.Text(Name, Pen.Side(0.f, 20.f), FLinearColor::White, {Pen.Lead(), 0.5f}, 2);
		const bool bCoin = Seen && Store.IsValid() && !St::OwnsAll(Store->Mine(), Store->Goods(), Seen->Grant);
		if (bCoin)
		{
			Coin(Pen, Pen.Side(13.f, 62.f), 24.f, Seen->Elite > 0);
		}
		Pen.Text(Cost, Pen.Side(bCoin ? 34.f : 0.f, 62.f), Colour::Bright, {Pen.Lead(), 0.5f}, 2);
		More.Fit(Pen.Geo.Scale, W, 15.f);
		Pen.Text(More, Pen.Side(0.f, 98.f), Colour::Dim, {Pen.Lead(), 0.5f}, 2);
	}

	SWowShell* Frame = nullptr;
	TWeakObjectPtr<UWowStore> Store;
	FDelegateHandle Told;
	int32 Side = 0;
	const St::Item* Seen = nullptr;
	int32 SeenTier = 0;
	TSharedPtr<SBox> Goods;
	TSharedPtr<SScrollBox> Scroll;
	TSharedPtr<SWowButton> Main;
	TArray<TSharedPtr<SWowGoods>> Cards;
	TArray<TSharedPtr<SWowTier>> Tiers;
	TArray<TWeakPtr<SWidget>> Places;
	TWeakPtr<SWidget> Start;
	mutable FWowLabel Name{25.f, true};
	FWowLabel Cost{19.f, true};
	mutable FWowLabel More{15.f};
	FWowLabel Stars{18.f, true};
	FWowLabel Elite{18.f, true};
	FWowLabel Level{18.f, true};
	float LevelShare = 0.f;
};

const SWowStorePage::FSide SWowStorePage::Sides[7] = {
	{TEXT("wardrobe.title"), "ui_soldier", EWhat::Mine, ""}, {TEXT("shop.tab_cities"), "ui_globe", EWhat::Goods, "cities"}, {TEXT("shop.tab_civilian"), "stand", EWhat::Goods, "civilian"},
	{TEXT("shop.tab_military"), "vest_2", EWhat::Goods, "military"}, {TEXT("shop.tab_weapons"), "wpn_assault_rifle", EWhat::Goods, "weapons"},
	{TEXT("shop.tab_chutes"), "parachute", EWhat::Goods, "chutes"}, {TEXT("shop.tab_pass"), "star8_line", EWhat::Pass, ""}};

int32 WowPages::StoreSide = 1;

TSharedRef<SWowPage> WowPages::Store(SWowShell& Shell)
{
	return SNew(SWowStorePage, Shell);
}
