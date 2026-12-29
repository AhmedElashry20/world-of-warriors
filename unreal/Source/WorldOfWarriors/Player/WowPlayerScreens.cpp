// The player's controller, the part between his hands and his screen: the menu over the match, the score
// table and the map, where a hurt came from and what a shot did, the look with his own sensitivities,
// buttons tapped instead of held, which gun and which grenade, and what he chose in the lobby.
#include "Player/WowPlayerController.h"

#include "Combat/WowWeaponComponent.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "Kismet/GameplayStatics.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "Rules/WowHudMath.h"
#include "UI/WowShell.h"
#include "UI/WowUiSubsystem.h"

// ---------------------------------------------------------------- The menu over the match

void AWowPlayerController::OpenPause()
{
	const UWowUiSubsystem* Ui = UWowUiSubsystem::Get(this);
	UGameViewportClient* View = GetWorld() ? GetWorld()->GetGameViewport() : nullptr;
	if (Pause || !View || IsTalkOpen() || (Ui && Ui->IsTravelling()))
	{
		return;
	}
	// What lies over the match is put away first.
	if (bSheetOpen)
	{
		OnSheet();
		return;
	}
	if (bMap)
	{
		bMap = false;
		return;
	}
	bBoard = false;
	TWeakObjectPtr<AWowPlayerController> Me(this);
	Pause = SNew(SWowShell).bPause(true).Owner(this).OnResume([Me]() {
		if (Me.IsValid())
		{
			Me->ClosePause();
		}
	});
	View->AddViewportWidgetContent(Pause.ToSharedRef(), 50);
	UiMode(true);
	if (GetNetMode() == NM_Standalone)
	{
		UGameplayStatics::SetGamePaused(this, true);
	}
}

void AWowPlayerController::ClosePause()
{
	if (!Pause)
	{
		return;
	}
	if (UGameViewportClient* View = GetWorld() ? GetWorld()->GetGameViewport() : nullptr)
	{
		View->RemoveViewportWidgetContent(Pause.ToSharedRef());
	}
	Pause.Reset();
	UiMode(false);
	if (GetNetMode() == NM_Standalone)
	{
		UGameplayStatics::SetGamePaused(this, false);
	}
}

void AWowPlayerController::EndPlay(const EEndPlayReason::Type Reason)
{
	ClosePause();
	Super::EndPlay(Reason);
}

// ---------------------------------------------------------------- The table and the map

void AWowPlayerController::OnBoard()
{
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	if (GS && GS->bWorld)
	{
		OnSheet();  // (a world has no score)
		return;
	}
	bBoard = !IsTalkOpen();
}

void AWowPlayerController::OnBoardOff()
{
	bBoard = false;
}

void AWowPlayerController::OnMap()
{
	// (In Life mode up on the d-pad eats, and chooses on the sheet.)
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	if (bSheetOpen || IsTalkOpen() || (UWowUiSubsystem::UsingPad() && GS && GS->bWorld))
	{
		return;
	}
	bMap = !bMap;
}

// ---------------------------------------------------------------- Hits given and taken

void AWowPlayerController::NoteHit(bool bHead, bool bKilled, bool bArmour)
{
	Hit.Kind = static_cast<int32>(bKilled ? Wow::Hud::Hit::Kill : bHead ? Wow::Hud::Hit::Head : bArmour ? Wow::Hud::Hit::Armour : Wow::Hud::Hit::Body);
	Hit.At = GetWorld()->GetTimeSeconds();
	++Hit.Count;
}

void AWowPlayerController::NoteHurt(const FVector& From, float Amount)
{
	// (A fall comes from nowhere: nothing to point at.)
	if (const APawn* Mine = GetPawn(); Mine && FVector::DistSquared(Mine->GetActorLocation(), From) < FMath::Square(60.0))
	{
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	LastHurts.RemoveAll([Now](const FHurt& H) { return Now - H.At > Wow::Hud::HurtShown; });
	// The same gun again: its mark is lit anew, not doubled.
	for (FHurt& H : LastHurts)
	{
		if (FVector::DistSquared(H.From, From) < FMath::Square(150.0))
		{
			H = {From, H.Amount * 0.5f + Amount, Now};
			return;
		}
	}
	LastHurts.Add({From, Amount, Now});
}

// ---------------------------------------------------------------- Looking round

void AWowPlayerController::OnLook(const FInputActionValue& Value)
{
	const FVector2D V = Value.Get<FVector2D>();
	const double PerCount = LookSensitivity * UWowUserSettings::Get().Sensitivity;
	Turn(V.X * PerCount, V.Y * PerCount);
}

void AWowPlayerController::OnStick(const FInputActionValue& Value)
{
	// Finer near the middle, the whole speed at its end.
	const FVector2D V = Value.Get<FVector2D>();
	const double Bent = V.Size() * FMath::RadiansToDegrees(UWowUserSettings::Get().StickSensitivity) * GetWorld()->GetDeltaSeconds();
	Turn(V.X * Bent, V.Y * Bent * 0.75);
}

void AWowPlayerController::Turn(double Right, double Up)
{
	if (bSheetOpen || IsTalkOpen() || IsLookInputIgnored())
	{
		return;  // the mouse is the sheet's (or the talk window's)
	}
	const UWowUserSettings& S = UWowUserSettings::Get();
	const AWowCharacter* Soldier = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* Gun = Soldier ? Soldier->GetWeapon() : nullptr;
	const Wow::WeaponData* Data = Gun ? Gun->HeldData() : nullptr;
	double Slower = 1.0;
	if (Data && Soldier->IsAlive() && PlayerCameraManager)
	{
		// The sight narrows the view: the same hand covers the same part of the screen, times his choice.
		const double Ads = FMath::Clamp<double>(Gun->AdsAmount(), 0.0, 1.0);
		const double Zoomed = FMath::Tan(FMath::DegreesToRadians(PlayerCameraManager->GetFOVAngle() * 0.5)) / FMath::Tan(FMath::DegreesToRadians(S.Fov * 0.5));
		Slower = FMath::Lerp(1.0, Zoomed * (Data->bScope ? S.ScopeSensitivity : S.AimSensitivity), Ads);
	}
	RotationInput.Yaw += static_cast<float>(Right * Slower);
	RotationInput.Pitch += static_cast<float>(Up * Slower * (S.bInvertY ? -1.0 : 1.0));
}

// ---------------------------------------------------------------- The guns and the grenades

void AWowPlayerController::OnPrimary()
{
	// Again: the other long gun, when he carries two.
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const bool bTwo = S && S->GetWeapon() && S->GetWeapon()->GetState().Primary2 >= 0;
	bSecondGun = bTwo && !bPistol && !bSecondGun;
	bPistol = false;
}

void AWowPlayerController::OnPistol()
{
	if (UWowUiSubsystem::UsingPad())
	{
		OnNextGun();  // (one button on the gamepad for all of them)
		return;
	}
	bPistol = !bPistol;
}

void AWowPlayerController::OnNextGun()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const bool bTwo = S && S->GetWeapon() && S->GetWeapon()->GetState().Primary2 >= 0;
	if (bPistol)
	{
		bPistol = false;
		bSecondGun = false;
	}
	else if (bTwo && !bSecondGun)
	{
		bSecondGun = true;
	}
	else
	{
		bPistol = true;
	}
}

