#include "Combat/WowWeaponComponent.h"

#include "AI/WowBotController.h"
#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"
#include "Combat/WowLootSubsystem.h"
#include "Combat/WowThrowable.h"
#include "Core/WowConvert.h"
#include "Data/WowWeaponRow.h"
#include "Engine/DataTable.h"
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

UWowWeaponComponent::UWowWeaponComponent()
{
	PrimaryComponentTick.bCanEverTick = false;
	SetIsReplicatedByDefault(true);
}

void UWowWeaponComponent::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(UWowWeaponComponent, State);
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
	PublishState();
}

float UWowWeaponComponent::AdsMoveFactor() const
{
	return Loadout ? static_cast<float>(Loadout->Current().Data.AdsMoveFactor) : 1.f;
}

float UWowWeaponComponent::AdsAmount() const
{
	return Loadout ? static_cast<float>(Loadout->Current().Ads) : 0.f;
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

void UWowWeaponComponent::StepInput(const FWowInputFrame& Frame, const Wow::Input& In, float DeltaSeconds, float SpeedMps, bool bGrounded, bool bSprinting)
{
	if (!Loadout)
	{
		return;
	}
	if (GetOwner()->HasAuthority())
	{
		StepAuthority(In, DeltaSeconds, SpeedMps, bGrounded, bSprinting);
		return;
	}
	// Prediction: the same rules with the same frame and seed, to show the shots at once.
	const AWowCharacter* S = Soldier();
	const double Run = S ? S->Rules().RunSpeed : 3.8;
	Loadout->AimFactor = S && S->GetVitals() ? S->GetVitals()->AimFactor() : 1.0;
	const Wow::LoadoutStepResult Out = Loadout->Step(In, DeltaSeconds, SpeedMps, bGrounded, bSprinting, Run, SeedFor(In.Seq));
	LocalShots += static_cast<uint32>(Out.Fired);
	HandlingSounds(Out);
	if (!Out.Shots.empty() && S)
	{
		const FVector Eye = S->EyeLocation();
		TArray<FVector> Ends;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowShotPredicted), true, S);
		const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
		const Wow::WeaponData& Held = Loadout->Current().Data;
		const Wow::Vec2 Wind = AWowGameState::WindIn(GetWorld(), S->Rules());
		for (const Wow::ShotDir& Shot : Out.Shots)
		{
			FVector Dir = WowConvert::DirToUnreal(Wow::Math::Direction(Shot.Yaw, Shot.Pitch));
			// As far as the static world lets it go (as the server's first trace): the shooter sees
			// his own holes and dust at once. Soldiers are the server's to say. The wind's drift as
			// the server reckons it (the same clock-made wind), from where the straight line meets
			// the world.
			const double Reach = Held.MaxRange * 100.0;
			FHitResult Wall;
			if (Held.DriftK > 0.0)
			{
				const double First = GetWorld()->LineTraceSingleByObjectType(Wall, Eye, Eye + Dir * Reach, Statics, Params) ? Wall.Distance : Reach;
				const FVector Drifted = WowConvert::DirToUnreal(Wow::Ballistics::Drifted(WowConvert::DirToRules(Dir), Wind, First / 100.0, Held.DriftK)).GetSafeNormal();
				Dir = Drifted.IsNearlyZero() ? Dir : Drifted;
			}
			FVector End = Eye + Dir * Reach;
			if (GetWorld()->LineTraceSingleByObjectType(Wall, Eye, End, Statics, Params))
			{
				End = Wall.ImpactPoint;
			}
			OnShot.Broadcast(Eye, End);
			Ends.Add(End);
		}
		SoundVolley(Eye, Ends, Loadout->Current().Data);
	}
	ServerInput(Frame);
}

void UWowWeaponComponent::Strike(double Yaw)
{
	AWowCharacter* S = Soldier();
	UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
	if (!S || !V)
	{
		return;
	}
	const Wow::Balance& B = S->Rules();
	if (!V->SpendStrike(B.FistStamina, B.FistFatigue))
	{
		Fists.Refused(B);
		return;
	}
	// Who is there: soldiers it may hurt, and the game animals.
	const Wow::Vec3 Feet = S->CurrentPose().Feet;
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
		return;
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
		}
	}
	else if (AWowAnimal* A = Cast<AWowAnimal>(Who[Hit]))
	{
		bKilled = A->Hurt(static_cast<float>(Damage), S->GetActorLocation());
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
}

uint32 UWowWeaponComponent::BusyButtons(uint32 Buttons, bool bBusy)
{
	constexpr uint32 Levels = Wow::Input::Secondary | Wow::Input::Weapon2;
	if (!bBusy)
	{
		HeldLevels = Buttons & Levels;
		return Buttons;
	}
	// Hands busy (the plane, deep water, asleep): no hand buttons, and the gun in the hands stays
	// the one it was (the weapon levels as they were, not a switch).
	return (Buttons & ~(Wow::Drop::HandButtons | Levels)) | HeldLevels;
}

