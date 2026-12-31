#include "Combat/WowWeaponComponent.h"

#include "AI/WowBotController.h"
#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"
#include "Combat/WowLootSubsystem.h"
#include "Combat/WowThrowable.h"
#include "Core/WowConvert.h"
#include "Data/WowWeaponRow.h"
#include "Engine/DataTable.h"
#include "Rules/WowArms.h"
#include "Rules/WowOnlineRules.h"
#include "Rules/WowPath.h"
#include "Rules/WowWounds.h"
#include "Survival/WowAnimal.h"
#include "World/WowTownsfolk.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerState.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Survival/WowInteractable.h"
#include "Survival/WowVitalsComponent.h"
#include "WorldOfWarriors.h"
#include "World/WowDoors.h"
#include "World/WowStreetHarm.h"

UWowWeaponComponent::UWowWeaponComponent()
{
	PrimaryComponentTick.bCanEverTick = false;
	SetIsReplicatedByDefault(true);
}

void UWowWeaponComponent::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(UWowWeaponComponent, State);
	DOREPLIFETIME_CONDITION(UWowWeaponComponent, Volleys, COND_SkipOwner);
}

AWowCharacter* UWowWeaponComponent::Soldier() const
{
	return Cast<AWowCharacter>(GetOwner());
}

void UWowWeaponComponent::BeginPlay()
{
	Super::BeginPlay();
	// The catalog: rifle first, pistol second (the loadout's slots), then the rest in table order.
	std::vector<Wow::WeaponData> Catalog;
	RowNames.Reset();
	if (!WeaponTable)
	{
		// The project's own table (Content/Data/Weapons.csv imported), unless a Blueprint set another.
		WeaponTable = LoadObject<UDataTable>(nullptr, TEXT("/Game/Data/DT_Weapons.DT_Weapons"), nullptr, LOAD_NoWarn | LOAD_Quiet);
	}
	if (WeaponTable)
	{
		TArray<FName> Names = WeaponTable->GetRowNames();
		Names.Remove(FName("rifle"));
		Names.Remove(FName("pistol"));
		Names.Insert(FName("pistol"), 0);
		Names.Insert(FName("rifle"), 0);
		for (const FName& Name : Names)
		{
			if (const FWowWeaponRow* Row = WeaponTable->FindRow<FWowWeaponRow>(Name, TEXT("WowWeaponComponent")))
			{
				Catalog.push_back(Row->ToRules(Name));
				RowNames.Add(Name);
			}
		}
	}
	if (Catalog.size() < 2)
	{
		UE_LOG(LogWow, Warning, TEXT("No weapon table (or no rifle and pistol rows): using the rules' built-in weapons"));
		Catalog = {Wow::WeaponData::Rifle(), Wow::WeaponData::Pistol(), Wow::WeaponData::Marksman(), Wow::WeaponData::Shotgun()};
		RowNames = {FName("rifle"), FName("pistol"), FName("dmr"), FName("shotgun")};
	}
	Loadout = MakeUnique<Wow::Loadout>(Catalog);
	BornAt = GetWorld()->GetTimeSeconds();
	PublishState();
}

FName UWowWeaponComponent::HeldHold() const
{
	const FWowWeaponRow* Row = WeaponTable ? WeaponTable->FindRow<FWowWeaponRow>(State.WeaponId, TEXT("WowLook"), false) : nullptr;
	const FString Kind = Row ? Row->Category : State.WeaponId.ToString();
	return Kind == TEXT("pistol") ? FName("pistol") : Kind == TEXT("shotgun") ? FName("shotgun")
		: Kind == TEXT("dmr") || Kind == TEXT("sniper") ? FName("marksman") : FName("rifle");
}

namespace
{
	FName KeyOfRow(const FWowWeaponRow* Row, FName Id)
	{
		const FString Kind = Row ? Row->Category : Id.ToString();
		return FName(UTF8_TO_TCHAR(Wow::Arms::KeyOf(Row ? TCHAR_TO_UTF8(*Row->Model) : "", TCHAR_TO_UTF8(*Kind), Row && Row->bScope).c_str()));
	}
}

FName UWowWeaponComponent::HeldKey() const
{
	// (The owner's own prediction is a moment ahead of the state.)
	const AWowCharacter* S = Soldier();
	const int32 Held = Loadout && S && S->IsLocallyControlled() ? Loadout->HeldIndex() : INDEX_NONE;
	const FName Id = RowNames.IsValidIndex(Held) ? RowNames[Held] : State.WeaponId;
	return KeyOfRow(WeaponTable ? WeaponTable->FindRow<FWowWeaponRow>(Id, TEXT("WowLook"), false) : nullptr, Id);
}

FName UWowWeaponComponent::ModelOf(FName Row)
{
	const UDataTable* Table = LoadObject<UDataTable>(nullptr, TEXT("/Game/Data/DT_Weapons.DT_Weapons"), nullptr, LOAD_NoWarn | LOAD_Quiet);
	return KeyOfRow(Table ? Table->FindRow<FWowWeaponRow>(Row, TEXT("WowLook"), false) : nullptr, Row);
}

float UWowWeaponComponent::AdsMoveFactor() const
{
	return Loadout ? static_cast<float>(Loadout->Current().Data.AdsMoveFactor) : 1.f;
}

float UWowWeaponComponent::AdsAmount() const
{
	return Loadout ? static_cast<float>(Loadout->Current().Ads) : 0.f;
}

bool UWowWeaponComponent::IsScoped() const
{
	const Wow::WeaponData* Data = HeldData();
	return Data && Data->bScope && AdsAmount() >= 0.9f;
}