void AWowPlayerController::OnGrenadeKind()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (bSheetOpen || !S || !S->GetWeapon())
	{
		return;
	}
	const FWowWeaponState& St = S->GetWeapon()->GetState();
	const int32 Have[] = {St.Grenades, St.Smokes, St.Flashes};
	for (int32 I = 1; I <= 3; ++I)
	{
		const int32 Next = (ThrowKind + I) % 3;
		if (Have[Next] > 0)
		{
			if (Next != ThrowKind)
			{
				UWowUiSubsystem::Play("toggle", 0.6f);
			}
			ThrowKind = Next;
			return;
		}
	}
}

uint32 AWowPlayerController::ScreenButtons(uint32 Held)
{
	const UWowUserSettings& S = UWowUserSettings::Get();
	const uint32 Tapped = (S.bToggleAim ? Wow::Input::Aim : 0u) | (S.bToggleCrouch ? Wow::Input::Crouch | Wow::Input::Prone : 0u)
		| (S.bToggleLean ? Wow::Input::LeanLeft | Wow::Input::LeanRight : 0u) | (S.bToggleSprint ? Wow::Input::Sprint : 0u);
	const AWowCharacter* Soldier = GetPawn<AWowCharacter>();
	if (!Soldier || !Soldier->IsAlive() || bSheetOpen)
	{
		Taps.Clear();
	}
	else if ((Taps.Latched() & Wow::Input::Sprint) != 0 && MoveValue.SizeSquared() < 0.04)
	{
		Taps.Drop(Wow::Input::Sprint);  // he stopped
	}
	uint32 Out = Taps.Step(Held, Tapped);
	const UWowWeaponComponent* Gun = Soldier ? Soldier->GetWeapon() : nullptr;
	if (Gun)
	{
		const FWowWeaponState& St = Gun->GetState();
		bSecondGun = bSecondGun && St.Primary2 >= 0;
		// Out of this kind: the first there is.
		const int32 Have[] = {St.Grenades, St.Smokes, St.Flashes};
		for (int32 I = 0; I < 3 && Have[ThrowKind] <= 0; ++I)
		{
			ThrowKind = Have[I] > 0 ? I : ThrowKind;
		}
	}
	if ((Out & Wow::Input::Grenade) != 0)
	{
		Out |= ThrowKind == Wow::Throwables::Smoke ? Wow::Input::Smoke : ThrowKind == Wow::Throwables::Flash ? Wow::Input::Flash : 0u;
	}
	if (bPistol)
	{
		Out |= Wow::Input::Secondary;
	}
	else if (bSecondGun)
	{
		Out |= Wow::Input::Weapon2;
	}
	return Out;
}

// ---------------------------------------------------------------- What was chosen in the lobby

void AWowPlayerController::TellChoices()
{
	if (bTold)
	{
		return;
	}
	bTold = true;
	const UWowUserSettings& S = UWowUserSettings::Get();
	if (!S.PlayerName.IsEmpty())
	{
		SetName(S.PlayerName);
	}
	ServerChooseGun(S.Primary);
}

void AWowPlayerController::ChooseGun(FName Row)
{
	ServerChooseGun(Row);
}

void AWowPlayerController::ServerChooseGun_Implementation(FName Row)
{
	Chosen = Row;
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	AWowCharacter* S = GetPawn<AWowCharacter>();
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	// This body only while the match has not begun, or it has only just come in (not a full magazine in
	// the middle of a fight).
	constexpr float JustCame = 3.f;
	if (Mode && Mode->MayChooseGun() && S && S->IsAlive() && GS && (GS->Phase == EWowMatchPhase::Warmup || S->GetGameTimeSinceCreation() < JustCame))
	{
		Mode->GiveChosenGun(S);
	}
}