void UWowWeaponComponent::ServerInput_Implementation(const FWowInputFrame& Frame)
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
	In.Buttons = BusyButtons(In.Buttons, S->HandsBusy());
	if (UWowVitalsComponent* V = S->GetVitals())
	{
		Loadout->HpNow = V->GetHealth();
		Loadout->AimFactor = V->AimFactor();
		V->SetWeaponsKg(Loadout->WeightKg());
		Loadout->bBleeding = V->GetSheet().BleedRate > 0.0;
		Loadout->bLimbHurt = V->GetSheet().bLegWound || V->GetSheet().bArmWound;
	}
	const Wow::LoadoutStepResult Out = Loadout->Step(In, DeltaSeconds, SpeedMps, bGrounded, bSprinting, S->Rules().RunSpeed, SeedFor(In.Seq));
	// A fist strike (the server's alone: no prediction needed for a hit at arm's length), only with
	// the hands free of the gun (not firing, aiming, reloading, healing or throwing).
	constexpr uint32 GunBusy = Wow::Input::Fire | Wow::Input::Aim | Wow::Input::Reload | Wow::Input::Heal | Wow::Input::Grenade;
	const bool bFree = Out.Fired == 0 && !In.Has(GunBusy) && !Loadout->Current().IsReloading();
	UWowVitalsComponent* Hands = S->GetVitals();
	const double Quick = Hands && Hands->HasSheet() ? Wow::Vitals::StrikeTimeFactor(Hands->GetSheet(), S->Rules()) : 1.0;
	if (Fists.Step(In.Has(Wow::Input::Melee) && bFree, DeltaSeconds, S->Rules(), Quick))
	{
		Strike(In.Yaw);
	}
	if (S->IsPlayerControlled() && S->IsLocallyControlled())
	{
		LocalShots += static_cast<uint32>(Out.Fired);  // the host's own view
		HandlingSounds(Out);
	}
	if (!Out.Shots.empty())
	{
		const FVector Eye = S->EyeLocation();
		// The game around hears it, and the town.
		AWowAnimal::HeardShot(GetWorld(), Eye);
		AWowTownsfolk::HeardShot(GetWorld(), Eye);
		TArray<FVector> Ends;
		int32 Bodies = 0;
		bool bHurt = false;
		bool bHead = false;
		bool bKilled = false;
		for (const Wow::ShotDir& Shot : Out.Shots)
		{
			const FVector Dir = WowConvert::DirToUnreal(Wow::Math::Direction(Shot.Yaw, Shot.Pitch));
			FShotResult R;
			Ends.Add(ResolveShot(Eye, Dir, In.ViewTick, Loadout->Current().Data, R));
			if (R.bBody && Ends.Num() <= 31)
			{
				Bodies |= 1 << (Ends.Num() - 1);
			}
			bHurt |= R.bHurt;
			bHead |= R.bHead;
			bKilled |= R.bKilled;
		}
		MulticastShots(Ends, Eye, IndexOf(FName(UTF8_TO_TCHAR(Loadout->Current().Data.Id.c_str()))), Bodies);
		// The shooter hears what the volley did, once (a shotgun's eight pellets: one marker).
		if (bHurt)
		{
			if (AWowPlayerController* PC = Cast<AWowPlayerController>(S->GetController()))
			{
				PC->ClientHitConfirm(bHead, bKilled);
			}
		}
		// Every bot in earshot hears it (the brain decides whether it is close enough to matter).
		for (TActorIterator<AWowBotController> It(GetWorld()); It; ++It)
		{
			if (It->GetPawn() != S)
			{
				It->HearShot(Eye);
			}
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
			if (UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>())
			{
				Loot->PickUp(S, true);
			}
		}
	}
	bUseHeld = bUse;
	PublishState();
}

