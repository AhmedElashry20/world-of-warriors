#include "UI/WowHUD.h"

#include "CanvasItem.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowStory.h"
#include "Styling/CoreStyle.h"
#include "Survival/WowInteractable.h"
#include "Survival/WowVitalsComponent.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/SCompoundWidget.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
	FText Str(const TCHAR* Key)
	{
		return FText::FromStringTable(FName(TEXT("WowStrings")), Key);
	}

	FText Clock(float Seconds)
	{
		const int32 S = FMath::Max(0, FMath::CeilToInt(Seconds));
		return FText::FromString(FString::Printf(TEXT("%d:%02d"), S / 60, S % 60));
	}

	class SWowHud : public SCompoundWidget
	{
	public:
		SLATE_BEGIN_ARGS(SWowHud) {}
			SLATE_ARGUMENT(TWeakObjectPtr<APlayerController>, Owner)
		SLATE_END_ARGS()

		void Construct(const FArguments& Args)
		{
			Owner = Args._Owner;
			const FSlateFontInfo Big = FCoreStyle::GetDefaultFontStyle("Bold", 26);
			const FSlateFontInfo Small = FCoreStyle::GetDefaultFontStyle("Regular", 16);
			ChildSlot
			[
				SNew(SOverlay)
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 16.f)
				[
					SNew(STextBlock).Font(Big).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::MatchText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 56.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::PhaseText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 84.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::ObjectiveText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Bottom).Padding(24.f, 24.f, 24.f, 64.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::NeedsText)
				]
				// The air: the wind against the way the soldier faces, and the weather.
				+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Top).Padding(24.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Justification(ETextJustify::Right).Text(this, &SWowHud::AirText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Bottom).Padding(24.f)
				[
					SNew(STextBlock).Font(Big).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::HealthText)
				]
				// The character sheet (Tab).
				+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Center).Padding(24.f)
				[
					MakeSheet(Small)
				]
				// What Use (F) would do here, and the last message, under the crosshair.
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center).Padding(0.f, 120.f, 0.f, 0.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::PromptText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Bottom).Padding(0.f, 0.f, 0.f, 120.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::ToastText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Bottom).Padding(24.f)
				[
					SNew(STextBlock).Font(Big).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::AmmoText)
				]
				// Asleep: the screen goes dark (the body lies in its tent).
				+ SOverlay::Slot().HAlign(HAlign_Fill).VAlign(VAlign_Fill)
				[
					SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).Visibility(EVisibility::HitTestInvisible)
						.BorderBackgroundColor(this, &SWowHud::SleepColour)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center)
				[
					SNew(STextBlock).Font(Small).ColorAndOpacity(FLinearColor(0.85f, 0.85f, 0.85f)).Text(this, &SWowHud::SleepText)
				]
				// (Last, so drawn on top.) A stun grenade's white, over everything else.
				+ SOverlay::Slot().HAlign(HAlign_Fill).VAlign(VAlign_Fill)
				[
					SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).Visibility(EVisibility::HitTestInvisible)
						.BorderBackgroundColor(this, &SWowHud::FlashColour)
				]
			];
		}

	private:
		AWowCharacter* Soldier() const
		{
			APlayerController* PC = Owner.Get();
			return PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		}

		const AWowGameState* Match() const
		{
			APlayerController* PC = Owner.Get();
			return PC && PC->GetWorld() ? PC->GetWorld()->GetGameState<AWowGameState>() : nullptr;
		}

		const UWowVitalsComponent* MyVitals() const
		{
			const AWowCharacter* S = Soldier();
			return S ? S->GetVitals() : nullptr;
		}

		FSlateColor SleepColour() const
		{
			const UWowVitalsComponent* V = MyVitals();
			return FSlateColor(FLinearColor(0.f, 0.f, 0.f, V && V->IsSleeping() ? 0.92f : 0.f));
		}

		FText SleepText() const
		{
			const UWowVitalsComponent* V = MyVitals();
			return V && V->IsSleeping() ? Str(TEXT("hud.sleeping")) : FText::GetEmpty();
		}

		FSlateColor FlashColour() const
		{
			const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
			return FSlateColor(FLinearColor(1.f, 1.f, 1.f, PC ? PC->FlashWhite() : 0.f));
		}

		FText HealthText() const
		{
			const AWowCharacter* S = Soldier();
			const UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
			if (!V)
			{
				return FText::GetEmpty();
			}
			FText Line = FText::Format(INVTEXT("{0} {1}"), Str(TEXT("hud.health")), FText::AsNumber(FMath::CeilToInt(V->GetHealth())));
			if (V->GetVest() > 0.f)
			{
				Line = FText::Format(INVTEXT("{0}   {1} {2}%"), Line, Str(TEXT("item.vest")), FText::AsNumber(FMath::RoundToInt(V->GetVest())));
			}
			// Wounds (the owner's sheet): what to treat and with what.
			const FWowProgress& P = V->GetProgress();
			const TCHAR* Wounds[] = {P.bBleeding ? TEXT("hud.bleeding") : nullptr, P.bLegWound ? TEXT("hud.leg_wound") : nullptr,
				P.bArmWound ? TEXT("hud.arm_wound") : nullptr};
			for (const TCHAR* Key : Wounds)
			{
				if (Key)
				{
					Line = FText::Format(INVTEXT("{0}\n{1}"), Line, Str(Key));
				}
			}
			return Line;
		}

		FText AmmoText() const
		{
			const AWowCharacter* S = Soldier();
			const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
			if (!W)
			{
				return FText::GetEmpty();
			}
			const FWowWeaponState& St = W->GetState();
			if (St.bReloading)
			{
				return Str(TEXT("range.reloading"));
			}
			return FText::Format(INVTEXT("{0} / {1}"), FText::AsNumber(St.Ammo), FText::AsNumber(St.Reserve));
		}

		FText MatchText() const
		{
			const AWowGameState* G = Match();
			if (!G || G->bWorld)
			{
				return FText::GetEmpty();
			}
			return FText::Format(INVTEXT("{0}  —  {1}   {2}"), FText::AsNumber(G->ScoreTeam0), FText::AsNumber(G->ScoreTeam1), Clock(G->Clock));
		}

		FText PhaseText() const
		{
			const AWowGameState* G = Match();
			if (!G || G->bWorld)
			{
				return FText::GetEmpty();
			}
			FFormatNamedArguments Args;
			switch (G->Phase)
			{
			case EWowMatchPhase::Warmup:
				Args.Add(TEXT("s"), FText::AsNumber(FMath::CeilToInt(G->Clock)));
				return FText::Format(Str(TEXT("match.warmup")), Args);
			case EWowMatchPhase::Playing:
				Args.Add(TEXT("n"), FText::AsNumber(G->ScoreLimit));
				if (G->HardpointRadius > 0.f)
				{
					return FText::Format(Str(TEXT("match.hp_goal")), Args);
				}
				if (!G->Flags.IsEmpty())
				{
					return FText::Format(Str(TEXT("match.dom_goal")), Args);
				}
				if (G->ZoneRadius > 0.f)
				{
					return Str(TEXT("match.last_standing"));
				}
				return FText::Format(Str(TEXT("match.first_to")), Args);
			case EWowMatchPhase::Results:
			{
				const APlayerController* PC = Owner.Get();
				const AWowPlayerState* Me = PC ? PC->GetPlayerState<AWowPlayerState>() : nullptr;
				if (G->Winner < 0)
				{
					return Str(TEXT("match.draw"));
				}
				return Str(Me && Me->Team == G->Winner ? TEXT("match.victory") : TEXT("match.defeat"));
			}
			}
			return FText::GetEmpty();
		}

		// Life mode's body: food, water, fatigue (and the flask).
		FText NeedsText() const
		{
			const AWowCharacter* S = Soldier();
			const UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
			if (!V || !V->bNeedsEnabled)
			{
				return FText::GetEmpty();
			}
			const FText Line = FText::Format(INVTEXT("{0} {1}   {2} {3}   {4} {5}   {6} {7}"), Str(TEXT("hud.hunger")),
				FText::AsNumber(FMath::RoundToInt(V->GetHunger())), Str(TEXT("hud.thirst")), FText::AsNumber(FMath::RoundToInt(V->GetThirst())),
				Str(TEXT("hud.fatigue")), FText::AsNumber(FMath::RoundToInt(V->GetFatigue())),
				FText::AsNumber(FMath::RoundToInt(V->GetFlaskMl())), Str(TEXT("unit.ml")));
			const FText Wet0 = V->IsSwimming() ? FText::Format(INVTEXT("{0}   [{1}]"), Line, Str(TEXT("hud.swimming"))) : Line;
			// The money, once the backend's is known (Life mode).
			FText Wet = Wet0;
			if (V->GetMoney() >= 0)
			{
				FFormatNamedArguments M;
				M.Add(TEXT("n"), FText::AsNumber(V->GetMoney()));
				Wet = FText::Format(INVTEXT("{0}   {1}"), Wet0, FText::Format(Str(TEXT("hud.money")), M));
			}
			// A caravan escorted: how far and its health, or that it waits.
			if (V->GetEscortProgress() >= 0.f)
			{
				FFormatNamedArguments E;
				E.Add(TEXT("pct"), FText::AsNumber(FMath::FloorToInt(V->GetEscortProgress() * 100.f)));
				E.Add(TEXT("hp"), FText::AsNumber(FMath::CeilToInt(V->GetEscortHealth())));
				const FText Line2 = V->IsEscortWaiting() ? Str(TEXT("hud.escort_wait")) : FText::Format(Str(TEXT("hud.escort")), E);
				Wet = FText::Format(INVTEXT("{0}\n{1}"), Wet, Line2);
			}
			// A parcel carried: where to and the in-game hours left.
			if (V->GetJobTo().IsNone())
			{
				return Wet;
			}
			FFormatNamedArguments Args;
			Args.Add(TEXT("item"), Str(*(TEXT("place.") + V->GetJobTo().ToString())));
			Args.Add(TEXT("hours"), FText::AsNumber(FMath::Max(0, FMath::CeilToInt(V->GetJobDeadline() - V->ClockHours()))));
			return FText::Format(INVTEXT("{0}\n{1}"), Wet, FText::Format(Str(TEXT("hud.job")), Args));
		}

		FText PromptText() const
		{
			// Worked out ten times a second by the controller, not every frame here.
			const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
			return PC ? PC->PromptText() : FText::GetEmpty();
		}

		FText ToastText() const
		{
			const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
			return PC ? PC->ToastText() : FText::GetEmpty();
		}

		const FWowProgress* Progress() const
		{
			const AWowCharacter* S = Soldier();
			const UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
			return V ? &V->GetProgress() : nullptr;
		}

		bool SheetOpen() const
		{
			const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
			return PC && PC->IsSheetOpen() && Progress();
		}

		// Level and age, experience, points to spend; each attribute with a "+" while a point is
		// there to spend; the skills; the combat proficiency (not a chance of winning).
		TSharedRef<SWidget> MakeSheet(const FSlateFontInfo& Font)
		{
			TSharedRef<SVerticalBox> Box = SNew(SVerticalBox);
			auto Line = [&Box, &Font](TFunction<FText()> Get, float Top = 2.f) {
				Box->AddSlot().AutoHeight().Padding(0.f, Top, 0.f, 0.f)
				[
					SNew(STextBlock).Font(Font).AutoWrapText(true).Text_Lambda(MoveTemp(Get))
				];
			};
			Line([this]() {
				const FWowProgress* P = Progress();
				FFormatNamedArguments A;
				A.Add(TEXT("level"), FText::AsNumber(P ? P->Level : 1));
				A.Add(TEXT("age"), FText::AsNumber(P ? P->Age : 18));
				return FText::Format(Str(TEXT("sheet.summary")), A);
			}, 0.f);
			Line([this]() {
				const FWowProgress* P = Progress();
				return FText::Format(INVTEXT("{0}: {1} / {2}"), Str(TEXT("sheet.xp")), FText::AsNumber(FMath::FloorToInt(P ? P->Xp : 0.f)),
					FText::AsNumber(FMath::RoundToInt(P ? P->XpNext : 0.f)));
			});
			Line([this]() {
				FFormatNamedArguments A;
				A.Add(TEXT("n"), FText::AsNumber(Progress() ? Progress()->FreePoints : 0));
				return FText::Format(Str(TEXT("sheet.free_points")), A);
			});
			Line([this]() {
				const FWowProgress* P = Progress();
				FNumberFormattingOptions One;
				One.SetMaximumFractionalDigits(1).SetMinimumFractionalDigits(1);
				return FText::Format(INVTEXT("{0}: {1} / {2} {3}"), Str(TEXT("sheet.load")), FText::AsNumber(P ? P->LoadKg : 0.f, &One),
					FText::AsNumber(P ? P->CarryKg : 0.f, &One), Str(TEXT("unit.kg")));
			});
			Line([]() { return Str(TEXT("sheet.attributes")); }, 10.f);
			for (int32 I = 0; I < static_cast<int32>(Wow::Attr::Count); ++I)
			{
				const FString Key = FString(TEXT("attr.")) + UTF8_TO_TCHAR(Wow::AttrKey(static_cast<Wow::Attr>(I)));
				Box->AddSlot().AutoHeight().Padding(0.f, 2.f, 0.f, 0.f)
				[
					SNew(SHorizontalBox)
					+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
					[
						SNew(STextBlock).Font(Font).Text_Lambda([this, I, Key]() {
							const FWowProgress* P = Progress();
							const float V = P && P->Attributes.IsValidIndex(I) ? P->Attributes[I] : 0.f;
							return FText::Format(INVTEXT("{0}  {1}"), Str(*Key), FText::AsNumber(FMath::RoundToInt(V)));
						})
					]
					+ SHorizontalBox::Slot().AutoWidth().Padding(12.f, 0.f, 0.f, 0.f)
					[
						// Not focusable: a click must not leave Space or the pad's A pressing it again.
						SNew(SButton).Text(INVTEXT("+")).IsFocusable(false).IsEnabled_Lambda([this, I]() {
							const FWowProgress* P = Progress();
							const AWowCharacter* S = Soldier();
							const double Cap = S ? S->Rules().AttributeCap : 20.0;
							return P && P->FreePoints > 0 && P->Attributes.IsValidIndex(I) && P->Attributes[I] + 1.0 <= Cap;
						}).OnClicked_Lambda([this, I]() {
							if (AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get()))
							{
								PC->SpendPoint(I);
							}
							return FReply::Handled();
						})
					]
				];
			}
			Line([]() { return Str(TEXT("sheet.skills")); }, 10.f);
			for (int32 I = 0; I < static_cast<int32>(Wow::Skill::Count); ++I)
			{
				const FString Key = FString(TEXT("skill.")) + UTF8_TO_TCHAR(Wow::SkillKey(static_cast<Wow::Skill>(I)));
				Line([this, I, Key]() {
					const FWowProgress* P = Progress();
					const float V = P && P->Skills.IsValidIndex(I) ? P->Skills[I] : 0.f;
					FNumberFormattingOptions One;
					One.SetMaximumFractionalDigits(1).SetMinimumFractionalDigits(1);
					return FText::Format(INVTEXT("{0}  {1}"), Str(*Key), FText::AsNumber(V, &One));
				});
			}
			Line([this]() {
				const FWowProgress* P = Progress();
				return FText::Format(INVTEXT("{0}  {1}%"), Str(TEXT("sheet.proficiency")), FText::AsNumber(FMath::RoundToInt(P ? P->Proficiency : 0.f)));
			}, 10.f);
			Line([]() { return Str(TEXT("create.prof_note")); });
			Line([]() { return Str(TEXT("sheet.close_hint")); }, 10.f);
			return SNew(SBorder)
				.BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
				.BorderBackgroundColor(FLinearColor(0.f, 0.f, 0.f, 0.7f))
				.Padding(16.f)
				.Visibility_Lambda([this]() { return SheetOpen() ? EVisibility::Visible : EVisibility::Collapsed; })
				[
					SNew(SBox).MaxDesiredWidth(420.f)
					[
						Box
					]
				];
		}

		// Wind 24 km/h · headwind, and the weather when it is not clear (or a storm on its way).
		FText AirText() const
		{
			const AWowCharacter* S = Soldier();
			const AWowGameState* G = Match();
			if (!S || !G || !S->IsAlive())
			{
				return FText::GetEmpty();
			}
			const Wow::Balance& B = S->Rules();
			const Wow::Vec2 W = G->WindNow(B);
			const double Kmh = W.Length() * 3.6;
			// Against the way it moves, or faces when standing.
			const FVector Vel = S->GetVelocity();
			const FVector Way = Vel.SizeSquared2D() > 900.0 ? Vel : S->GetActorForwardVector();
			const double Along = Wow::Wind::Along(WowConvert::DirToRules(Way.GetSafeNormal2D()), W) / FMath::Max(0.001, W.Length());
			const TCHAR* WayKey = Along < -0.35 ? TEXT("hud.headwind") : (Along > 0.35 ? TEXT("hud.tailwind") : TEXT("hud.crosswind"));
			FText Line = FText::Format(INVTEXT("{0} {1} {2}  \u00B7  {3}"), Str(TEXT("hud.wind")), FText::AsNumber(FMath::RoundToInt(Kmh)),
				Str(TEXT("unit.kmh")), Str(WayKey));
			// Carrying too much: slower (CLAUDE.md section 4: -35%), in every mode.
			if (const UWowVitalsComponent* V = S->GetVitals(); V && V->GetProgress().bOverloaded)
			{
				Line = FText::Format(INVTEXT("{0}\n{1}"), Line, Str(TEXT("hud.overloaded")));
			}
			const Wow::Weather::Sky Sky = G->SkyNow(B);
			if (Sky.Dust >= 0.6)
			{
				return FText::Format(INVTEXT("{0}\n{1}"), Line, Str(TEXT("weather.storm")));
			}
			// A storm on its way is told first (in dust too).
			if (Sky.Next == Wow::Weather::Kind::Storm && Sky.Now != Wow::Weather::Kind::Storm && Sky.NextIn <= 300.0)
			{
				FFormatNamedArguments Args;
				Args.Add(TEXT("n"), FText::AsNumber(FMath::Max(1, FMath::CeilToInt(Sky.NextIn / 60.0))));
				return FText::Format(INVTEXT("{0}\n{1}"), Line, FText::Format(Str(TEXT("weather.storm_coming")), Args));
			}
			if (Sky.Dust >= 0.05)
			{
				return FText::Format(INVTEXT("{0}\n{1}"), Line, Str(TEXT("weather.dusty")));
			}
			if (Sky.Rain >= 0.3)
			{
				return FText::Format(INVTEXT("{0}\n{1}"), Line, Str(TEXT("weather.rain")));
			}
			// After the rain, while the ground dries.
			if (Sky.Wet >= 0.3)
			{
				return FText::Format(INVTEXT("{0}\n{1}"), Line, Str(TEXT("weather.wet")));
			}
			return Line;
		}

		// The mode's objective now: the hardpoint's holder and when it moves, or the circle.
		FText ObjectiveText() const
		{
			const AWowGameState* G = Match();
			if (!G || G->Phase != EWowMatchPhase::Playing)
			{
				return FText::GetEmpty();
			}
			FFormatNamedArguments Args;
			// A story mission: its objective (and the seconds left to hold or set), won or lost.
			if (G->StoryState >= 0)
			{
				const int32 Won = static_cast<int32>(Wow::Story::State::Won);
				const int32 Failed = static_cast<int32>(Wow::Story::State::Failed);
				if (G->StoryState == Won || G->StoryState == Failed)
				{
					return Str(G->StoryState == Won ? TEXT("story.won") : TEXT("story.failed"));
				}
				if (G->StoryObjective.IsNone())
				{
					return FText::GetEmpty();
				}
				const FText Obj = Str(*G->StoryObjective.ToString());
				if (G->StoryHoldLeft > 0.f)
				{
					Args.Add(TEXT("n"), FText::AsNumber(FMath::CeilToInt(G->StoryHoldLeft)));
					return FText::Format(INVTEXT("{0}  ({1})"), Obj, FText::Format(Str(TEXT("story.seconds_left")), Args));
				}
				return Obj;
			}
			// The drop: when to jump, when the parachute can be opened.
			if (const AWowCharacter* S = Soldier())
			{
				const Wow::Drop::Phase P = S->DropPhase();
				const UWowMovementComponent* Move = Cast<UWowMovementComponent>(S->GetCharacterMovement());
				Args.Add(TEXT("key"), EKeys::SpaceBar.GetDisplayName());
				if (P == Wow::Drop::Phase::Plane)
				{
					return FText::Format(Str(TEXT("range.plane_jump")), Args);
				}
				if (P == Wow::Drop::Phase::FreeFall && Move && Move->HeightOverGround() <= Wow::Drop::ChuteEarliest)
				{
					return FText::Format(Str(TEXT("range.chute_open")), Args);
				}
			}
			if (G->HardpointRadius > 0.f)
			{
				const APlayerController* PC = Owner.Get();
				const AWowPlayerState* Me = PC ? PC->GetPlayerState<AWowPlayerState>() : nullptr;
				const int32 H = G->HardpointHolder;
				const TCHAR* Key = H == 2 ? TEXT("match.hp_contested")
					: (H < 0 ? TEXT("match.hp_nobody") : (Me && Me->Team == H ? TEXT("match.hp_ours") : TEXT("match.hp_theirs")));
				Args.Add(TEXT("t"), Clock(G->HardpointClock));
				return FText::Format(Str(Key), Args);
			}
			if (G->ZoneRadius > 0.f)
			{
				if (G->ZoneState == 0)
				{
					Args.Add(TEXT("s"), FText::AsNumber(FMath::CeilToInt(G->ZoneClock)));
					return FText::Format(Str(TEXT("match.zone_wait")), Args);
				}
				return G->ZoneState == 1 ? Str(TEXT("match.zone_closing")) : FText::GetEmpty();
			}
			return FText::GetEmpty();
		}

		TWeakObjectPtr<APlayerController> Owner;
	};
}