FVector2D UWowWeaponComponent::RecoilDegrees() const
{
	if (!Loadout)
	{
		return FVector2D::ZeroVector;
	}
	const Wow::Vec2 R = Loadout->Current().Recoil;
	return FVector2D(R.X, R.Y);
}

uint64 UWowWeaponComponent::SeedFor(uint32 Seq) const
{
	// The same on the server and the shooter's machine: the player's id and the frame.
	const AWowCharacter* S = Soldier();
	const APlayerState* PS = S ? S->GetPlayerState() : nullptr;
	const uint64 Player = PS ? static_cast<uint64>(static_cast<uint32>(PS->GetPlayerId())) : 0;
	return Wow::Math::Mix((Player << 32) ^ Seq);
}

namespace
{
	// A blow with the fists or the weapon's own weight needs the hands: not firing, aiming, reloading,
	// healing or throwing.
	bool HandsFree(const Wow::Input& In, const Wow::LoadoutStepResult& Out, const Wow::Loadout& Kit)
	{
		constexpr uint32 GunBusy = Wow::Input::Fire | Wow::Input::Aim | Wow::Input::Reload | Wow::Input::Heal | Wow::Input::Boost | Wow::Input::Grenade;
		return Out.Fired == 0 && !In.Has(Kit.bAway ? GunBusy & ~(Wow::Input::Fire | Wow::Input::Aim) : GunBusy) && !Kit.Current().IsReloading();
	}
}

void UWowWeaponComponent::CountOwn(const Wow::LoadoutStepResult& Out, bool bStruck)
{
	LocalShots += static_cast<uint32>(Out.Fired);
	LocalThrows += Out.Throw >= 0.0 ? 1u : 0u;
	LocalStrikes += bStruck ? 1u : 0u;
	if (Out.bSwitched || Out.bModeChanged)
	{
		ChangedAt = GetWorld()->GetTimeSeconds();
	}
}

bool UWowWeaponComponent::MayChoose(FName Row) const
{
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	const AWowCharacter* S = Soldier();
	const FWowWeaponRow* Asked = WeaponTable ? WeaponTable->FindRow<FWowWeaponRow>(Row, TEXT("WowLoadout"), false) : nullptr;
	const UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
	return GS && GS->bChooseWeapons && Asked && Asked->Category != TEXT("pistol") && IndexOf(Row) != INDEX_NONE
		&& (!V || !V->HasSheet() || Asked->UnlockLevel <= FMath::Max(1, V->GetSheet().Level));
}

void UWowWeaponComponent::TakeChosen(FName Row)
{
	if (Loadout && MayChoose(Row))
	{
		Loadout->ChoosePrimary(IndexOf(Row));
		Loadout->Refill();
		PublishState();
	}
}

void UWowWeaponComponent::ServerChoosePrimary_Implementation(FName Row)
{
	AWowCharacter* S = Soldier();
	AWowPlayerState* PS = S ? S->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!PS || !MayChoose(Row))
	{
		return;
	}
	PS->Primary = Row;
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	const bool bNow = S->IsAlive() && !S->HandsBusy() && ((GS && GS->Phase == EWowMatchPhase::Warmup) || GetWorld()->GetTimeSeconds() - BornAt < ChooseWithin);
	if (bNow)
	{
		TakeChosen(Row);
	}
	if (AWowPlayerController* PC = Cast<AWowPlayerController>(S->GetController()))
	{
		const FWowWeaponRow* Asked = WeaponTable->FindRow<FWowWeaponRow>(Row, TEXT("WowLoadout"), false);
		PC->ClientToast(bNow ? TEXT("toast.weapon_taken") : TEXT("toast.weapon_next_life"), FName(*Asked->NameKey), 0);
	}
}

void UWowWeaponComponent::StepInput(const FWowInputFrame& InFrame, const Wow::Input& InRules, float DeltaSeconds, float SpeedMps, bool bGrounded, bool bSprinting)
{
	if (!Loadout)
	{
		return;
	}
	if (GetOwner()->HasAuthority())
	{
		StepAuthority(InRules, DeltaSeconds, SpeedMps, bGrounded, bSprinting);
		return;
	}
	// (With the numbers as they travel: the server's shot leaves along the very same line.)
	FWowInputFrame Frame = InFrame;
	Frame.Round();
	Wow::Input In;
	if (!Frame.ToRules(In))
	{
		return;
	}
	In.Buttons = InRules.Buttons;
	// Prediction: the same rules with the same frame and seed, to show the shots at once.
	const AWowCharacter* S = Soldier();
	const double Run = S ? S->Rules().RunSpeed : 3.8;
	if (const UWowVitalsComponent* V = S ? S->GetVitals() : nullptr)
	{
		Loadout->AimFactor = V->AimFactor();
		Loadout->KickFactor = V->KickFactor();
		// (Whether there is anything to heal, as the server will ask it.)
		Loadout->HpNow = V->GetHealth();
		Loadout->HpMax = V->GetMaxHealth();
		Loadout->bBleeding = V->GetSheet().BleedRate > 0.0;
		Loadout->bLimbHurt = V->GetSheet().bLegWound || V->GetSheet().bArmWound;
	}
	const Wow::LoadoutStepResult Out = Loadout->Step(In, DeltaSeconds, SpeedMps, bGrounded, bSprinting, Run, SeedFor(In.Seq));
	HeldButtons = In.Buttons;
	const bool bTired = S && S->GetVitals() && S->GetVitals()->GetStamina() < static_cast<float>(S->Rules().FistStamina);
	CountOwn(Out, S && Fists.Step(In.Has(Wow::Input::Melee) && HandsFree(In, Out, *Loadout), DeltaSeconds, S->Rules()) && !bTired);
	HandlingSounds(Out);
	if (!Out.Shots.empty() && S)
	{
		const FVector Eye = S->EyeLocation();
		TArray<FVector> Ends;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowShotPredicted), true, S);
		const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
		const Wow::WeaponData& Held = Loadout->Current().Data;
		for (const Wow::ShotDir& Shot : Out.Shots)
		{
			const FVector Dir = WowConvert::DirToUnreal(Wow::Math::Direction(Shot.Yaw, Shot.Pitch));
			// As far as the static world lets it go along the bullet's own way (the server's way, the
			// same clock-made wind): the shooter sees his own holes and dust at once. Soldiers are the
			// server's to say.
			const TArray<FVector> Way = BulletWay(Eye, Dir, In.ViewTick, Held);
			FVector End = Way.Num() > 0 ? Way.Last() : Eye;
			FHitResult Wall;
			for (int32 Seg = 0; Seg + 1 < Way.Num(); ++Seg)
			{
				if (GetWorld()->LineTraceSingleByObjectType(Wall, Way[Seg], Way[Seg + 1], Statics, Params))
				{
					End = Wall.ImpactPoint;
					break;
				}
			}
			OnShot.Broadcast(Eye, End);
			OnPredicted.Broadcast(In.Seq, Way, End);
			Ends.Add(End);
		}
		SoundVolley(Eye, Ends, Loadout->Current().Data);
	}
	Stepped.Add(Frame);
	++Unsent;
	FWowWeaponState Held = Holding();
	Held.Seq = Frame.Seq;
	HeldAt.Add(Held);
	if (HeldAt.Num() > HeldKept)
	{
		HeldAt.RemoveAt(0, HeldAt.Num() - HeldKept);
	}
}

