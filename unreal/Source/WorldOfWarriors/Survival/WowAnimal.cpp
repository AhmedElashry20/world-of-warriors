#include "Survival/WowAnimal.h"

#include "Game/WowGameMode.h"

#include "Components/CapsuleComponent.h"
#include "Core/WowConvert.h"
#include "Data/WowAnimalRow.h"
#include "Engine/DataTable.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Survival/WowInteractable.h"
#include "TimerManager.h"

#include <cmath>

// ---- An animal ---------------------------------------------------------------------------------

AWowAnimal::AWowAnimal()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	SetReplicateMovement(true);
	AutoPossessAI = EAutoPossessAI::Disabled;  // no controller: the rules are its mind
	GetCapsuleComponent()->InitCapsuleSize(35.f, 55.f);
	if (UCharacterMovementComponent* Move = GetCharacterMovement())
	{
		Move->bRunPhysicsWithNoController = true;
		Move->bOrientRotationToMovement = false;
		Move->MaxWalkSpeed = 120.f;
		Move->MaxAcceleration = 2400.f;
		Move->BrakingDecelerationWalking = 1200.f;
	}
	bUseControllerRotationYaw = false;
}

void AWowAnimal::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowAnimal, bDead);
	DOREPLIFETIME(AWowAnimal, TopSpeed);
}

void AWowAnimal::BeginPlay()
{
	Super::BeginPlay();
	OnRep_TopSpeed();
}

void AWowAnimal::OnRep_TopSpeed()
{
	if (!HasAuthority())
	{
		if (UCharacterMovementComponent* Move = GetCharacterMovement())
		{
			Move->MaxWalkSpeed = TopSpeed;
		}
	}
}

void AWowAnimal::OnRep_Dead()
{
	if (bDead)
	{
		SetActorHiddenInGame(true);
		SetActorEnableCollision(false);
	}
}

void AWowAnimal::Setup(const Wow::Hunt::AnimalDef& Def, uint64 Seed, AWowAnimalSpawner* From)
{
	Spawner = From;
	Mind.Emplace(Def, Feet(), Seed);
	Poses.SetNum(PoseCount);
	TopSpeed = static_cast<float>(Def.RunSpeed * 100.0);
}

Wow::Vec3 AWowAnimal::Feet() const
{
	const float Half = GetCapsuleComponent() ? GetCapsuleComponent()->GetScaledCapsuleHalfHeight() : 55.f;
	return WowConvert::ToRules(GetActorLocation() - FVector(0.0, 0.0, Half));
}

void AWowAnimal::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!HasAuthority() || !IsAlive())
	{
		return;
	}
	const Wow::Vec3 Here = Feet();
	// Its mind, ten times a second: the soldiers about (where they stand and how), a shot heard.
	ThinkLeft -= DeltaSeconds;
	if (ThinkLeft <= 0.0)
	{
		ThinkLeft = FMath::Max(ThinkLeft + ThinkEvery, 0.0);  // (after a stall: no burst of thinks)
		const double Sense = Mind->Def().SenseRange;
		std::vector<Wow::Hunt::Threat> Threats;
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			const AWowCharacter* S = *It;
			if (!S->IsAlive() || S->DropPhase() == Wow::Drop::Phase::Plane)
			{
				continue;
			}
			const Wow::Vec3 At = WowConvert::ToRules(S->GetActorLocation());
			if (std::hypot(At.X - Here.X, At.Z - Here.Z) <= Sense)
			{
				Threats.push_back({At, S->Stance()});
			}
		}
		Last = Mind->Step(ThinkEvery, Here, Threats, bShot, ShotFrom);
		bShot = false;
	}
	// The move: along the rules' velocity at its speed; it faces the way the rules say.
	if (UCharacterMovementComponent* Move = GetCharacterMovement())
	{
		const double Speed = Last.Velocity.Length();
		Move->MaxWalkSpeed = static_cast<float>(FMath::Max(1.0, Speed * 100.0));
		if (Last.bMoving && Speed > 0.0)
		{
			AddMovementInput(WowConvert::DirToUnreal(Last.Velocity * (1.0 / Speed)), 1.f);
		}
	}
	SetActorRotation(FRotator(0.0, WowConvert::YawToUnreal(Last.Yaw), 0.0));
	// Its pose log, one entry per server tick (shots are tested where the shooter saw it).
	const int32 TickNow = static_cast<int32>(GetWorld()->GetTimeSeconds() * AWowCharacter::PoseRate);
	if (TickNow != LastTick && Poses.Num() == PoseCount)
	{
		LastTick = TickNow;
		Poses[PoseNext] = FPose{static_cast<double>(TickNow), Feet(), Last.Yaw};
		PoseNext = (PoseNext + 1) % PoseCount;
	}
}

bool AWowAnimal::SampleAt(double Tick, Wow::Vec3& OutFeet, double& OutYaw) const
{
	if (!IsAlive())
	{
		return false;
	}
	// The newest entry at or before `Tick`, and the one after it (interpolated between).
	const FPose* Before = nullptr;
	const FPose* After = nullptr;
	for (const FPose& P : Poses)
	{
		if (P.Tick <= 0.0)
		{
			continue;
		}
		if (P.Tick <= Tick && (!Before || P.Tick > Before->Tick))
		{
			Before = &P;
		}
		if (P.Tick > Tick && (!After || P.Tick < After->Tick))
		{
			After = &P;
		}
	}
	if (!Before && !After)
	{
		// Not logged yet (just spawned): where it is.
		OutFeet = Feet();
		OutYaw = Last.Yaw;
		return true;
	}
	if (!Before || !After)
	{
		const FPose* P = Before ? Before : After;
		OutFeet = P->Feet;
		OutYaw = P->Yaw;
		return true;
	}
	const double T = (Tick - Before->Tick) / FMath::Max(1e-6, After->Tick - Before->Tick);
	OutFeet = Before->Feet + (After->Feet - Before->Feet) * T;
	OutYaw = Wow::Math::LerpAngle(Before->Yaw, After->Yaw, T);
	return true;
}

