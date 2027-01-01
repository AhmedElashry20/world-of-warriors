// The player's controller, the part between his hands and his screen: the menu over the match, the score
// table and the map, where a hurt came from and what a shot did, the look with his own sensitivities,
// buttons tapped instead of held, which gun and which grenade, and what he chose in the lobby.
#include "Player/WowPlayerController.h"

#include "Engine/NetConnection.h"

#include "Combat/WowWeaponComponent.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "Kismet/GameplayStatics.h"
#include "Online/WowStore.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowOutfit.h"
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

int32 AWowPlayerController::HeldSlot() const
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	return W && W->GetLoadout() ? W->GetLoadout()->Slot : AskedSlot;
}

void AWowPlayerController::OnPrimary()
{
	AskedSlot = 0;
	bHolster = false;
}

void AWowPlayerController::OnPistol()
{
	AskedSlot = 1;
	bHolster = false;
}

void AWowPlayerController::OnSecond()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	if (W && W->GetLoadout() && W->GetLoadout()->Primary2 >= 0)
	{
		AskedSlot = 2;
		bHolster = false;
	}
}

void AWowPlayerController::OnSwitch(int32 Way)
{
	if (bHolster)
	{
		bHolster = false;  // (drawn again before it is changed)
		return;
	}
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	const Wow::Loadout* Kit = W ? W->GetLoadout() : nullptr;
	// In the order they are on the keys: the long gun, the pistol, the second long gun if there is one.
	const int32 Count = Kit && Kit->Primary2 >= 0 ? 3 : 2;
	AskedSlot = (HeldSlot() + Way + Count) % Count;
	if (AskedSlot == 0 && Kit && Kit->PrimaryEmpty())
	{
		AskedSlot = Count == 3 && HeldSlot() == 1 ? 2 : 1;
	}
}

void AWowPlayerController::OnHolster()
{
	bHolster = !bHolster;
}

void AWowPlayerController::OnLookOver()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (UWowArmsComponent* Hands = S ? S->GetHands() : nullptr)
	{
		Hands->LookOver();
	}
}

void AWowPlayerController::OnPickGun()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	const AWowPlayerState* PS = GetPlayerState<AWowPlayerState>();
	if (!W || !PS || !W->GetLoadout())
	{
		return;
	}
	// From the one picked last (or the one issued) to the next he may have, in the table's order.
	const TArray<FName>& Rows = W->GetRowNames();
	const int32 From = PS->Primary.IsNone() ? W->GetLoadout()->Primary : W->IndexOf(PS->Primary);
	for (int32 Step = 1; Step < Rows.Num(); ++Step)
	{
		const FName Row = Rows[(FMath::Max(From, 0) + Step) % Rows.Num()];
		if (W->MayChoose(Row))
		{
			W->ServerChoosePrimary(Row);
			return;
		}
	}
}

void AWowPlayerController::TellMode()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const Wow::Loadout* Kit = S && S->GetWeapon() ? S->GetWeapon()->GetLoadout() : nullptr;
	if (!Kit)
	{
		return;
	}
	const Wow::WeaponSim& Held = Kit->Current();
	const FName Gun(UTF8_TO_TCHAR(Held.Data.Id.c_str()));
	if (Gun == SeenWeapon && Held.Mode != SeenMode)
	{
		const Wow::FireMode Mode = Held.ModeNow();
		ClientToast_Implementation(TEXT("toast.fire_mode"),
			Mode == Wow::FireMode::Auto ? FName("fire_mode.auto") : Mode == Wow::FireMode::Burst ? FName("fire_mode.burst") : FName("fire_mode.single"), 0);
	}
	SeenWeapon = Gun;
	SeenMode = Held.Mode;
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

uint32 AWowPlayerController::ScreenButtons(uint32 Held, float DeltaTime)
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
		// Out of this kind: the first there is.
		const int32 Have[] = {St.Grenades, St.Smokes, St.Flashes};
		for (int32 I = 0; I < 3 && Have[ThrowKind] <= 0; ++I)
		{
			ThrowKind = Have[I] > 0 ? I : ThrowKind;
		}
	}
	// (What is thrown is a level, as the weapon is: the hands show it before it goes.)
	Out |= ThrowKind == Wow::Throwables::Smoke ? Wow::Input::Smoke : ThrowKind == Wow::Throwables::Flash ? Wow::Input::Flash : 0u;
	// A gun picked up is put in the hands by the server: what is asked for follows it, so that the next
	// key pressed is a change (the rules hear only those).
	SlotApart = HeldSlot() == AskedSlot ? 0.f : SlotApart + DeltaTime;
	if (SlotApart > 0.4f)
	{
		AskedSlot = HeldSlot();
		SlotApart = 0.f;
	}
	Out |= AskedSlot == 1 ? Wow::Input::Secondary : AskedSlot == 2 ? Wow::Input::Weapon2 : 0u;
	if (bHolster)
	{
		// The weapon put away: the trigger strikes.
		Out |= Wow::Input::Holster | ((Out & Wow::Input::Fire) != 0 ? Wow::Input::Melee : 0u);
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
	// (Without a name of his own he is "the warrior" in everyone's language, never the machine's name.)
	// (Among others he came in by a name already: Online/WowOnline.h puts it in the address.)
	const UNetConnection* Line = GetNetConnection();
	const FURL& Way = Line ? Line->URL : GetWorld()->URL;
	if (!Way.HasOption(TEXT("wow_name=")))
	{
		SetName(S.PlayerName.IsEmpty() ? TEXT("WARRIOR") : S.PlayerName);
	}
	ChooseGun(S.Primary);
	if (const UWowStore* Store = UWowStore::Of(this))
	{
		ServerWear(Store->Wire());
	}
}

void AWowPlayerController::ServerWear_Implementation(const TArray<uint8>& Numbers)
{
	// (Whether he owns it only his own device knows, until the accounts' service keeps it: it is looks alone.)
	if (AWowPlayerState* PS = GetPlayerState<AWowPlayerState>())
	{
		PS->Outfit = WowOutfit::Clean(Numbers);
	}
}

void AWowPlayerController::CountMatch()
{
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	const AWowPlayerState* PS = GetPlayerState<AWowPlayerState>();
	if (!GS || !PS || GS->bWorld)
	{
		return;
	}
	if (GS->Phase != EWowMatchPhase::Results)
	{
		if (GS->Phase == EWowMatchPhase::Playing && !bInMatch)
		{
			bInMatch = true;
			MatchName = FGuid::NewGuid().ToString(EGuidFormats::Digits);
		}
		return;
	}
	if (UWowStore* Store = bInMatch ? UWowStore::Of(this) : nullptr)
	{
		Store->MatchOver(MatchName, Wow::Store::XpOf(PS->MatchScore, GS->Winner >= 0 && GS->Winner == PS->Team, GS->Winner < 0));
	}
	bInMatch = false;
}

void AWowPlayerController::ChooseGun(FName Row)
{
	// (The server gives it when the mode and his level allow: UWowWeaponComponent::MayChoose.)
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (UWowWeaponComponent* W = S && !Row.IsNone() ? S->GetWeapon() : nullptr)
	{
		W->ServerChoosePrimary(Row);
	}
}