bool UWowWeaponComponent::Strike(double Yaw)
{
	AWowCharacter* S = Soldier();
	UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
	if (!S || !V)
	{
		return false;
	}
	const Wow::Balance& B = S->Rules();
	if (!V->SpendStrike(B.FistStamina, B.FistFatigue))
	{
		Fists.Refused(B);
		return false;
	}
	// Who is there: soldiers it may hurt, and the game animals.
	const Wow::Vec3 Feet = S->CurrentPose().Feet;
	++StrikesMade;
	std::vector<Wow::Vec3> At;
	TArray<AActor*> Who;
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		AWowCharacter* Other = *It;
		if (Other == S || !Other->IsAlive() || Other->DropPhase() == Wow::Drop::Phase::Plane
			|| (Mode && !Mode->CanDamage(S->GetController(), Other->GetController())))
		{
			continue;
		}
		At.push_back(Other->CurrentPose().Feet);
		Who.Add(Other);
	}
	for (TActorIterator<AWowAnimal> It(GetWorld()); It; ++It)
	{
		AWowAnimal* A = *It;
		Wow::Vec3 F;
		double AYaw = 0.0;
		if (A->IsAlive() && A->SampleAt(GetWorld()->GetTimeSeconds() * AWowCharacter::PoseRate, F, AYaw))
		{
			At.push_back(F);
			Who.Add(A);
		}
	}
	// Nothing through a wall, a door or a tent's side: the nearest with a clear line from the eyes.
	const FVector Eye = S->EyeLocation();
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowStrike), false, S);
	for (int32 I = 0; I < Who.Num(); ++I)
	{
		Params.AddIgnoredActor(Who[I]);
	}
	int Hit = -1;
	std::vector<Wow::Vec3> Left = At;
	while (true)
	{
		const int Next = Wow::Melee::Pick(Feet, Yaw, Left, B);
		if (Next < 0)
		{
			break;
		}
		FHitResult Wall;
		const FVector Chest = Who[Next]->GetActorLocation();
		if (!GetWorld()->LineTraceSingleByObjectType(Wall, Eye, Chest, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
		{
			Hit = Next;
			break;
		}
		Left[static_cast<size_t>(Next)] = Wow::Vec3{1e9, 1e9, 1e9};  // behind cover: the next one
	}
	if (Hit < 0)
	{
		return true;  // (struck at the air)
	}
	const double Damage = Wow::Melee::Damage(V->GetSheet(), B);
	// Asked before the blow lands (a killing blow trains too).
	const bool bTrains = Mode && Mode->IsTrainingTarget(S->GetController(), Who[Hit]);
	bool bKilled = false;
	if (AWowCharacter* Other = Cast<AWowCharacter>(Who[Hit]))
	{
		if (UWowVitalsComponent* Its = Other->GetVitals())
		{
			bKilled = Its->ApplyDamage(static_cast<float>(Damage), false, true, S->GetController(), FName(TEXT("fists")));
			const FVector Blow = (Other->GetActorLocation() - S->GetActorLocation()).GetSafeNormal2D();
			const FVector Struck = Other->GetActorLocation() - Blow * 25.0 + FVector(0.0, 0.0, 35.0);
			Other->MulticastHit(Struck, -Blow, Blow, static_cast<uint8>(Wow::Wounds::Zone::Torso), static_cast<float>(Its->LastThrough()), bKilled);
		}
	}
	else if (AWowAnimal* A = Cast<AWowAnimal>(Who[Hit]))
	{
		bKilled = A->Hurt(static_cast<float>(Damage), S->GetActorLocation(), S->GetController());
	}
	// A blow that landed on an enemy or on game trains the hands (Godot: a strike on the dummy).
	if (bTrains)
	{
		V->Train(TEXT("strike"));
	}
	if (AWowPlayerController* PC = Cast<AWowPlayerController>(S->GetController()))
	{
		PC->ClientHitConfirm(false, bKilled);
	}
	return true;
}

uint32 UWowWeaponComponent::BusyButtons(uint32 Buttons, bool bBusy)
{
	constexpr uint32 Levels = Wow::Input::Secondary | Wow::Input::Weapon2 | Wow::Input::Holster;
	if (!bBusy)
	{
		HeldLevels = Buttons & Levels;
		return Buttons;
	}
	// Hands busy (the plane, deep water, asleep): no hand buttons, and the gun in the hands stays
	// the one it was (the weapon levels as they were, not a switch).
	return (Buttons & ~(Wow::Drop::HandButtons | Levels)) | HeldLevels;
}

void UWowWeaponComponent::TakeFrame(const FWowInputFrame& Frame)
{
	AWowCharacter* S = Soldier();
	if (!S || !S->IsAlive() || !Loadout)
	{
		return;
	}
	// At most one frame a tick on average (15 may be banked after a stall), and never one twice.
	const double Now = GetWorld()->GetTimeSeconds();
	FrameBudget = FMath::Min(15.0, FrameBudget + (Now - LastBudgetTime) * AWowCharacter::PoseRate);
	LastBudgetTime = Now;
	if (FrameBudget < 1.0 || (Frame.Seq <= LastSeq && LastSeq != 0))
	{
		return;
	}
	FrameBudget -= 1.0;
	LastSeq = Frame.Seq;
	Wow::Input In;
	if (!Frame.ToRules(In))
	{
		return;
	}
	OnInputTaken.Broadcast(S, bHasLastYaw ? static_cast<float>(FRotator::NormalizeAxis(Frame.Yaw - LastYaw)) : 0.f, HandSaid);
	LastYaw = Frame.Yaw;
	bHasLastYaw = true;
	// Asleep: nothing it sent counts (no lean, no move, no buttons).
	if (S->IsAsleep())
	{
		In.Buttons = 0;
		In.Move = Wow::Vec2();
	}
	// The lean is the server's too (it moves the head and shoulders for hits).
	S->StepLean(In, static_cast<float>(1.0 / AWowCharacter::PoseRate));
	const UCharacterMovementComponent* Move = S->GetCharacterMovement();
	const bool bGrounded = Move ? Move->IsMovingOnGround() : true;
	const bool bSprinting = Wow::Movement::IsSprinting(In) && S->GetVelocity().Size2D() > S->Rules().RunSpeed * 100.0 * 1.05;
	StepAuthority(In, static_cast<float>(1.0 / AWowCharacter::PoseRate), static_cast<float>(S->GetVelocity().Size2D() / 100.0), bGrounded, bSprinting);
}

void UWowWeaponComponent::StepAuthority(const Wow::Input& InFrame, float DeltaSeconds, float SpeedMps, bool bGrounded, bool bSprinting)
{
	AWowCharacter* S = Soldier();
	if (!S || !S->IsAlive())
	{
		return;
	}
	// The server's own check, whatever a client sent: no weapon from the plane to the ground.
	Wow::Input In = InFrame;
	In.Buttons = BusyButtons(In.Buttons, S->HandsBusy() || S->IsWeaponAway());
	if (UWowVitalsComponent* V = S->GetVitals())
	{
		Loadout->KickFactor = V->KickFactor();
		Loadout->HpNow = V->GetHealth();
		Loadout->HpMax = V->GetMaxHealth();
		Loadout->AimFactor = V->AimFactor();
		V->SetWeaponsKg(Loadout->WeightKg());
		Loadout->bBleeding = V->GetSheet().BleedRate > 0.0;
		Loadout->bLimbHurt = V->GetSheet().bLegWound || V->GetSheet().bArmWound;
	}
	const Wow::LoadoutStepResult Out = Loadout->Step(In, DeltaSeconds, SpeedMps, bGrounded, bSprinting, S->Rules().RunSpeed, SeedFor(In.Seq));
	// A fist strike (the server's alone: no prediction needed for a hit at arm's length), only with
	// the hands free of the gun (not firing, aiming, reloading, healing or throwing).
	const bool bFree = HandsFree(In, Out, *Loadout);
	UWowVitalsComponent* Hands = S->GetVitals();
	const double Quick = Hands && Hands->HasSheet() ? Wow::Vitals::StrikeTimeFactor(Hands->GetSheet(), S->Rules()) : 1.0;
	const bool bStruck = Fists.Step(In.Has(Wow::Input::Melee) && bFree, DeltaSeconds, S->Rules(), Quick) && Strike(In.Yaw);
	if (S->IsPlayerControlled() && S->IsLocallyControlled())
	{
		HeldButtons = In.Buttons;  // the host's own view
		CountOwn(Out, bStruck);
		HandlingSounds(Out);
	}
	if (!Out.Shots.empty())
	{
		const FVector Eye = S->EyeLocation();
		if (UWowVitalsComponent* Mine = S->GetVitals())
		{
			Mine->MarkCombat();
		}
		// The game around hears it, and the town.
		AWowAnimal::HeardShot(GetWorld(), Eye);
		AWowTownsfolk::HeardShot(GetWorld(), Eye);
		TArray<FVector> Ends;
		int32 Bodies = 0;
		bool bHurt = false;
		bool bHead = false;
		bool bKilled = false;
		bool bArmour = false;
		for (const Wow::ShotDir& Shot : Out.Shots)
		{
			const FVector Dir = WowConvert::DirToUnreal(Wow::Math::Direction(Shot.Yaw, Shot.Pitch));
			FShotResult R;
			Ends.Add(ResolveShot(Eye, Dir, In.ViewTick, Loadout->Current().Data, R));
			OnResolved.Broadcast(In.Seq, R.Victim, In.ViewTick, R.Tick);
			if (R.bBody && Ends.Num() <= 31)
			{
				Bodies |= 1 << (Ends.Num() - 1);
			}
			bHurt |= R.bHurt;
			bHead |= R.bHead;
			bKilled |= R.bKilled;
			bArmour |= R.bArmour;
		}
		MulticastShots(Ends, Eye, IndexOf(FName(UTF8_TO_TCHAR(Loadout->Current().Data.Id.c_str()))), Bodies);
		// The shooter hears what the volley did, once (a shotgun's eight pellets: one marker).
		if (bHurt)
		{
			if (AWowPlayerController* PC = Cast<AWowPlayerController>(S->GetController()))
			{
				PC->ClientHitConfirm(bHead, bKilled, bArmour);
			}
		}
		ShotAt = GetWorld()->GetTimeSeconds();
		// Every bot hears it (the brain decides what a shot that far off is to it).
		for (TActorIterator<AWowBotController> It(GetWorld()); It; ++It)
		{
			if (It->GetPawn() != S)
			{
				It->HearShot(Eye, S->GetController());
			}
		}
	}
	// The pills' energy runs down and gives a little health back (the rules' StepBoost).
	if (const double Back = Loadout->StepBoost(DeltaSeconds); Back > 0.0)
	{
		if (UWowVitalsComponent* V = S->GetVitals())
		{
			V->HealTo(V->GetHealth() + static_cast<float>(Back));
		}
	}
	if (Loadout->HealedTo >= 0.0)
	{
		if (UWowVitalsComponent* V = S->GetVitals())
		{
			V->HealTo(static_cast<float>(Loadout->HealedTo));
			// A bandage stops a bleeding; a kit mends the limbs too.
			V->Treated(Out.Healed == "kit");
		}
	}
	if (Out.Throw >= 0.0)
	{
		SpawnThrow(In, Out);
	}
	// USE pressed (not held): the nearest thing in reach is taken.
	const bool bUse = In.Has(Wow::Input::Use);
	if (bUse && !bUseHeld)
	{
		// A fire, a well, a palm first (Life mode's world), else what lies on the ground.
		AWowInteractable* Thing = AWowInteractable::Nearest(S);
		if (!Thing || !Thing->Interact(S))
		{
			UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>();
			AWowDoors* Doors = AWowDoors::Of(GetWorld());
			if ((!Loot || !Loot->PickUp(S, true)) && Doors)
			{
				Doors->Use(S);
			}
		}
	}
	bUseHeld = bUse;
	PublishState();
}

TArray<FVector> UWowWeaponComponent::BulletWay(const FVector& From, const FVector& Aimed, double ViewTick, const Wow::WeaponData& Data) const
{
	UWorld* World = GetWorld();
	const AWowCharacter* Shooter = Soldier();
	static const Wow::Balance Defaults;
	const Wow::Balance& B = Shooter ? Shooter->Rules() : Defaults;
	// The wind as it blew when the shot was fired (the frame's view tick on the world's calendar),
	// the same on the shooter's machine and the server.
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	const Wow::Vec2 Wind = GS ? GS->WindAt(ViewTick / AWowCharacter::PoseRate + GS->CalendarSeconds, B) : AWowGameState::WindIn(World, B);
	const Wow::Vec3 D = WowConvert::DirToRules(Aimed);
	// A straight line when the bullet would never stray a hand's breadth over the weapon's range
	// (a shotgun's pellets, a pistol in calm air); else segments of about 150 m.
	const double Range = FMath::Max(1.0, Data.MaxRange);
	// (Decided by the strongest crosswind there can be, so a weapon's shots do not change kind with the gusts.)
	const double Level = FMath::Max(1e-6, FMath::Sqrt(D.X * D.X + D.Z * D.Z));
	const Wow::Vec2 Worst{-D.Z / Level * B.WindMaxSpeed, D.X / Level * B.WindMaxSpeed};
	const bool bStraight = Wow::Ballistics::MostStray(D, Worst, Range, Data.DriftK, Data.MuzzleSpeed, Data.ZeroRange) < 0.15;
	const int Segments = bStraight ? 0 : FMath::Clamp(static_cast<int>(FMath::CeilToDouble(Range / 150.0)), 2, 8);
	TArray<FVector> Way;
	for (const Wow::Vec3& P : Wow::Ballistics::Path(WowConvert::ToRules(From), D, Wind, Range, Data.DriftK, Data.MuzzleSpeed, Data.ZeroRange, Segments))
	{
		Way.Add(WowConvert::ToUnreal(P));
	}
	return Way;
}

FVector UWowWeaponComponent::ResolveShot(const FVector& From, const FVector& Aimed, double ViewTick, const Wow::WeaponData& Data, FShotResult& Result)
{
	UWorld* World = GetWorld();
	AWowCharacter* Shooter = Soldier();
	// The soldiers where the shooter saw them (their pose log at the frame's view tick, no further back
	// than the shooter's own line explains, and never further than Wow::Online::MaxRewind).
	const APlayerState* Line = Shooter ? Shooter->GetPlayerState() : nullptr;
	const double At = Wow::Online::RewindTo(ViewTick / AWowCharacter::PoseRate, World->GetTimeSeconds(), Line ? Line->GetPingInMilliseconds() / 1000.0 : 0.0,
		Wow::Net::Behind::Longest) * AWowCharacter::PoseRate;
	Result.Tick = At;
	// The bullet's own way (Wow::Ballistics::Path: the wind's drift, the fall past the sights' zero),
	// tested segment by segment: it meets what the curved bullet meets, whatever lies behind.
	const TArray<FVector> Way = BulletWay(From, Aimed, At, Data);  // (the wind at the clamped tick: none picked from far off)
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowShot), true, Shooter);
	FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	// Who could be struck, sampled once for the whole way (not per segment).
	struct FCandidate
	{
		AWowCharacter* Body;
		Wow::Pose P;
	};
	TArray<FCandidate> Soldiers;
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		AWowCharacter* Other = *It;
		// Riders aboard the plane are not in the world yet (unseen, unhittable).
		Wow::Pose P;
		if (Other != Shooter && Other->IsAlive() && Other->DropPhase() != Wow::Drop::Phase::Plane && Other->History().Sample(At, P) && P.bAlive)
		{
			Soldiers.Add({Other, P});
		}
	}
	struct FPrey
	{
		AWowAnimal* Animal;
		Wow::Vec3 Feet;
		double Yaw;
		const Wow::Hunt::AnimalDef* Def;
	};
	TArray<FPrey> Animals;
	for (TActorIterator<AWowAnimal> It(World); It; ++It)
	{
		FPrey G{*It, Wow::Vec3{}, 0.0, It->Def()};
		if (G.Def && It->SampleAt(At, G.Feet, G.Yaw))
		{
			Animals.Add(G);
		}
	}
	// Whether a body at `Feet` is near enough the segment to be worth a test (3 m: any pose's reach).
	auto Close = [](const Wow::Vec3& Feet, const Wow::Vec3& O, const Wow::Vec3& D, double Len) {
		const Wow::Vec3 Mid = Feet + Wow::Vec3{0.0, 0.9, 0.0};
		const double T = FMath::Clamp((Mid - O).Dot(D), 0.0, Len);
		return (O + D * T - Mid).Length() < 3.0;
	};
	double Travelled = 0.0;  // metres flown before this segment
	for (int32 Seg = 0; Seg + 1 < Way.Num(); ++Seg)
	{
		const FVector Start = Way[Seg];
		const FVector Span = Way[Seg + 1] - Start;
		const double SpanLen = Span.Size();
		if (SpanLen <= 0.0)
		{
			continue;
		}
		const FVector Dir = Span / SpanLen;
		// The static world first: how far the bullet goes in this segment.
		FHitResult WorldHit;
		double Limit = SpanLen;
		const bool bWall = World->LineTraceSingleByObjectType(WorldHit, Start, Start + Span, Statics, Params);
		if (bWall)
		{
			Limit = WorldHit.Distance;
		}
		const Wow::Vec3 O = WowConvert::ToRules(Start);
		const Wow::Vec3 D = WowConvert::DirToRules(Dir);
		AWowCharacter* Victim = nullptr;
		Wow::Hit Best;
		Wow::Pose BestPose;
		// (A little past the segment's end: a body entered right at the joint is not lost between two.)
		const double Reach = Limit / 100.0 + (bWall ? 0.0 : 0.05);
		for (const FCandidate& C : Soldiers)
		{
			if (!Close(C.P.Feet, O, D, Reach))
			{
				continue;
			}
			const Wow::Hit H = Wow::Hitscan::HitPose(O, D, C.P.Feet, C.P.Stance, C.P.Yaw, C.P.Lean, Reach);
			if (H.bHit && (!Best.bHit || H.Dist < Best.Dist))
			{
				Best = H;
				BestPose = C.P;
				Victim = C.Body;
			}
		}
		// The game animals too, where the shooter saw them; the nearest of all is struck.
		AWowAnimal* Prey = nullptr;
		Wow::Hit PreyHit;
		for (const FPrey& G : Animals)
		{
			if (!Close(G.Feet, O, D, Reach))
			{
				continue;
			}
			const Wow::Hit H = Wow::Hunt::HitAnimal(O, D, G.Feet, G.Yaw, *G.Def, Reach);
			if (H.bHit && (!PreyHit.bHit || H.Dist < PreyHit.Dist))
			{
				PreyHit = H;
				Prey = G.Animal;
			}
		}
		if (Prey && (!Victim || PreyHit.Dist < Best.Dist))
		{
			Result.bBody = true;
			Result.bHurt = true;
			Result.bHead = PreyHit.bHead;
			Result.bKilled = Prey->Hurt(static_cast<float>(Data.DamageAt(Travelled + PreyHit.Dist, PreyHit.bHead)), From, Shooter ? Shooter->GetController() : nullptr);
			// Game trains the eye (in any mode).
			if (UWowVitalsComponent* Mine = Shooter->GetVitals())
			{
				Mine->TrainAimedHit();
			}
			return Start + Dir * (PreyHit.Dist * 100.0);
		}
		if (Victim)
		{
			Result.bBody = true;
			Result.Victim = Victim;
			const double Flown = Travelled + Best.Dist;
			AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
			if (!Mode || Mode->CanDamage(Shooter->GetController(), Victim->GetController()))
			{
				if (UWowVitalsComponent* V = Victim->GetVitals())
				{
					// Asked before the shot lands (a killing shot trains too).
					const bool bTrains = Mode && Mode->IsTrainingTarget(Shooter->GetController(), Victim);
					// Where on the body (Wow::Wounds): a limb takes less; a hard hit bleeds or hurts the limb.
					const Wow::Wounds::Zone Zone = Wow::Wounds::ZoneOf(O + D * Best.Dist, BestPose.Feet, BestPose.Stance, BestPose.Yaw, BestPose.Lean, Best.bHead);
					const double Damage = Data.DamageAt(Flown, Best.bHead) * Wow::Wounds::DamageFactor(Zone, Victim->Rules());
					Result.bHurt = true;
					Result.bHead = Best.bHead;
					// The vest covers the torso, the helmet the head; a limb is bare.
					const bool bArmoured = Zone == Wow::Wounds::Zone::Torso || Zone == Wow::Wounds::Zone::Head;
					const FName With(UTF8_TO_TCHAR(Data.Id.c_str()));
					Result.bKilled = V->ApplyDamage(static_cast<float>(Damage), Best.bHead, true, Shooter->GetController(), With, bArmoured);
					Result.bArmour = V->LastThrough() < Damage - 0.5;
					if (!Result.bKilled)
					{
						V->Wound(Zone, V->LastThrough(), Shooter->GetController(), With);
					}
					// Out of the body where it went in (from the body's own axis, leaning back at the shooter).
					const FVector Struck = Start + Dir * (Best.Dist * 100.0);
					const FVector Out = ((Struck - WowConvert::ToUnreal(BestPose.Feet)).GetSafeNormal2D() - Dir).GetSafeNormal();
					Victim->MulticastHit(Struck, Out, Dir, static_cast<uint8>(Zone), static_cast<float>(V->LastThrough()), Result.bKilled);
					UWowVitalsComponent* Mine = Shooter->GetVitals();
					if (bTrains && Mine)
					{
						Mine->TrainAimedHit();
					}
				}
			}
			return Start + Dir * (Best.Dist * 100.0);
		}
		if (bWall)
		{
			// A parked car counts what strikes it.
			if (UWowStreetHarm* Streets = World->GetSubsystem<UWowStreetHarm>())
			{
				Streets->Shot(WorldHit, Data.Pellets, Shooter ? Shooter->GetController() : nullptr);
			}
			return Start + Dir * Limit;
		}
		Travelled += SpanLen / 100.0;
	}
	return Way.Num() > 0 ? Way.Last() : From;
}