double UWowWeaponComponent::FirstContact(const FVector& From, const FVector& Dir, double ViewTick, const Wow::WeaponData& Data) const
{
	UWorld* World = GetWorld();
	const AWowCharacter* Shooter = Soldier();
	const double Range = Data.MaxRange * 100.0;
	FHitResult WorldHit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowShotProbe), true, Shooter);
	double Limit = Range;
	if (World->LineTraceSingleByObjectType(WorldHit, From, From + Dir * Range, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
	{
		Limit = WorldHit.Distance;
	}
	double Best = Limit / 100.0;
	const double Now = World->GetTimeSeconds() * AWowCharacter::PoseRate;
	const double At = FMath::Clamp(ViewTick, Now - MaxRewind * AWowCharacter::PoseRate, Now);
	const Wow::Vec3 O = WowConvert::ToRules(From);
	const Wow::Vec3 D = WowConvert::DirToRules(Dir);
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		Wow::Pose P;
		if (*It == Shooter || !It->IsAlive() || It->DropPhase() == Wow::Drop::Phase::Plane || !It->History().Sample(At, P) || !P.bAlive)
		{
			continue;
		}
		const Wow::Hit H = Wow::Hitscan::HitPose(O, D, P.Feet, P.Stance, P.Yaw, P.Lean, Best);
		if (H.bHit && H.Dist < Best)
		{
			Best = H.Dist;
		}
	}
	for (TActorIterator<AWowAnimal> It(World); It; ++It)
	{
		Wow::Vec3 Feet;
		double Yaw = 0.0;
		const Wow::Hunt::AnimalDef* Def = It->Def();
		if (Def && It->SampleAt(At, Feet, Yaw))
		{
			const Wow::Hit H = Wow::Hunt::HitAnimal(O, D, Feet, Yaw, *Def, Best);
			if (H.bHit && H.Dist < Best)
			{
				Best = H.Dist;
			}
		}
	}
	return Best;
}

FVector UWowWeaponComponent::ResolveShot(const FVector& From, const FVector& Aimed, double ViewTick, const Wow::WeaponData& Data, FShotResult& Result)
{
	UWorld* World = GetWorld();
	AWowCharacter* Shooter = Soldier();
	const double Range = Data.MaxRange * 100.0;
	// The wind carries the bullet sideways, more the farther it goes (Wow::Ballistics): the straight
	// test is aimed again so it meets what the drifting bullet would where the straight one first met
	// something. Close in, a hair; at 300 m in a gale, most of a metre.
	FVector Dir = Aimed;
	if (Data.DriftK > 0.0 && Shooter)
	{
		const Wow::Vec2 Wind = AWowGameState::WindIn(World, Shooter->Rules());
		const double First = FirstContact(From, Aimed, ViewTick, Data);
		Dir = WowConvert::DirToUnreal(Wow::Ballistics::Drifted(WowConvert::DirToRules(Aimed), Wind, First, Data.DriftK)).GetSafeNormal();
		if (Dir.IsNearlyZero())
		{
			Dir = Aimed;
		}
	}
	// The static world first: how far the bullet can go.
	FHitResult WorldHit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowShot), true, Shooter);
	FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	double Limit = Range;
	if (World->LineTraceSingleByObjectType(WorldHit, From, From + Dir * Range, Statics, Params))
	{
		Limit = WorldHit.Distance;
	}
	// Then the soldiers, where the shooter saw them (their pose log at the frame's view tick,
	// never further back than MaxRewind).
	const double Now = World->GetTimeSeconds() * AWowCharacter::PoseRate;
	const double At = FMath::Clamp(ViewTick, Now - MaxRewind * AWowCharacter::PoseRate, Now);
	const Wow::Vec3 O = WowConvert::ToRules(From);
	const Wow::Vec3 D = WowConvert::DirToRules(Dir);
	AWowCharacter* Victim = nullptr;
	Wow::Hit Best;
	Wow::Pose BestPose;
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		AWowCharacter* Other = *It;
		// Riders aboard the plane are not in the world yet (unseen, unhittable).
		if (Other == Shooter || !Other->IsAlive() || Other->DropPhase() == Wow::Drop::Phase::Plane)
		{
			continue;
		}
		Wow::Pose P;
		if (!Other->History().Sample(At, P) || !P.bAlive)
		{
			continue;
		}
		const Wow::Hit H = Wow::Hitscan::HitPose(O, D, P.Feet, P.Stance, P.Yaw, P.Lean, Limit / 100.0);
		if (H.bHit && (!Best.bHit || H.Dist < Best.Dist))
		{
			Best = H;
			BestPose = P;
			Victim = Other;
		}
	}
	// The game animals too, where the shooter saw them; the nearest of all is struck.
	AWowAnimal* Prey = nullptr;
	Wow::Hit PreyHit;
	for (TActorIterator<AWowAnimal> It(World); It; ++It)
	{
		AWowAnimal* A = *It;
		Wow::Vec3 Feet;
		double Yaw = 0.0;
		const Wow::Hunt::AnimalDef* Def = A->Def();
		if (!Def || !A->SampleAt(At, Feet, Yaw))
		{
			continue;
		}
		const Wow::Hit H = Wow::Hunt::HitAnimal(O, D, Feet, Yaw, *Def, Limit / 100.0);
		if (H.bHit && (!PreyHit.bHit || H.Dist < PreyHit.Dist))
		{
			PreyHit = H;
			Prey = A;
		}
	}
	if (Prey && (!Victim || PreyHit.Dist < Best.Dist))
	{
		Result.bBody = true;
		Result.bHurt = true;
		Result.bHead = PreyHit.bHead;
		Result.bKilled = Prey->Hurt(static_cast<float>(Data.DamageAt(PreyHit.Dist, PreyHit.bHead)), From);
		// Game trains the eye (in any mode).
		if (UWowVitalsComponent* Mine = Shooter->GetVitals())
		{
			Mine->TrainAimedHit();
		}
		return From + Dir * (PreyHit.Dist * 100.0);
	}
	if (!Victim)
	{
		return From + Dir * Limit;
	}
	Result.bBody = true;
	AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
	if (!Mode || Mode->CanDamage(Shooter->GetController(), Victim->GetController()))
	{
		if (UWowVitalsComponent* V = Victim->GetVitals())
		{
			// Asked before the shot lands (a killing shot trains too).
			const bool bTrains = Mode && Mode->IsTrainingTarget(Shooter->GetController(), Victim);
			// Where on the body (Wow::Wounds): a limb takes less; a hard hit bleeds or hurts the limb.
			const Wow::Wounds::Zone Zone = Wow::Wounds::ZoneOf(O + D * Best.Dist, BestPose.Feet, BestPose.Stance, BestPose.Yaw, BestPose.Lean, Best.bHead);
			const double Damage = Data.DamageAt(Best.Dist, Best.bHead) * Wow::Wounds::DamageFactor(Zone, Victim->Rules());
			Result.bHurt = true;
			Result.bHead = Best.bHead;
			// The vest covers the torso, the helmet the head; a limb is bare.
			const bool bArmoured = Zone == Wow::Wounds::Zone::Torso || Zone == Wow::Wounds::Zone::Head;
			const FName With(UTF8_TO_TCHAR(Data.Id.c_str()));
			Result.bKilled = V->ApplyDamage(static_cast<float>(Damage), Best.bHead, true, Shooter->GetController(), With, bArmoured);
			if (!Result.bKilled)
			{
				V->Wound(Zone, V->LastThrough(), Shooter->GetController(), With);
			}
			UWowVitalsComponent* Mine = Shooter->GetVitals();
			if (bTrains && Mine)
			{
				Mine->TrainAimedHit();
			}
		}
	}
	return From + Dir * (Best.Dist * 100.0);
}