bool AWowAnimal::Hurt(float Damage, const FVector& From, AController* By)
{
	if (!HasAuthority() || !IsAlive())
	{
		return false;
	}
	if (!Mind->Hurt(Damage, Feet(), WowConvert::ToRules(From)))
	{
		return false;
	}
	const FName Killed = Def() ? FName(UTF8_TO_TCHAR(Def()->Id.c_str())) : NAME_None;
	Die();
	if (AWowGameMode* Mode = GetWorld() ? GetWorld()->GetAuthGameMode<AWowGameMode>() : nullptr)
	{
		Mode->OnAnimalKilled(By, Killed);
	}
	return true;
}

void AWowAnimal::HeardShot(UWorld* World, const FVector& From)
{
	if (!World)
	{
		return;
	}
	const Wow::Vec3 At = WowConvert::ToRules(From);
	for (TActorIterator<AWowAnimal> It(World); It; ++It)
	{
		AWowAnimal* A = *It;
		const Wow::Hunt::AnimalDef* D = A->Def();
		if (A->IsAlive() && D && FVector::Dist2D(A->GetActorLocation(), From) <= D->HearShot * 100.0)
		{
			A->bShot = true;
			A->ShotFrom = At;
		}
	}
}

void AWowAnimal::Die()
{
	bDead = true;
	OnRep_Dead();
	GetCharacterMovement()->StopMovementImmediately();
	// What is left: a carcass where it fell (butchered once), and this body goes.
	if (UWorld* World = GetWorld())
	{
		FActorSpawnParameters Params;
		Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
		if (!CarcassClass)
		{
			UE_LOG(LogTemp, Warning, TEXT("Animal %s: no CarcassClass set; the carcass has no look"), *GetName());
		}
		const TSubclassOf<AWowCarcass> Class = CarcassClass ? CarcassClass : TSubclassOf<AWowCarcass>(AWowCarcass::StaticClass());
		const FVector At = WowConvert::ToUnreal(Feet());
		if (AWowCarcass* Left = World->SpawnActor<AWowCarcass>(Class, At, GetActorRotation(), Params))
		{
			Left->Setup(Mind->Def());
		}
	}
	if (AWowAnimalSpawner* From = Spawner.Get())
	{
		From->Died();
	}
	SetLifeSpan(0.2f);
}

// ---- A spawner ---------------------------------------------------------------------------------

AWowAnimalSpawner::AWowAnimalSpawner()
{
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

bool AWowAnimalSpawner::Find(Wow::Hunt::AnimalDef& Out) const
{
	const FWowAnimalRow* Row = Animals && !Kind.IsNone() ? Animals->FindRow<FWowAnimalRow>(Kind, TEXT("WowAnimals"), false) : nullptr;
	if (!Row)
	{
		return false;
	}
	Out = Row->ToRules(Kind);
	return Wow::Hunt::Valid(Out);
}

void AWowAnimalSpawner::BeginPlay()
{
	Super::BeginPlay();
	if (!HasAuthority())
	{
		return;
	}
	for (int32 I = 0; I < Count; ++I)
	{
		SpawnOne();
	}
}

void AWowAnimalSpawner::SpawnOne()
{
	Wow::Hunt::AnimalDef Def;
	UWorld* World = GetWorld();
	if (!World || !Find(Def))
	{
		UE_LOG(LogTemp, Warning, TEXT("AnimalSpawner %s: no valid kind '%s'"), *GetName(), *Kind.ToString());
		return;
	}
	// Somewhere within Radius, on the ground under it.
	const uint64 Seed = Wow::Math::Mix(Wow::Math::HashString(TCHAR_TO_UTF8(*GetName())) + static_cast<uint64>(Spawned++));
	const double Angle = static_cast<double>(Seed % 3600) / 3600.0 * 2.0 * Wow::Math::Pi;
	const double Dist = static_cast<double>((Seed >> 16) % 1000) / 1000.0 * Radius;
	const FVector Top = GetActorLocation() + FVector(FMath::Cos(Angle) * Dist, FMath::Sin(Angle) * Dist, 500.0);
	FHitResult Ground;
	FVector At = GetActorLocation();
	if (World->LineTraceSingleByObjectType(Ground, Top, Top - FVector(0.0, 0.0, 3000.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
	{
		At = Ground.ImpactPoint + FVector(0.0, 0.0, 60.0);
	}
	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AdjustIfPossibleButAlwaysSpawn;
	if (!AnimalClass)
	{
		// (The C++ class has no look: an invisible animal that can be shot.)
		UE_LOG(LogTemp, Warning, TEXT("AnimalSpawner %s: no AnimalClass set; nothing spawned"), *GetName());
		return;
	}
	if (AWowAnimal* A = World->SpawnActor<AWowAnimal>(AnimalClass, At, FRotator::ZeroRotator, Params))
	{
		A->Setup(Def, Seed, this);
	}
}

void AWowAnimalSpawner::Died()
{
	Wow::Hunt::AnimalDef Def;
	if (!Find(Def))
	{
		return;
	}
	FTimerHandle Again;
	GetWorldTimerManager().SetTimer(Again, this, &AWowAnimalSpawner::SpawnOne, static_cast<float>(Def.RespawnSeconds), false);
}