void UWowWeaponComponent::ShowShots(const TArray<FVector>& Ends, const FVector& From, int32 Weapon, int32 Bodies)
{
	// The shooter's own machine already drew its predicted shots.
	const AWowCharacter* S = Soldier();
	if (S && S->IsLocallyControlled() && !GetOwner()->HasAuthority())
	{
		// (But not whom they struck: that is the server's to say.)
		if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
		{
			const Wow::WeaponData Data = FiredWith(Weapon);
			Fx->Bodies(S, From, Ends, Bodies, &Data);
		}
		return;
	}
	for (const FVector& End : Ends)
	{
		OnShot.Broadcast(From, End);
	}
	SoundVolley(From, Ends, FiredWith(Weapon), Bodies);
}

Wow::WeaponData UWowWeaponComponent::FiredWith(int32 Weapon) const
{
	// The server and the shooter's own machine know the weapon in the hands.
	const AWowCharacter* S = Soldier();
	if (Loadout && (GetOwner()->HasAuthority() || (S && S->IsLocallyControlled())))
	{
		return Loadout->Current().Data;
	}
	// Elsewhere: the one the shot names (the replicated state may not have caught up after a switch).
	const FName Row = RowNames.IsValidIndex(Weapon) ? RowNames[Weapon] : State.WeaponId;
	const FWowWeaponRow* Found = WeaponTable ? WeaponTable->FindRow<FWowWeaponRow>(Row, TEXT("WowShotSound"), false) : nullptr;
	return Found ? Found->ToRules(Row) : (Loadout ? Loadout->Current().Data : Wow::WeaponData());
}