void UWowWeaponComponent::MulticastShots_Implementation(const TArray<FVector>& Ends, FVector From, int32 Weapon, int32 Bodies)
{
	// The shooter's own machine already drew its predicted shots.
	const AWowCharacter* S = Soldier();
	if (S && S->IsLocallyControlled() && !GetOwner()->HasAuthority())
	{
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
		Fx->Volley(Soldier(), From, Ends, Bodies);
	}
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
	const int32 N = static_cast<int32>(Loadout->Weapons.size());
	if (State.Primary >= 0 && State.Primary < N)
	{
		Loadout->Primary = State.Primary;
	}
	Loadout->Primary2 = State.Primary2 >= 0 && State.Primary2 < N ? State.Primary2 : -1;
	Loadout->Slot = State.Slot;
	Loadout->SmokeCount = State.Smokes;
	Loadout->FlashCount = State.Flashes;
	Wow::WeaponSim& W = Loadout->Current();
	// Only when the copy has drifted (a dropped frame, a refused shot): otherwise the prediction,
	// a moment ahead of the server, is left alone.
	if (!W.IsReloading() && !State.bReloading && (W.Ammo != State.Ammo || W.Reserve != State.Reserve))
	{
		W.Ammo = State.Ammo;
		W.Reserve = State.Reserve;
	}
	Loadout->GrenadeCount = State.Grenades;
	Loadout->Bandages = State.Bandages;
	Loadout->Kits = State.Kits;
}

void UWowWeaponComponent::PublishState()
{
	if (!Loadout || !GetOwner()->HasAuthority())
	{
		return;
	}
	const Wow::WeaponSim& W = Loadout->Current();
	const int32 Held = Loadout->HeldIndex();
	State.WeaponId = RowNames.IsValidIndex(Held) ? RowNames[Held] : NAME_None;
	State.Slot = Loadout->Slot;
	State.Ammo = W.Ammo;
	State.Reserve = W.Reserve;
	State.bReloading = W.IsReloading();
	State.bEquipping = Loadout->IsEquipping();
	State.Grenades = Loadout->GrenadeCount;
	State.Bandages = Loadout->Bandages;
	State.Kits = Loadout->Kits;
	State.Primary = Loadout->Primary;
	State.Primary2 = Loadout->Primary2;
	State.Smokes = Loadout->SmokeCount;
	State.Flashes = Loadout->FlashCount;
}
