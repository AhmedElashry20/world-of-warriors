#include "UI/WowHUD.h"

#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "Combat/WowWeaponComponent.h"
#include "Framework/Application/SlateApplication.h"
#include "Materials/MaterialInterface.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookSet.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowRules.h"
#include "Styling/CoreStyle.h"
#include "Styling/SlateTypes.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowHudGlass.h"
#include "UI/WowStyle.h"
#include "UI/WowUiSubsystem.h"
#include "UI/WowWidgets.h"
#include "UObject/StrongObjectPtr.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"
#include "World/WowLivingNpc.h"

namespace
{
	using FOwner = TWeakObjectPtr<AWowPlayerController>;

	const UWowVitalsComponent* BodyOf(const FOwner& Owner)
	{
		const AWowCharacter* S = Owner.IsValid() ? Owner->GetPawn<AWowCharacter>() : nullptr;
		return S ? S->GetVitals() : nullptr;
	}

	const FWowProgress* ProgressOf(const FOwner& Owner)
	{
		const UWowVitalsComponent* V = BodyOf(Owner);
		return V ? &V->GetProgress() : nullptr;
	}

	// ---------------------------------------------------------------- A measure of him: its name, its number, a line as full as it is

	class SWowGauge : public SLeafWidget
	{
	public:
		SLATE_BEGIN_ARGS(SWowGauge) : _Max(1.f), _Places(0), _Tint(WowUi::Colour::Brass) {}
			SLATE_ARGUMENT(FText, Name)
			SLATE_ARGUMENT(TFunction<float()>, Value)
			SLATE_ARGUMENT(TFunction<float()>, Most)      // the whole of the line, when it is not always the same
			SLATE_ARGUMENT(float, Max)
			SLATE_ARGUMENT(int32, Places)
			SLATE_ARGUMENT(FLinearColor, Tint)
			SLATE_ARGUMENT(TFunction<bool()>, IsPicked)   // the gamepad's choice
		SLATE_END_ARGS()

		void Construct(const FArguments& Args)
		{
			Name.Set(Args._Name);
			Value = Args._Value;
			Most = Args._Most;
			Max = Args._Max;
			Places = Args._Places;
			Tint = Args._Tint;
			IsPicked = Args._IsPicked;
			SetCanTick(true);
			ForceVolatile(true);
			SetVisibility(EVisibility::HitTestInvisible);
		}

		virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(320.0, 46.0); }

		virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override
		{
			SLeafWidget::Tick(Geo, Now, Dt);
			const float V = Value();
			const float Of = FMath::Max(0.001f, Most ? Most() : Max);
			if (V != Told || Of != ToldOf)
			{
				Told = V;
				ToldOf = Of;
				Said.Set(Most ? FText::Format(INVTEXT("{0} / {1}"), WowUi::Decimal(V, Places), WowUi::Decimal(Of, Places)) : WowUi::Decimal(V, Places));
			}
			Full = bFirst ? V / Of : WowUi::Ease(Full, V / Of, Dt, 0.2f);
			bFirst = false;
			Lit = WowUi::Ease(Lit, IsPicked && IsPicked() ? 1.f : 0.f, Dt, 0.12f);
		}