void AWowHUD::BeginPlay()
{
	Super::BeginPlay();
	APlayerController* PC = GetOwningPlayerController();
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

void AWowHUD::DrawHUD()
{
	Super::DrawHUD();
	APlayerController* PC = PlayerOwner;
	const APawn* Me = PC ? PC->GetPawn() : nullptr;
	const UWorld* World = GetWorld();
	if (!Canvas || !Me || !World)
	{
		return;
	}
	// What to point at: the story's step, else the parcel's destination.
	TOptional<FVector> Target;
	const AWowGameState* G = World->GetGameState<AWowGameState>();
	if (G && G->StoryState == static_cast<int32>(Wow::Story::State::Playing) && !G->StoryObjective.IsNone())
	{
		Target = G->StoryTarget;
	}
	else if (const AWowCharacter* S = Cast<AWowCharacter>(Me))
	{
		const UWowVitalsComponent* V = S->GetVitals();
		if (V && !V->GetJobTo().IsNone())
		{
			for (TActorIterator<AWowJobPoint> It(GetWorld()); It; ++It)
			{
				if (It->Point == V->GetJobTo())
				{
					Target = It->GetActorLocation();
					break;
				}
			}
		}
	}
	FVector2D Screen;
	if (!Target.IsSet() || !PC->ProjectWorldLocationToScreen(Target.GetValue() + FVector(0.0, 0.0, 150.0), Screen, true))
	{
		return;
	}
	const int32 Metres = FMath::RoundToInt(FVector::Dist(Me->GetActorLocation(), Target.GetValue()) / 100.0);
	FCanvasTextItem Item(Screen, FText::FromString(FString::Printf(TEXT("[ %d ]"), Metres)), GEngine->GetMediumFont(), FLinearColor(1.f, 0.85f, 0.35f));
	Item.bCentreX = true;
	Item.bOutlined = true;
	Canvas->DrawItem(Item);
}