void UWowWeaponComponent::SoundVolley(const FVector& From, const TArray<FVector>& Ends, const Wow::WeaponData& Data, int32 Bodies) const
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || Ends.IsEmpty())
	{
		return;
	}
	if (UWowSoundSubsystem* Sounds = World->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->Volley(Soldier(), From, Ends, Data);
	}
	if (UWowFxSubsystem* Fx = World->GetSubsystem<UWowFxSubsystem>())
	{
		Fx->Volley(Soldier(), From, Ends, Bodies, &Data);
	}
	AWowCharacter::FeelShots(World, Soldier(), From, Ends);
}

void UWowWeaponComponent::HealWith(FName Kind)
{
	const std::string Name = TCHAR_TO_UTF8(*Kind.ToString());
	if (Loadout && Loadout->MayUse(Name))
	{
		Loadout->HealAsk = Name;
	}
	if (!GetOwner()->HasAuthority())
	{
		ServerHealWith(Kind);
	}
}

void UWowWeaponComponent::ServerHealWith_Implementation(FName Kind)
{
	HealWith(Kind);
}

void UWowWeaponComponent::HandlingSounds(const Wow::LoadoutStepResult& Out) const
{
	UWorld* World = GetWorld();
	if (!Loadout || !World || World->GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	const std::vector<Wow::Sound::Cue> Cues = Wow::Sound::Handling(Out, Loadout->Current());
	if (!Cues.empty())
	{
		if (UWowSoundSubsystem* Sounds = World->GetSubsystem<UWowSoundSubsystem>())
		{
			Sounds->Handling(Cues);
		}
	}
}

void UWowWeaponComponent::SpawnThrow(const Wow::Input& In, const Wow::LoadoutStepResult& Out)
{
	AWowCharacter* S = Soldier();
	if (!S)
	{
		return;
	}
	const int32 Kind = Out.bThrowFlash ? Wow::Throwables::Flash : (Out.bThrowSmoke ? Wow::Throwables::Smoke : Wow::Throwables::Frag);
	// From the hand: a little ahead of and below the eye, with half the body's speed.
	const FVector Look = WowConvert::DirToUnreal(Wow::Math::Direction(In.Yaw, In.Pitch));
	const FVector From = S->EyeLocation() + Look * 40.0 - FVector(0, 0, 15.0);
	const Wow::Vec3 V = Wow::GrenadeSim::ThrowVelocity(In.Yaw, In.Pitch, WowConvert::DirToRules(S->GetVelocity() / 100.0));
	FActorSpawnParameters Params;
	Params.Owner = S;
	Params.Instigator = S;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	UClass* Class = ThrowableClass ? *ThrowableClass : AWowThrowable::StaticClass();
	if (AWowThrowable* G = GetWorld()->SpawnActor<AWowThrowable>(Class, From, FRotator::ZeroRotator, Params))
	{
		G->Launch(Kind, WowConvert::DirToUnreal(V) * 100.0, Wow::GrenadeSim::Fuse - Out.Throw, S->GetController());
	}
}

void UWowWeaponComponent::OnRep_State()
{
	if (!Loadout || GetOwner()->HasAuthority())
	{
		return;
	}
	// What this machine had predicted at the frame the server speaks of: the same, and there is nothing
	// to put right (it is some frames further on by now: rounds fired since, a switch begun since).
	FWowWeaponState* Then = HeldAt.FindByPredicate([this](const FWowWeaponState& H) { return H.Seq == State.Seq; });
	if (Then && Then->Primary == State.Primary && Then->Primary2 == State.Primary2 && Then->Slot == State.Slot && Then->Smokes == State.Smokes
		&& Then->Flashes == State.Flashes && Then->Grenades == State.Grenades && Then->Bandages == State.Bandages && Then->Kits == State.Kits
		&& Then->Syringes == State.Syringes && Then->Pills == State.Pills && Then->Backpack == State.Backpack && Then->FireMode == State.FireMode
		&& (Then->bReloading || State.bReloading || (Then->Ammo == State.Ammo && Then->Reserve == State.Reserve)))
	{
		ServerSlot = State.Slot;
		ServerMode = State.FireMode;
		return;
	}
	const bool bSameGun = Then && Then->Primary == State.Primary && Then->Primary2 == State.Primary2 && Then->Slot == State.Slot;
	// The rounds alone differ: the difference is put right, the shots fired since stay fired.
	const int32 Fired = bSameGun ? FMath::Max(0, Then->Ammo - Loadout->Current().Ammo) : 0;
	const int32 N = static_cast<int32>(Loadout->Weapons.size());
	if (State.Primary >= 0 && State.Primary < N)
	{
		Loadout->Primary = State.Primary;
	}
	Loadout->Primary2 = State.Primary2 >= 0 && State.Primary2 < N ? State.Primary2 : -1;
	// (A state sent before the owner's own change reached the server does not undo it.)
	const bool bSettled = GetWorld()->GetTimeSeconds() - ChangedAt > 0.6;
	if (State.Slot != ServerSlot || bSettled)
	{
		Loadout->Slot = State.Slot;
	}
	if (State.FireMode != ServerMode || bSettled)
	{
		Loadout->Current().Mode = State.FireMode;
	}
	ServerSlot = State.Slot;
	ServerMode = State.FireMode;
	Loadout->SmokeCount = State.Smokes;
	Loadout->FlashCount = State.Flashes;
	Wow::WeaponSim& W = Loadout->Current();
	// Only when the copy has drifted (a dropped frame, a refused shot): otherwise the prediction,
	// a moment ahead of the server, is left alone.
	if (!W.IsReloading() && !State.bReloading && (W.Ammo != State.Ammo || W.Reserve != State.Reserve))
	{
		W.Ammo = FMath::Max(0, State.Ammo - Fired);
		W.Reserve = State.Reserve;
	}
	HeldAt.Reset();
	Loadout->GrenadeCount = State.Grenades;
	Loadout->Bandages = State.Bandages;
	Loadout->Kits = State.Kits;
	Loadout->Syringes = State.Syringes;
	Loadout->Pills = State.Pills;
	Loadout->Boost = State.Boost;
	Loadout->Backpack = State.Backpack;
}

void UWowWeaponComponent::PublishState()
{
	if (!Loadout || !GetOwner()->HasAuthority())
	{
		return;
	}
	const FWowWeaponState Was = State;
	State = Holding();
	State.Seq = Was.Seq;
	if (!FWowWeaponState::StaticStruct()->CompareScriptStruct(&State, &Was, PPF_None))
	{
		State.Seq = LastSeq;
	}
}

FWowWeaponState UWowWeaponComponent::Holding() const
{
	FWowWeaponState Out;  // (what the loadout holds now)
	const Wow::WeaponSim& W = Loadout->Current();
	const int32 Held = Loadout->HeldIndex();
	Out.WeaponId = RowNames.IsValidIndex(Held) ? RowNames[Held] : NAME_None;
	Out.Slot = Loadout->Slot;
	Out.Ammo = W.Ammo;
	Out.Reserve = W.Reserve;
	Out.bReloading = W.IsReloading();
	Out.bEquipping = Loadout->IsEquipping();
	Out.Grenades = Loadout->GrenadeCount;
	Out.Bandages = Loadout->Bandages;
	Out.Kits = Loadout->Kits;
	Out.Primary = Loadout->Primary;
	Out.Primary2 = Loadout->Primary2;
	Out.Smokes = Loadout->SmokeCount;
	Out.Flashes = Loadout->FlashCount;
	Out.Syringes = Loadout->Syringes;
	Out.Pills = Loadout->Pills;
	Out.Boost = static_cast<float>(Loadout->Boost);
	Out.Backpack = Loadout->Backpack;
	Out.bAway = Loadout->bAway;
	Out.FireMode = W.Mode;
	return Out;
}