		virtual int32 OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle&, bool) const override
		{
			const FWowPen Pen(Geo, Out, Layer);
			const float W = Pen.Size.X;
			if (Lit > 0.01f)
			{
				Pen.Box({-10.f, 0.f}, {W + 20.f, Pen.Size.Y}, WowUi::Fade(WowUi::Colour::Brass, 0.22f * Lit), WowUi::Round(6.f));
			}
			Pen.Text(Name, Pen.Side(0.f, 16.f), FMath::Lerp(WowUi::Colour::Sand, FLinearColor::White, Lit), {Pen.Lead(), 0.5f});
			Pen.Text(Said, Pen.Side(W, 16.f), FLinearColor::White, {1.f - Pen.Lead(), 0.5f});
			Pen.Box({0.f, 33.f}, {W, 5.f}, WowUi::Fade(WowUi::Colour::Ink, 0.85f), WowUi::Round(2.5f), 1);
			const float Wide = FMath::Clamp(Full, 0.f, 1.f) * W;
			if (Wide > 1.f)
			{
				Pen.Box(Pen.Side(0.f, 33.f, Wide), {Wide, 5.f}, Tint, WowUi::Round(2.5f), 2);
			}
			return Layer + 4;
		}

	private:
		FWowLabel Name{15.f};
		FWowLabel Said{15.f, true};
		TFunction<float()> Value, Most;
		TFunction<bool()> IsPicked;
		float Max = 1.f;
		int32 Places = 0;
		FLinearColor Tint;
		float Told = -1.f, ToldOf = 0.f, Full = 0.f, Lit = 0.f;
		bool bFirst = true;
	};

	TSharedRef<SWidget> Titled(const TCHAR* Key)
	{
		return WowUi::Words(WowUi::Str(Key), 20.f, true, WowUi::Colour::Brass);
	}

	TSharedRef<SWidget> Pressed(const TCHAR* Key, SWowButton::ELook Look, FName Icon, float Width, TFunction<void()> Do)
	{
		TSharedRef<SWowButton> B = SNew(SWowButton).Look(Look).Icon(Icon).Text(WowUi::Str(Key)).Width(Width).Height(50.f).TextSize(19.f).OnPress(MoveTemp(Do));
		B->bTakesKeys = false;
		return B;
	}

	// ---------------------------------------------------------------- The character's sheet

	// Level and age, experience, money and load; each attribute with a "+" while a point is there to spend;
	// the skills; the combat proficiency (not a chance of winning); the mission he could give up.
	class SWowSheet : public SCompoundWidget
	{
	public:
		SLATE_BEGIN_ARGS(SWowSheet) {}
			SLATE_ARGUMENT(FOwner, Owner)
		SLATE_END_ARGS()

		void Construct(const FArguments& Args)
		{
			Owner = Args._Owner;
			const FOwner Of = Owner;
			TSharedRef<SVerticalBox> Attributes = SNew(SVerticalBox);
			Attributes->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)[Titled(TEXT("sheet.attributes"))];
			for (int32 I = 0; I < static_cast<int32>(Wow::Attr::Count); ++I)
			{
				TSharedRef<SWowButton> Plus = SNew(SWowButton).Look(SWowButton::ELook::Main).Text(INVTEXT("+")).Width(40.f).Height(36.f).TextSize(24.f).OnPress([Of, I]() {
					if (Of.IsValid())
					{
						Of->SpendPoint(I);
					}
				});
				Plus->bTakesKeys = false;
				Plus->SetVisibility(TAttribute<EVisibility>::CreateLambda([Of, I]() { return CanRaise(Of, I) ? EVisibility::Visible : EVisibility::Hidden; }));
				Attributes->AddSlot().AutoHeight()
				[
					SNew(SHorizontalBox)
					+ SHorizontalBox::Slot().FillWidth(1.f)
					[
						SNew(SWowGauge).Name(WowUi::Str(FString(TEXT("attr.")) + UTF8_TO_TCHAR(Wow::AttrKey(static_cast<Wow::Attr>(I)))))
							.Most([Of]() { return CapOf(Of); })
							.Value([Of, I]() {
								const FWowProgress* P = ProgressOf(Of);
								return P && P->Attributes.IsValidIndex(I) ? P->Attributes[I] : 0.f;
							})
							.IsPicked([Of, I]() { return Of.IsValid() && UWowUiSubsystem::UsingPad() && Of->SheetPick() == I; })
					]
					+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(20.f, 0.f, 0.f, 0.f)[Plus]
				];
			}
			TSharedRef<SVerticalBox> Skills = SNew(SVerticalBox);
			Skills->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)[Titled(TEXT("sheet.skills"))];
			for (int32 I = 0; I < static_cast<int32>(Wow::Skill::Count); ++I)
			{
				Skills->AddSlot().AutoHeight()
				[
					SNew(SWowGauge).Name(WowUi::Str(FString(TEXT("skill.")) + UTF8_TO_TCHAR(Wow::SkillKey(static_cast<Wow::Skill>(I))))).Max(100.f).Places(1).Tint(WowUi::Colour::Leaf)
						.Value([Of, I]() {
							const FWowProgress* P = ProgressOf(Of);
							return P && P->Skills.IsValidIndex(I) ? P->Skills[I] : 0.f;
						})
				];
			}
			Skills->AddSlot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
			[
				SNew(SWowGauge).Name(WowUi::Str(TEXT("sheet.proficiency"))).Max(100.f).Tint(WowUi::Colour::Bright)
					.Value([Of]() { return ProgressOf(Of) ? FMath::RoundToFloat(ProgressOf(Of)->Proficiency) : 0.f; })
			];
			Skills->AddSlot().AutoHeight().Padding(0.f, 2.f, 0.f, 0.f)
			[
				WowUi::Words(WowUi::Str(TEXT("create.prof_note")), 17.f, false, WowUi::Colour::Faint, true)
			];
			TSharedRef<SWowPrompts> Keys = SNew(SWowPrompts).Prompts([]() {
				return TArray<FWowPrompt>{{EKeys::LeftMouseButton, EKeys::Gamepad_DPad_Right, WowUi::Str(TEXT("ui.sheet.raise"))},
					{EKeys::Escape, EKeys::Gamepad_Special_Right, WowUi::Str(TEXT("living.close"))}};
			});
			ChildSlot
			[
				SNew(SWowPanel).Shade(0.94f)
				[
					SNew(SBox).WidthOverride(920.f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().AutoHeight()
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
							[
								WowUi::Words(TAttribute<FText>::CreateSP(this, &SWowSheet::Summary), 30.f, true)
							]
							+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
							[
								WowUi::Words(TAttribute<FText>::CreateSP(this, &SWowSheet::Points), 21.f, true, WowUi::Colour::Bright)
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f)
							[
								SNew(SWowGauge).Name(WowUi::Str(TEXT("sheet.xp")))
									.Value([Of]() { return ProgressOf(Of) ? FMath::FloorToFloat(ProgressOf(Of)->Xp) : 0.f; })
									.Most([Of]() { return ProgressOf(Of) ? FMath::RoundToFloat(ProgressOf(Of)->XpNext) : 1.f; })
							]
							+ SHorizontalBox::Slot().FillWidth(1.f).Padding(56.f, 0.f, 0.f, 0.f)
							[
								SNew(SWowGauge).Name(FText::Format(INVTEXT("{0} ({1})"), WowUi::Str(TEXT("sheet.load")), WowUi::Str(TEXT("unit.kg")))).Places(1).Tint(WowUi::Colour::Dim)
									.Value([Of]() { return ProgressOf(Of) ? ProgressOf(Of)->LoadKg : 0.f; })
									.Most([Of]() { return ProgressOf(Of) ? ProgressOf(Of)->CarryKg : 1.f; })
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 18.f, 0.f, 0.f)
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f)[Attributes]
							+ SHorizontalBox::Slot().FillWidth(1.f).Padding(56.f, 0.f, 0.f, 0.f)[Skills]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 22.f, 0.f, 0.f)
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[Keys]
							+ SHorizontalBox::Slot().AutoWidth()
							[
								SNew(SBox).Visibility_Lambda([Of]() {
									const UWowVitalsComponent* V = BodyOf(Of);
									return V && !V->GetLivingKind().IsEmpty() ? EVisibility::Visible : EVisibility::Collapsed;
								})
								[
									GiveUp()
								]
							]
						]
					]
				]
			];
		}

	private:
		FOwner Owner;

		static float CapOf(const FOwner& Of)
		{
			const AWowCharacter* S = Of.IsValid() ? Of->GetPawn<AWowCharacter>() : nullptr;
			return S ? static_cast<float>(S->Rules().AttributeCap) : 20.f;
		}

		static bool CanRaise(const FOwner& Of, int32 I)
		{
			const FWowProgress* P = ProgressOf(Of);
			return P && P->FreePoints > 0 && P->Attributes.IsValidIndex(I) && P->Attributes[I] + 1.f <= CapOf(Of);
		}

		FText Summary() const
		{
			const FWowProgress* P = ProgressOf(Owner);
			const FText Line = WowUi::Fill(TEXT("sheet.summary"), {{TEXT("level"), WowUi::Number(P ? P->Level : 1)}, {TEXT("age"), WowUi::Number(P ? P->Age : 18)}});
			return P && P->Money >= 0 ? FText::Format(INVTEXT("{0} \u00B7 {1}: {2}"), Line, WowUi::Str(TEXT("sheet.money")), WowUi::Number(P->Money)) : Line;
		}

		FText Points() const
		{
			const FWowProgress* P = ProgressOf(Owner);
			return P && P->FreePoints > 0 ? WowUi::Fill(TEXT("sheet.free_points"), {{TEXT("n"), WowUi::Number(P->FreePoints)}}) : FText::GetEmpty();
		}

		// A mission from a conversation: given up here (pressed twice).
		TSharedRef<SWidget> GiveUp()
		{
			const FOwner Of = Owner;
			TSharedRef<SWowButton> B = SNew(SWowButton).Look(SWowButton::ELook::Danger).Width(420.f).Height(50.f).TextSize(18.f)
				.Text_Lambda([Of]() { return WowUi::Str(Of.IsValid() && Of->IsAbandonArmed() ? TEXT("living.abandon_confirm") : TEXT("living.abandon")); })
				.OnPress([Of]() {
					if (Of.IsValid())
					{
						Of->AbandonMission();
					}
				});
			B->bTakesKeys = false;
			return B;
		}
	};

	// ---------------------------------------------------------------- A conversation

	// The person's name, what was said, "..." while he thinks, a mission offered (take it or not), the line
	// being typed (Enter sends, Escape closes).
	class SWowTalk : public SCompoundWidget
	{
	public:
		SLATE_BEGIN_ARGS(SWowTalk) {}
			SLATE_ARGUMENT(FOwner, Owner)
		SLATE_END_ARGS()

		void Construct(const FArguments& Args)
		{
			Owner = Args._Owner;
			const FOwner Of = Owner;
			Typing = FEditableTextBoxStyle(FCoreStyle::Get().GetWidgetStyle<FEditableTextBoxStyle>("NormalEditableTextBox"))
				.SetBackgroundImageNormal(*WowUi::Round(7.f)).SetBackgroundImageHovered(*WowUi::Round(7.f)).SetBackgroundImageFocused(*WowUi::Round(7.f))
				.SetBackgroundImageReadOnly(*WowUi::Round(7.f)).SetBackgroundColor(WowUi::Rgb(0x060A09)).SetForegroundColor(WowUi::Colour::Sand)
				.SetFocusedForegroundColor(FLinearColor::White).SetPadding(FMargin(16.f, 12.f));
			ChildSlot
			[
				SNew(SWowPanel).Shade(0.94f)
				[
					SNew(SBox).WidthOverride(560.f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().AutoHeight()
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
							[
								WowUi::Words(TAttribute<FText>::CreateLambda([Of]() {
									return Of.IsValid() && Of->IsTalkOpen() ? AWowLivingNpc::NameOf(Of->TalkNpc()) : FText::GetEmpty();
								}), 28.f, true, WowUi::Colour::Bright)
							]
							+ SHorizontalBox::Slot().AutoWidth()
							[
								Pressed(TEXT("living.close"), SWowButton::ELook::Plain, "ui_close", 150.f, [Of]() {
									if (Of.IsValid())
									{
										Of->CloseTalk();
									}
								})
							]
						]
						+ SVerticalBox::Slot().AutoHeight().MaxHeight(420.f).Padding(0.f, 16.f, 0.f, 0.f)
						[
							SAssignNew(Said, SScrollBox).ScrollBarVisibility(EVisibility::Collapsed)
						]
						// A mission offered.
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 16.f, 0.f, 0.f)
						[
							SNew(SBorder).BorderImage(WowUi::Round(8.f)).BorderBackgroundColor(WowUi::Fade(WowUi::Colour::Brass, 0.16f)).Padding(18.f)
							.Visibility_Lambda([Of]() { return Of.IsValid() && Of->TalkOffer().IsSet() ? EVisibility::Visible : EVisibility::Collapsed; })
							[
								SNew(SVerticalBox)
								+ SVerticalBox::Slot().AutoHeight()
								[
									SAssignNew(Card, SVerticalBox)
								]
								+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
								[
									SNew(SHorizontalBox)
									+ SHorizontalBox::Slot().AutoWidth()[Answer(TEXT("living.accept"), SWowButton::ELook::Main, "ui_check", true)]
									+ SHorizontalBox::Slot().AutoWidth().Padding(12.f, 0.f, 0.f, 0.f)[Answer(TEXT("living.decline"), SWowButton::ELook::Plain, NAME_None, false)]
								]
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 16.f, 0.f, 0.f)
						[
							SAssignNew(Line, SEditableTextBox).Style(&Typing).Font(WowUi::Font(15.f)).HintText(WowUi::Str(TEXT("living.say_hint"))).ClearKeyboardFocusOnCommit(false)
							.OnTextCommitted(this, &SWowTalk::Typed)
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
						[
							WowUi::Words(WowUi::Str(TEXT("living.paid_note")), 17.f, false, WowUi::Colour::Faint, true)
						]
					]
				]
			];
		}

		virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override
		{
			SCompoundWidget::Tick(Geo, Now, Dt);
			if (!Owner.IsValid() || !Owner->IsTalkOpen())
			{
				return;
			}
			if (Line.IsValid() && !Line->HasKeyboardFocus())
			{
				// (Kept while open: a click on a button or the answer arriving does not lose the line.)
				FSlateApplication::Get().SetKeyboardFocus(Line, EFocusCause::SetDirectly);
			}
			ShowLines();
			ShowOffer();
		}

	private:
		FOwner Owner;
		FEditableTextBoxStyle Typing;
		TSharedPtr<SEditableTextBox> Line;
		TSharedPtr<SScrollBox> Said;
		TSharedPtr<SVerticalBox> Card;
		// What is on the screen now, to build it again only when it is another.
		int32 ShownLines = -1;
		FString ShownLast;
		bool bShownWaiting = false;
		FString ShownOffer;

		TSharedRef<SWidget> Answer(const TCHAR* Key, SWowButton::ELook Look, FName Icon, bool bAccept)
		{
			const FOwner Of = Owner;
			return Pressed(Key, Look, Icon, 200.f, [Of, bAccept]() {
				if (Of.IsValid())
				{
					Of->AnswerOffer(bAccept);
				}
			});
		}

		void Typed(const FText& Words, ETextCommit::Type How)
		{
			if (!Owner.IsValid())
			{
				return;
			}
			if (How == ETextCommit::OnCleared)
			{
				Owner->CloseTalk();  // Escape
			}
			else if (How == ETextCommit::OnEnter)
			{
				Owner->SayLine(Words.ToString());
				Line->SetText(FText::GetEmpty());
			}
		}

		// His lines on the side reading starts at, the player's on the other.
		void ShowLines()
		{
			const TArray<FWowTalkLine>& All = Owner->TalkLines();
			const FString Last = All.IsEmpty() ? FString() : All.Last().Text.ToString();
			if (All.Num() == ShownLines && Last == ShownLast && Owner->IsTalkWaiting() == bShownWaiting)
			{
				return;
			}
			ShownLines = All.Num();
			ShownLast = Last;
			bShownWaiting = Owner->IsTalkWaiting();
			Said->ClearChildren();
			const auto Add = [this](const FText& Text, bool bMine) {
				Said->AddSlot().Padding(bMine ? 70.f : 0.f, 0.f, bMine ? 0.f : 70.f, 8.f).HAlign(bMine ? HAlign_Right : HAlign_Left)
				[
					SNew(SBorder).BorderImage(WowUi::Round(9.f)).BorderBackgroundColor(bMine ? WowUi::Fade(WowUi::Colour::Green, 0.75f) : WowUi::Fade(WowUi::Colour::Raised, 0.95f))
						.Padding(FMargin(16.f, 10.f))[WowUi::Words(Text, 19.f, false, WowUi::Colour::Sand, true)]
				];
			};
			for (const FWowTalkLine& L : All)
			{
				Add(L.Text, L.bMine);
			}
			if (bShownWaiting)
			{
				Add(INVTEXT("\u2026"), false);
			}
			Said->ScrollToEnd();
		}

		// The title and brief, each step (its kind and its line of the story), the reward.
		void ShowOffer()
		{
			const TOptional<FWowTalkCard>& Offer = Owner->TalkOffer();
			const FString Id = Offer.IsSet() ? Offer->Id : FString();
			if (Id == ShownOffer)
			{
				return;
			}
			ShownOffer = Id;
			Card->ClearChildren();
			if (!Offer.IsSet())
			{
				return;
			}
			const auto Add = [this](const FText& Text, float Px, bool bBold, const FLinearColor& C) {
				if (!Text.IsEmpty())
				{
					Card->AddSlot().AutoHeight().Padding(0.f, 0.f, 0.f, 6.f)[WowUi::Words(Text, Px, bBold, C, true)];
				}
			};
			Add(FText::FromString(Offer->Title), 22.f, true, WowUi::Colour::Bright);
			Add(FText::FromString(Offer->Brief), 19.f, false, WowUi::Colour::Sand);
			for (int32 I = 0; I < Offer->StepKinds.Num(); ++I)
			{
				const FText Story = Offer->StepLines.IsValidIndex(I) ? FText::FromString(Offer->StepLines[I]) : FText::GetEmpty();
				Add(FText::Format(INVTEXT("{0}. {1}  {2}"), WowUi::Number(I + 1), WowUi::Str(TEXT("living.kind.") + Offer->StepKinds[I]), Story), 18.f, false, WowUi::Colour::Dim);
			}
			Add(WowUi::Fill(TEXT("living.reward"), {{TEXT("money"), WowUi::Number(Offer->Money)}, {TEXT("xp"), WowUi::Number(Offer->Xp)}}), 19.f, true, WowUi::Colour::Leaf);
		}
	};

	// ---------------------------------------------------------------- All of it

	class SWowHud : public SCompoundWidget
	{
	public:
		SLATE_BEGIN_ARGS(SWowHud) {}
			SLATE_ARGUMENT(FOwner, Owner)
		SLATE_END_ARGS()

		void Construct(const FArguments& Args)
		{
			const FOwner Of = Args._Owner;
			if (UWowLookSet* Looks = GetDefault<UWowLookSettings>()->LookSet.LoadSynchronous(); Looks && Looks->ScopeMaterial)
			{
				Scope.Reset(Looks->ScopeMaterial);
				ScopeBrush.SetResourceObject(Looks->ScopeMaterial);
			}
			TSharedRef<FWowLabel> Asleep = MakeShared<FWowLabel>(21.f);
			const bool bScope = Scope.IsValid();
			WowUi::FollowLanguage(SharedThis(this));
			ChildSlot
			[
				SNew(SOverlay)
				// Through a scope: under everything else.
				+ SOverlay::Slot()
				[
					SNew(SImage).Image(&ScopeBrush).Visibility_Lambda([Of, bScope]() {
						const AWowCharacter* S = Of.IsValid() ? Of->GetPawn<AWowCharacter>() : nullptr;
						return bScope && S && S->IsAlive() && S->GetWeapon() && S->GetWeapon()->IsScoped() ? EVisibility::HitTestInvisible : EVisibility::Collapsed;
					})
				]
				+ SOverlay::Slot()[SNew(SWowGlass).Owner(Of)]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center)
				[
					SNew(SBox).Visibility_Lambda([Of]() {
						return Of.IsValid() && Of->IsSheetOpen() && !Of->IsPauseOpen() && ProgressOf(Of) ? EVisibility::SelfHitTestInvisible : EVisibility::Collapsed;
					})[SNew(SWowSheet).Owner(Of)]
				]
				+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Center).Padding(48.f)
				[
					SNew(SBox).Visibility_Lambda([Of]() {
						return Of.IsValid() && Of->IsTalkOpen() && !Of->IsPauseOpen() ? EVisibility::SelfHitTestInvisible : EVisibility::Collapsed;
					})[SNew(SWowTalk).Owner(Of)]
				]
				// (Last, so drawn on top.) Asleep, the screen goes dark (the body lies in its tent); a stun
				// grenade's white is over everything.
				+ SOverlay::Slot()
				[
					SNew(SWowDrawing).Draw([Of, Asleep](const FWowPen& Pen, double) {
						const UWowVitalsComponent* V = BodyOf(Of);
						if (V && V->IsSleeping())
						{
							Pen.Box({0.f, 0.f}, Pen.Size, FLinearColor(0.f, 0.f, 0.f, 0.92f));
							Asleep->SetKey(TEXT("hud.sleeping"));
							Pen.Text(*Asleep, Pen.Size * 0.5f, WowUi::Colour::Sand, {0.5f, 0.5f});
						}
						if (const float White = Of.IsValid() ? Of->FlashWhite() : 0.f; White > 0.001f)
						{
							Pen.Box({0.f, 0.f}, Pen.Size, FLinearColor(1.f, 1.f, 1.f, White), nullptr, 3);
						}
					})
				]
			];
		}

	private:
		TStrongObjectPtr<UMaterialInterface> Scope;
		FSlateBrush ScopeBrush;
	};
}

void AWowHUD::BeginPlay()
{
	Super::BeginPlay();
	AWowPlayerController* PC = Cast<AWowPlayerController>(GetOwningPlayerController());
	UGameViewportClient* Viewport = GetWorld() ? GetWorld()->GetGameViewport() : nullptr;
	if (!PC || !PC->IsLocalController() || !Viewport)
	{
		return;
	}
	Root = SNew(SWowHud).Owner(PC);
	Viewport->AddViewportWidgetForPlayer(PC->GetLocalPlayer(), Root.ToSharedRef(), 10);
}

void AWowHUD::EndPlay(const EEndPlayReason::Type EndPlayReason)
{
	APlayerController* PC = GetOwningPlayerController();
	UGameViewportClient* Viewport = GetWorld() ? GetWorld()->GetGameViewport() : nullptr;
	if (Root.IsValid() && Viewport && PC)
	{
		Viewport->RemoveViewportWidgetForPlayer(PC->GetLocalPlayer(), Root.ToSharedRef());
	}
	Root.Reset();
	Super::EndPlay(EndPlayReason);
}
