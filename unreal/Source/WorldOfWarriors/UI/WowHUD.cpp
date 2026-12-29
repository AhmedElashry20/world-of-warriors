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
#include "Fx/WowFxSubsystem.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookSet.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCompass.h"
#include "Rules/WowStory.h"
#include "Rules/WowWeather.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"
#include "Rendering/DrawElements.h"
#include "Styling/CoreStyle.h"
#include "Widgets/SLeafWidget.h"
#include "Survival/WowInteractable.h"
#include "Survival/WowVitalsComponent.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Materials/MaterialInterface.h"
#include "UObject/StrongObjectPtr.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "World/WowLivingNpc.h"
#include "World/WowPlane.h"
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
		// In the language's own digits, as every other number on the HUD.
		FNumberFormattingOptions Two;
		Two.SetMinimumIntegralDigits(2);
		return FText::Format(INVTEXT("{0}:{1}"), FText::AsNumber(S / 60), FText::AsNumber(S % 60, &Two));
	}

	// The compass strip across the top (Wow::Compass; the test bed's hud_compass.gd): the heading
	// the view faces in the middle, ticks every 5 degrees, numbers every 15, the winds named,
	// fading to the ends; the mode's objectives at their bearing (Domination's flags in their
	// holders' colours, the hardpoint, a story's target).
	class SWowCompass : public SLeafWidget
	{
	public:
		SLATE_BEGIN_ARGS(SWowCompass) {}
			SLATE_ARGUMENT(TWeakObjectPtr<APlayerController>, Owner)
		SLATE_END_ARGS()

		static constexpr float Width = 440.f;
		static constexpr float Height = 30.f;

		void Construct(const FArguments& Args) { Owner = Args._Owner; }

		virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(Width, Height + 20.f); }

		virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out,
			int32 Layer, const FWidgetStyle& Style, bool bParentEnabled) const override
		{
			const APlayerController* PC = Owner.Get();
			const AWowCharacter* Me = PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
			if (!Me || !Me->IsAlive())
			{
				return Layer;
			}
			const FSlateBrush* White = FCoreStyle::Get().GetBrush("WhiteBrush");
			const TSharedRef<FSlateFontMeasure> Measure = FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
			const auto Box = [&](float X, float Y, float W, float H, const FLinearColor& C) {
				FSlateDrawElement::MakeBox(Out, Layer, Geo.ToPaintGeometry(FVector2D(W, H), FSlateLayoutTransform(FVector2D(X, Y))), White,
					ESlateDrawEffect::None, C);
			};
			const auto Text = [&](const FText& T, float CentreX, float Y, const FSlateFontInfo& Font, const FLinearColor& C) {
				const FVector2D Size = Measure->Measure(T, Font);
				FSlateDrawElement::MakeText(Out, Layer + 1, Geo.ToPaintGeometry(Size, FSlateLayoutTransform(FVector2D(CentreX - Size.X * 0.5, Y))), T,
					Font, ESlateDrawEffect::None, C);
			};
			const double H = Wow::Compass::HeadingOf(WowConvert::DirToRules(PC->GetControlRotation().Vector()));
			const float Mid = Width * 0.5f;
			const float PerDeg = static_cast<float>(Width / Wow::Compass::Span);
			Box(0.f, 0.f, Width, Height, FLinearColor(0.f, 0.f, 0.f, 0.22f));
			const FSlateFontInfo Cardinal = FCoreStyle::GetDefaultFontStyle("Bold", 13);
			const FSlateFontInfo Wind = FCoreStyle::GetDefaultFontStyle("Bold", 10);
			const FSlateFontInfo Number = FCoreStyle::GetDefaultFontStyle("Regular", 9);
			for (const Wow::Compass::Tick& T : Wow::Compass::Ticks(H))
			{
				const float X = Mid + static_cast<float>(T.Offset) * PerDeg;
				const float A = static_cast<float>(T.Alpha);
				switch (T.Kind)
				{
				case Wow::Compass::TickKind::Cardinal:
				case Wow::Compass::TickKind::Wind:
				{
					Box(X - 1.f, 2.f, 2.f, 10.f, FLinearColor(1.f, 1.f, 1.f, 0.9f * A));
					const FLinearColor C = T.Degrees == 0 ? FLinearColor(1.f, 0.82f, 0.45f, A) : FLinearColor(1.f, 1.f, 1.f, 0.9f * A);
					Text(WindLabel(T.Degrees, T.WindKey), X, 12.f, T.Kind == Wow::Compass::TickKind::Cardinal ? Cardinal : Wind, C);
					break;
				}
				case Wow::Compass::TickKind::Number:
					Box(X - 0.75f, 2.f, 1.5f, 7.f, FLinearColor(1.f, 1.f, 1.f, 0.9f * A));
					Text(NumberLabel(T.Degrees), X, 13.f, Number, FLinearColor(1.f, 1.f, 1.f, 0.6f * A));
					break;
				case Wow::Compass::TickKind::Minor:
				default:
					Box(X - 0.5f, 2.f, 1.f, 4.f, FLinearColor(1.f, 1.f, 1.f, 0.5f * A));
					break;
				}
			}
			// The objectives at their bearing.
			const AWowGameState* G = Me->GetWorld() ? Me->GetWorld()->GetGameState<AWowGameState>() : nullptr;
			const AWowPlayerState* Mine = PC->GetPlayerState<AWowPlayerState>();
			const int32 MyTeam = Mine ? Mine->Team : -1;
			const Wow::Vec3 From = WowConvert::ToRules(Me->GetActorLocation());
			const auto Mark = [&](const FVector& At, const FText& Label, const FLinearColor& C) {
				double X = 0.0;
				if (Wow::Compass::Place(Wow::Compass::OffHeading(H, Wow::Compass::BearingTo(From, WowConvert::ToRules(At))), Width, X))
				{
					Text(Label, static_cast<float>(X), 11.f, Cardinal, C);
				}
			};
			const FLinearColor Neutral(0.92f, 0.92f, 0.9f);
			const FLinearColor Ours = FLinearColor::FromSRGBColor(FColor(0x5a, 0xa0, 0xd8));
			const FLinearColor Theirs = FLinearColor::FromSRGBColor(FColor(0xd0, 0x61, 0x4b));
			if (G)
			{
				static const TCHAR* Letters[] = {TEXT("A"), TEXT("B"), TEXT("C"), TEXT("D"), TEXT("E")};
				for (int32 I = 0; I < G->Flags.Num() && I < UE_ARRAY_COUNT(Letters); ++I)
				{
					const int32 O = G->Flags[I].Owner;
					Mark(G->Flags[I].Position, FText::FromString(Letters[I]), O < 0 ? Neutral : (O == MyTeam ? Ours : Theirs));
				}
				if (G->HardpointRadius > 0.f)
				{
					const int32 Hd = G->HardpointHolder;
					const FLinearColor C = Hd == 2 ? FLinearColor(1.f, 0.8f, 0.3f) : (Hd < 0 ? Neutral : (Hd == MyTeam ? Ours : Theirs));
					Mark(G->HardpointCentre, FText::FromString(TEXT("\u25CE")), C);
				}
				if (G->StoryState >= 0 && !G->StoryObjective.IsNone())
				{
					Mark(G->StoryTarget, FText::FromString(TEXT("\u25C6")), FLinearColor(1.f, 0.82f, 0.45f));
				}
			}
			// Enemies heard firing: a red bar at their bearing along the strip's foot, a red edge
			// when they are beyond it; stronger the nearer and the newer (Wow::Compass::GunfireStrength).
			if (const UWowFxSubsystem* Fx = Me->GetWorld()->GetSubsystem<UWowFxSubsystem>())
			{
				const double Now = Me->GetWorld()->GetTimeSeconds();
				const bool bAllFoes = G && G->bWorld;  // Life mode: anyone can hurt anyone
				for (const UWowFxSubsystem::FHeardShot& Shot : Fx->HeardShots())
				{
					const AWowCharacter* Who = Shot.Who.Get();
					if (!Who || Who == Me || !Who->IsAlive())
					{
						continue;
					}
					const AWowPlayerState* WhoState = Who->GetPlayerState<AWowPlayerState>();
					if (!bAllFoes && WhoState && MyTeam >= 0 && WhoState->Team == MyTeam)
					{
						continue;  // a teammate
					}
					const Wow::Vec3 At = WowConvert::ToRules(Shot.At);
					const double Strength = Wow::Compass::GunfireStrength(Now - Shot.Time, std::hypot(At.X - From.X, At.Z - From.Z));
					if (Strength <= 0.0)
					{
						continue;
					}
					const FLinearColor Red(1.f, 0.22f, 0.15f, 0.95f * static_cast<float>(Strength));
					const double Off = Wow::Compass::OffHeading(H, Wow::Compass::BearingTo(From, At));
					double X = 0.0;
					if (Wow::Compass::Place(Off, Width, X))
					{
						Box(static_cast<float>(X) - 9.f, Height - 5.f, 18.f, 5.f, Red);
					}
					else
					{
						Box(Off > 0.0 ? Width - 4.f : 0.f, 4.f, 4.f, Height - 8.f, Red);
					}
				}
			}
			// The heading itself, under a marker in the middle.
			Box(Mid - 1.f, Height, 2.f, 5.f, FLinearColor(1.f, 0.82f, 0.45f));
			Text(FText::AsNumber(FMath::RoundToInt(H) % 360), Mid, Height + 5.f, Number, FLinearColor(1.f, 1.f, 1.f, 0.85f));
			return Layer + 1;
		}

	private:
		TWeakObjectPtr<APlayerController> Owner;
		// The labels, looked up once (string tables and number formatting each paint add up).
		mutable TMap<int32, FText> Labels;
		const FText& WindLabel(int32 Degrees, const char* Key) const
		{
			if (const FText* Have = Labels.Find(Degrees))
			{
				return *Have;
			}
			return Labels.Add(Degrees, Str(UTF8_TO_TCHAR(Key)));
		}
		const FText& NumberLabel(int32 Degrees) const
		{
			if (const FText* Have = Labels.Find(Degrees))
			{
				return *Have;
			}
			return Labels.Add(Degrees, FText::AsNumber(Degrees));
		}
	};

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
			if (UWowLookSet* Looks = GetDefault<UWowLookSettings>()->LookSet.LoadSynchronous(); Looks && Looks->ScopeMaterial)
			{
				Scope.Reset(Looks->ScopeMaterial);
				ScopeBrush.SetResourceObject(Looks->ScopeMaterial);
			}
			ChildSlot
			[
				SNew(SOverlay)
				// Through a scope: under everything else.
				+ SOverlay::Slot().HAlign(HAlign_Fill).VAlign(VAlign_Fill)
				[
					SNew(SImage).Image(&ScopeBrush).Visibility_Lambda([this] { return Scope && Scoped() ? EVisibility::HitTestInvisible : EVisibility::Collapsed; })
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 6.f)
				[
					SNew(SWowCompass).Owner(Owner)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 60.f)
				[
					SNew(STextBlock).Font(Big).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::MatchText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 100.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).Text(this, &SWowHud::PhaseText)
				]
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0.f, 128.f)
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
				// A conversation with a person of the Living World.
				+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Center).Padding(24.f)
				[
					MakeTalk(Small)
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
				// A scope's reading, under its centre (the rangefinder, the hold over and into the wind).
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center).Padding(0.f, 210.f, 0.f, 0.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).ColorAndOpacity(FLinearColor(1.f, 0.82f, 0.45f))
						.Text(this, &SWowHud::ScopeText)
				]
				// Under it, the breath: how to steady it, held, out of breath (red).
				+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center).Padding(0.f, 250.f, 0.f, 0.f)
				[
					SNew(STextBlock).Font(Small).ShadowOffset(FVector2D(1.f, 1.f)).ColorAndOpacity(this, &SWowHud::BreathColour)
						.Text(this, &SWowHud::BreathText)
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
			// The syringes and pills carried and the pills' energy (Wow::Loadout; the owner, Nov 1).
			if (const UWowWeaponComponent* W = S->GetWeapon())
			{
				const FWowWeaponState& St = W->GetState();
				if (St.Syringes > 0)
				{
					Line = FText::Format(INVTEXT("{0}   {1} {2}"), Line, Str(TEXT("item.syringe")), FText::AsNumber(St.Syringes));
				}
				if (St.Pills > 0)
				{
					Line = FText::Format(INVTEXT("{0}   {1} {2}"), Line, Str(TEXT("item.pills")), FText::AsNumber(St.Pills));
				}
				if (St.Boost > 0.f)
				{
					Line = FText::Format(INVTEXT("{0}\n{1} {2}"), Line, Str(TEXT("hud.energy")), FText::AsNumber(FMath::RoundToInt(St.Boost)));
				}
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

		// Aiming down a scope (the weapon's bScope, fully raised): the range to what is under the
		// centre (a trace from the eye, to the weapon's reach), and the hold for it
		// (Wow::Ballistics::HoldFor: the drop past the zero and the drift in the wind now), in
		// milliradians. Arrows: up/down the elevation, left/right the wind (where to hold).
		// The breath through a scope (Wow::View::Hands, the character's BreathState): the same lines
		// as the test bed's scope.
		TStrongObjectPtr<UMaterialInterface> Scope;
		FSlateBrush ScopeBrush;
		bool Scoped() const
		{
			const AWowCharacter* S = Soldier();
			const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
			return S && S->IsAlive() && W && W->IsScoped();
		}

		FText BreathText() const
		{
			if (!Scoped())
			{
				return FText::GetEmpty();
			}
			const int32 State = Soldier()->GetBreathState();
			return Str(State == 2 ? TEXT("range.breath_gasp") : (State == 1 ? TEXT("range.breath_hold") : TEXT("range.breath_hint")));
		}

		FSlateColor BreathColour() const
		{
			return Scoped() && Soldier()->GetBreathState() == 2 ? FLinearColor(1.f, 0.55f, 0.45f) : FLinearColor(0.92f, 0.9f, 0.85f);
		}

		FText ScopeText() const
		{
			const AWowCharacter* S = Soldier();
			const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
			const Wow::WeaponData* Data = W ? W->HeldData() : nullptr;
			const APlayerController* PC = Owner.Get();
			if (!S || !S->IsAlive() || !Data || !Data->bScope || W->AdsAmount() < 0.9 || !PC)
			{
				return FText::GetEmpty();
			}
			// Worked out ten times a second (a trace), as the prompts are.
			const double Now = S->GetWorld()->GetTimeSeconds();
			if (Now < ScopeNext && Now >= ScopeNext - 0.2)
			{
				return ScopeShown;
			}
			ScopeNext = Now + 0.1;
			const FVector Eye = S->EyeLocation();
			const FVector Dir = PC->GetControlRotation().Vector();
			const double Reach = FMath::Max(1.0, Data->MaxRange) * 100.0;
			FCollisionQueryParams Q(SCENE_QUERY_STAT(WowScopeRange), false, S);
			FHitResult Hit;
			if (!S->GetWorld()->LineTraceSingleByChannel(Hit, Eye, Eye + Dir * Reach, ECC_Visibility, Q))
			{
				ScopeShown = Str(TEXT("hud.scope_far"));
				return ScopeShown;
			}
			// The rangefinder rounds to 5 m, as a real one shows it.
			const double Range = FMath::Max(5.0, FMath::RoundToDouble(Hit.Distance / 100.0 / 5.0) * 5.0);
			// The wind as the server will take it for a shot fired now (BulletWay: the frame's view tick).
			const AWowGameState* GS = S->GetWorld()->GetGameState<AWowGameState>();
			const Wow::Vec2 Wind = GS ? GS->WindAt(GS->ViewTick() / AWowCharacter::PoseRate + GS->CalendarSeconds, S->Rules())
									  : AWowGameState::WindIn(S->GetWorld(), S->Rules());
			const Wow::Ballistics::Hold H =
				Wow::Ballistics::HoldFor(WowConvert::DirToRules(Dir), Wind, Range, Data->DriftK, Data->MuzzleSpeed, Data->ZeroRange);
			FNumberFormattingOptions One;
			One.MinimumFractionalDigits = 1;
			One.MaximumFractionalDigits = 1;
			const auto Signed = [&One](double V, const TCHAR* Plus, const TCHAR* Minus) {
				const double R = FMath::RoundToDouble(V * 10.0) / 10.0;
				return FText::Format(INVTEXT("{0}{1}"), FText::FromString(R > 0.0 ? Plus : (R < 0.0 ? Minus : TEXT(""))),
					FText::AsNumber(FMath::Abs(R), &One));
			};
			FFormatNamedArguments Args;
			Args.Add(TEXT("range"), FText::AsNumber(FMath::RoundToInt(Range)));
			Args.Add(TEXT("elev"), Signed(H.ElevationMil, TEXT("\u2191"), TEXT("\u2193")));
			Args.Add(TEXT("wind"), Signed(H.WindMil, TEXT("\u2192"), TEXT("\u2190")));
			ScopeShown = FText::Format(Str(TEXT("hud.scope")), Args);
			return ScopeShown;
		}
		mutable double ScopeNext = 0.0;
		mutable FText ScopeShown;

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
			// A mission from a conversation (Living World): what to do, how far along, the hours left.
			if (!V->GetLivingKind().IsEmpty())
			{
				FFormatNamedArguments L;
				const FName Target = V->GetLivingTarget();
				// (Only the name the step's kind has: a person's, or a place's.)
				const bool bPerson = V->GetLivingKind() == TEXT("talk");
				const bool bPlace = !bPerson && V->GetLivingKind() != TEXT("escort") && V->GetLivingKind() != TEXT("hunt");
				L.Add(TEXT("place"), bPlace && !Target.IsNone() ? Str(*(TEXT("place.") + Target.ToString())) : FText::GetEmpty());
				L.Add(TEXT("name"), bPerson && !Target.IsNone() ? AWowLivingNpc::NameOf(Target) : FText::GetEmpty());
				L.Add(TEXT("got"), FText::AsNumber(V->GetLivingGot()));
				L.Add(TEXT("need"), FText::AsNumber(V->GetLivingNeed()));
				L.Add(TEXT("hours"), FText::AsNumber(FMath::Max(0, FMath::CeilToInt(V->GetLivingDeadline() - V->ClockHours()))));
				const FString& Kind = V->GetLivingKind();
				const FString LineKey = Kind == TEXT("delivery") ? (V->GetLivingGot() > 0 ? TEXT("living.hud_deliver") : TEXT("living.hud_pick"))
					: FString(TEXT("living.hud_")) + Kind;
				// (Which step of how many, when there are several.)
				const FText Step = V->GetLivingSteps() > 1
					? FText::Format(INVTEXT(" ({0}/{1})"), FText::AsNumber(V->GetLivingStep() + 1), FText::AsNumber(V->GetLivingSteps()))
					: FText::GetEmpty();
				Wet = FText::Format(INVTEXT("{0}\n{1}{2}"), Wet, FText::Format(Str(*LineKey), L), Step);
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
				return P && P->Money >= 0 ? FText::Format(INVTEXT("{0}: {1}"), Str(TEXT("sheet.money")), FText::AsNumber(P->Money)) : FText::GetEmpty();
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
							// The gamepad's choice is marked (the d-pad moves it, right spends).
							const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
							const FText Mark = FText::FromString(PC && PC->SheetPick() == I ? TEXT("\u25B8 ") : TEXT("   "));
							return FText::Format(INVTEXT("{0}{1}  {2}"), Mark, Str(*Key), FText::AsNumber(FMath::RoundToInt(V)));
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
			// A mission from a conversation: given up here (pressed twice).
			Box->AddSlot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
			[
				SNew(SButton).IsFocusable(false)
				.Visibility_Lambda([this]() {
					const AWowCharacter* S = Soldier();
					const UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
					return V && !V->GetLivingKind().IsEmpty() ? EVisibility::Visible : EVisibility::Collapsed;
				})
				.OnClicked_Lambda([this]() {
					if (AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get()))
					{
						PC->AbandonMission();
					}
					return FReply::Handled();
				})
				[
					SNew(STextBlock).Font(Font).Text_Lambda([this]() {
						const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
						return Str(PC && PC->IsAbandonArmed() ? TEXT("living.abandon_confirm") : TEXT("living.abandon"));
					})
				]
			];
			Line([]() { return Str(TEXT("sheet.close_hint")); }, 10.f);
			Line([]() { return Str(TEXT("sheet.pad_hint")); });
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

		const AWowPlayerController* Talker() const
		{
			const AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
			return PC && PC->IsTalkOpen() ? PC : nullptr;
		}

		// The talk window: the person's name, the last lines, "...", a mission offered (take it or
		// not), the line being typed (Enter sends, Escape closes).
		TSharedRef<SWidget> MakeTalk(const FSlateFontInfo& Font)
		{
			const FSlateFontInfo Title = FCoreStyle::GetDefaultFontStyle("Bold", 18);
			auto Button = [this, &Font](const TCHAR* Key, TFunction<void(AWowPlayerController*)> Do) {
				return SNew(SButton).IsFocusable(false).OnClicked_Lambda([this, Do]() {
					if (AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get()))
					{
						Do(PC);
					}
					return FReply::Handled();
				})[SNew(STextBlock).Font(Font).Text(Str(Key))];
			};
			return SNew(SBorder)
				.BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
				.BorderBackgroundColor(FLinearColor(0.f, 0.f, 0.f, 0.75f))
				.Padding(16.f)
				.Visibility_Lambda([this]() { return Talker() ? EVisibility::Visible : EVisibility::Collapsed; })
				[
					SNew(SBox).WidthOverride(460.f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().AutoHeight()
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
							[
								SNew(STextBlock).Font(Title).Text_Lambda([this]() {
									const AWowPlayerController* PC = Talker();
									return PC ? AWowLivingNpc::NameOf(PC->TalkNpc()) : FText::GetEmpty();
								})
							]
							+ SHorizontalBox::Slot().AutoWidth()
							[
								Button(TEXT("living.close"), [](AWowPlayerController* PC) { PC->CloseTalk(); })
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
						[
							SNew(STextBlock).Font(Font).AutoWrapText(true).Text_Lambda([this]() {
								const AWowPlayerController* PC = Talker();
								if (!PC)
								{
									return FText::GetEmpty();
								}
								FTextBuilder All;
								for (const FWowTalkLine& L : PC->TalkLines())
								{
									All.AppendLine(L.bMine ? FText::Format(INVTEXT("\u25B8 {0}"), L.Text) : L.Text);
								}
								if (PC->IsTalkWaiting())
								{
									All.AppendLine(INVTEXT("..."));
								}
								return All.ToText();
							})
						]
						// A mission offered.
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
						[
							SNew(SVerticalBox)
							.Visibility_Lambda([this]() { return Talker() && Talker()->TalkOffer().IsSet() ? EVisibility::Visible : EVisibility::Collapsed; })
							+ SVerticalBox::Slot().AutoHeight()
							[
								SNew(STextBlock).Font(Font).AutoWrapText(true).ColorAndOpacity(FLinearColor(1.f, 0.82f, 0.45f)).Text_Lambda([this]() {
									const AWowPlayerController* PC = Talker();
									if (!PC || !PC->TalkOffer().IsSet())
									{
										return FText::GetEmpty();
									}
									// The title and brief, each step (its kind and its line of the story), the reward.
									const FWowTalkCard& C = PC->TalkOffer().GetValue();
									FTextBuilder Card;
									if (!C.Title.IsEmpty())
									{
										Card.AppendLine(FText::FromString(C.Title));
									}
									if (!C.Brief.IsEmpty())
									{
										Card.AppendLine(FText::FromString(C.Brief));
									}
									for (int32 I = 0; I < C.StepKinds.Num(); ++I)
									{
										const FText Line = C.StepLines.IsValidIndex(I) && !C.StepLines[I].IsEmpty() ? FText::FromString(C.StepLines[I]) : FText::GetEmpty();
										Card.AppendLine(FText::Format(INVTEXT("{0}. {1}  {2}"), FText::AsNumber(I + 1), Str(*(TEXT("living.kind.") + C.StepKinds[I])), Line));
									}
									FFormatNamedArguments A;
									A.Add(TEXT("money"), FText::AsNumber(C.Money));
									A.Add(TEXT("xp"), FText::AsNumber(C.Xp));
									Card.AppendLine(FText::Format(Str(TEXT("living.reward")), A));
									return Card.ToText();
								})
							]
							+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 6.f, 0.f, 0.f)
							[
								SNew(SHorizontalBox)
								+ SHorizontalBox::Slot().AutoWidth()
								[
									Button(TEXT("living.accept"), [](AWowPlayerController* PC) { PC->AnswerOffer(true); })
								]
								+ SHorizontalBox::Slot().AutoWidth().Padding(8.f, 0.f, 0.f, 0.f)
								[
									Button(TEXT("living.decline"), [](AWowPlayerController* PC) { PC->AnswerOffer(false); })
								]
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 0.f)
						[
							SAssignNew(TalkInput, SEditableTextBox)
							.Font(Font)
							.HintText(Str(TEXT("living.say_hint")))
							.ClearKeyboardFocusOnCommit(false)
							.OnTextCommitted_Lambda([this](const FText& Said, ETextCommit::Type How) {
								AWowPlayerController* PC = Cast<AWowPlayerController>(Owner.Get());
								if (!PC)
								{
									return;
								}
								if (How == ETextCommit::OnCleared)
								{
									PC->CloseTalk();  // Escape
								}
								else if (How == ETextCommit::OnEnter)
								{
									PC->SayLine(Said.ToString());
									if (TalkInput.IsValid())
									{
										TalkInput->SetText(FText::GetEmpty());
									}
								}
							})
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 6.f, 0.f, 0.f)
						[
							SNew(STextBlock).Font(FCoreStyle::GetDefaultFontStyle("Regular", 12)).ColorAndOpacity(FLinearColor(0.7f, 0.7f, 0.7f))
								.AutoWrapText(true).Text(Str(TEXT("living.paid_note")))
						]
					]
				];
		}

	public:
		// The typing line takes the keyboard when the window opens.
		virtual void Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime) override
		{
			SCompoundWidget::Tick(AllottedGeometry, InCurrentTime, InDeltaTime);
			const bool bOpen = Talker() != nullptr;
			if (bOpen && TalkInput.IsValid() && !TalkInput->HasKeyboardFocus())
			{
				// (Kept while open: a click on a button or the answer arriving does not lose the line.)
				FSlateApplication::Get().SetKeyboardFocus(TalkInput, EFocusCause::SetDirectly);
			}
		}

	private:
		TSharedPtr<SEditableTextBox> TalkInput;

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
			// Carrying too much: slower (PROJECT_NOTES.md section 4: -35%), in every mode.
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
				Args.Add(TEXT("key"), EKeys::F.GetDisplayName());
				if (P == Wow::Drop::Phase::Plane)
				{
					// (Only over the area, the green light on: before that the prompt says what to do.)
					const AWowPlane* Plane = AWowPlane::In(S->GetWorld());
					return Plane && Plane->Seconds() >= 0.0 ? FText::Format(Str(TEXT("range.plane_jump")), Args) : FText::GetEmpty();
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
				if (G->bZoneHeld)
				{
					return Str(TEXT("op.zone_held"));
				}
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
	else if (const AWowCharacter* S = Cast<AWowCharacter>(Me); S && S->GetVitals() && !S->GetVitals()->GetLivingTarget().IsNone())
	{
		// A mission from a conversation: its job point, or its escort's post.
		const FName Want = S->GetVitals()->GetLivingTarget();
		const FString& WantKind = S->GetVitals()->GetLivingKind();
		for (TActorIterator<AWowJobPoint> It(GetWorld()); It && !Target.IsSet() && WantKind != TEXT("escort") && WantKind != TEXT("talk"); ++It)
		{
			if (It->Point == Want)
			{
				Target = It->GetActorLocation();
			}
		}
		for (TActorIterator<AWowEscortPost> It(GetWorld()); It && !Target.IsSet() && WantKind == TEXT("escort"); ++It)
		{
			if (It->Escort == Want)
			{
				Target = It->GetActorLocation();
			}
		}
		for (TActorIterator<AWowLivingNpc> It(GetWorld()); It && !Target.IsSet() && WantKind == TEXT("talk"); ++It)
		{
			if (It->Npc == Want)
			{
				Target = It->GetActorLocation();
			}
		}
	}
	else if (const AWowCharacter* S2 = Cast<AWowCharacter>(Me))
	{
		const UWowVitalsComponent* V = S2->GetVitals();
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
