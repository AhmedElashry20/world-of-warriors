#include "World/WowSupplyDrop.h"

#include "Combat/WowLootSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/CollisionProfile.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "NavigationSystem.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Rules/WowMatch.h"
#include "World/WowPlayArea.h"

// (Named: the module's files are compiled several in one.)
namespace WowSupplyLook
{
	const TCHAR* CratePath = TEXT("/Game/Modes/SM_SupplyCrate.SM_SupplyCrate");
	const TCHAR* CanopyPath = TEXT("/Game/Modes/SM_Canopy.SM_Canopy");
	const TCHAR* FallenPath = TEXT("/Game/Modes/SM_CanopyDown.SM_CanopyDown");
	const TCHAR* RoomPath = TEXT("/Game/Modes/SM_Room.SM_Room");
	const TCHAR* PlumePath = TEXT("/Game/Modes/Materials/M_ModePlume.M_ModePlume");
	constexpr double Lid = 102.0;         // cm: the crate's height, where its parachute hangs from
	constexpr double Swing = 7.0;         // degrees it swings at the most, and in how many seconds
	constexpr double Beat = 5.2;
	constexpr double Collapse = 2.6;      // seconds its cloth takes to come down after it
	constexpr double SmokeRoom = 140.0;   // m: the box round the eye the smoke is painted on
	constexpr double SmokeSeen = 60000.0; // cm it is drawn from

	UStaticMeshComponent* Part(AActor* Of, UStaticMesh* Mesh)
	{
		UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(Of);
		C->SetStaticMesh(Mesh);
		C->SetMobility(EComponentMobility::Movable);
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C->SetCanEverAffectNavigation(false);
		C->SetupAttachment(Of->GetRootComponent());
		C->RegisterComponent();
		return C;
	}

	bool Blocked(const UWorld* World, const FVector& A, const FVector& B, FHitResult* Hit = nullptr)
	{
		const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowSupply), false);
		FHitResult Own;
		return World->LineTraceSingleByObjectType(Hit ? *Hit : Own, A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
	}
}

AWowSupplyDrop::AWowSupplyDrop()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	bAlwaysRelevant = true;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Place"));
	Crate = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Crate"));
	Crate->SetupAttachment(RootComponent);
	Crate->SetMobility(EComponentMobility::Movable);
	Crate->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Crate->SetCanEverAffectNavigation(false);
}

void AWowSupplyDrop::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowSupplyDrop, Mark);
	DOREPLIFETIME(AWowSupplyDrop, Blow);
	DOREPLIFETIME(AWowSupplyDrop, From);
	DOREPLIFETIME(AWowSupplyDrop, bLetGo);
}

double AWowSupplyDrop::Since() const
{
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	return GS ? GS->GetServerWorldTimeSeconds() - From : 0.0;
}

void AWowSupplyDrop::Begin(const FVector& Ground, const FVector2D& Wind, double Ago)
{
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	Mark = Ground;
	Blow = Wind;
	From = (GS ? GS->GetServerWorldTimeSeconds() : 0.0) - Ago;
	bLetGo = true;
	SetActorLocation(Ground);
}

void AWowSupplyDrop::Dress()
{
	bDressed = true;
	// The same on every machine.
	Yaw = static_cast<float>(FMath::Frac(Mark.X * 0.0131 + Mark.Y * 0.0077) * 360.0);
	if (UStaticMesh* Box = LoadObject<UStaticMesh>(nullptr, WowSupplyLook::CratePath, nullptr, LOAD_NoWarn | LOAD_Quiet))
	{
		Crate->SetStaticMesh(Box);
	}
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	// Its cloth comes down on the longest free side of it.
	double Free = 0.0;
	for (int32 K = 0; K < 12; ++K)
	{
		const FVector Dir = FRotator(0.0, 30.0 * K, 0.0).Vector();
		FHitResult Hit;
		const double D = (WowSupplyLook::Blocked(GetWorld(), Mark + FVector(0.0, 0.0, 70.0), Mark + FVector(0.0, 0.0, 70.0) + Dir * 900.0, &Hit) ? Hit.Distance : 900.0)
			+ 200.0 * FVector2D::DotProduct(FVector2D(Dir), Blow.GetSafeNormal());
		if (D > Free)
		{
			Free = D;
			Lies = 30.f * K;
		}
	}
	UStaticMesh* Full = LoadObject<UStaticMesh>(nullptr, WowSupplyLook::CanopyPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	UStaticMesh* Down = LoadObject<UStaticMesh>(nullptr, WowSupplyLook::FallenPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	UStaticMesh* Room = LoadObject<UStaticMesh>(nullptr, WowSupplyLook::RoomPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	UMaterialInterface* Plume = LoadObject<UMaterialInterface>(nullptr, WowSupplyLook::PlumePath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (Full && Down)
	{
		Cloth = WowSupplyLook::Part(this, Full);
		Fallen = WowSupplyLook::Part(this, Down);
		Fallen->SetVisibility(false);
	}
	if (Room && Plume)
	{
		Smoke = WowSupplyLook::Part(this, Room);
		Smoke->SetCastShadow(false);
		Smoke->SetTranslucentSortPriority(-5);
		Smoke->SetWorldScale3D(FVector(WowSupplyLook::SmokeRoom));
		SmokeLook = Smoke->CreateDynamicMaterialInstance(0, Plume);
		Smoke->SetVisibility(false);
	}
}

void AWowSupplyDrop::Draw(double T)
{
	const double Left = Wow::Supply::Down() - T;
	const double Past = -Left;
	// It swings under its cloth, less and less as the ground nears; it stands where it lands.
	const double Hang = Left > 0.0 ? FMath::Clamp(Left / 6.0, 0.25, 1.0) : 0.0;
	const double Phase = Wow::Math::Tau * T / WowSupplyLook::Beat;
	const FRotator Lean(WowSupplyLook::Swing * Hang * FMath::Sin(Phase), Yaw + (Left > 0.0 ? 18.0 * FMath::Sin(T * 0.21) * FMath::Min(1.0, Left / 6.0) : 0.0), WowSupplyLook::Swing * 0.7 * Hang * FMath::Cos(Phase * 0.83 + 0.6));
	const FVector Foot = WowConvert::ToUnreal(Wow::Supply::At(WowConvert::ToRules(Mark), WowConvert::GroundToRules(FVector(Blow * 100.0, 0.0)), Left));
	// (The cloth stays over its place; what hangs from it goes to and fro.)
	const FVector Top = Foot + FVector(0.0, 0.0, 980.0);
	const FVector At = Left > 0.0 ? Top - Lean.RotateVector(FVector(0.0, 0.0, 980.0)) : Mark;
	Crate->SetWorldLocationAndRotation(At, Lean);
	if (Cloth)
	{
		const double Fell = FMath::Clamp(Past / WowSupplyLook::Collapse, 0.0, 1.0);
		const FVector Side = FRotator(0.0, Lies, 0.0).Vector();
		Cloth->SetVisibility(Fell < 1.0);
		Fallen->SetVisibility(Fell > 0.72);
		if (Left > 0.0)
		{
			// It breathes: a loaded canopy never hangs still.
			const double Breath = 1.0 + 0.025 * FMath::Sin(T * 2.7) + 0.012 * FMath::Sin(T * 6.1);
			Cloth->SetWorldLocationAndRotation(At + Lean.RotateVector(FVector(0.0, 0.0, WowSupplyLook::Lid)), FRotator(Lean.Pitch * 0.5, Yaw, Lean.Roll * 0.5));
			Cloth->SetWorldScale3D(FVector(Breath, Breath, 2.0 - Breath));
		}
		else
		{
			// The load off it, the air goes out: it sinks past the crate to one side and spills.
			const double Sinks = Fell * Fell * (3.0 - 2.0 * Fell);
			Cloth->SetWorldLocationAndRotation(Mark + Side * (430.0 * Sinks) + FVector(0.0, 0.0, FMath::Lerp(WowSupplyLook::Lid, 10.0, Sinks)), FRotator(-24.0 * FMath::Sin(Sinks * PI), Lies, 0.0));
			Cloth->SetWorldScale3D(FVector(FMath::Lerp(1.0, 0.72, Sinks), FMath::Lerp(1.0, 0.62, Sinks), FMath::Lerp(1.0, 0.045, Sinks)));
			Fallen->SetWorldLocationAndRotation(Mark, FRotator(0.0, Lies, 0.0));
			Fallen->SetWorldScale3D(FVector(1.0, 1.0, FMath::Lerp(1.7, 1.0, FMath::Clamp((Past - WowSupplyLook::Collapse * 0.72) / 1.5, 0.0, 1.0))));
		}
	}
	if (Smoke)
	{
		// A little already on its way down, all of it once it stands.
		const double Thick = FMath::Max(Wow::Supply::Smoke(Past), Left > 0.0 && T > 3.0 ? 0.55 : 0.0);
		const double Grown = Left > 0.0 ? 0.42 : FMath::Clamp(0.42 + 0.58 * Past / Wow::Supply::SmokeGrows, 0.0, 1.0);
		// (Painted on a box round the eye: it leans far off with the wind.)
		const APlayerController* PC = GetWorld()->GetFirstPlayerController();
		FVector Eye = Mark;
		FRotator Facing;
		if (PC)
		{
			PC->GetPlayerViewPoint(Eye, Facing);
		}
		const bool bShown = Thick > 0.0 && SmokeLook && FVector::Dist2D(Eye, Mark) < WowSupplyLook::SmokeSeen;
		Smoke->SetVisibility(bShown);
		if (bShown)
		{
			const FVector Can = Crate->GetComponentTransform().TransformPosition(FVector(-50.0, 30.0, 122.0));
			// (Falling, it trails: up past the cloth and away.)
			const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
			static const Wow::Balance Rules;
			const FVector2D Air = GS ? FVector2D(WowConvert::GroundToUnreal(GS->WindNow(Rules))) / 100.0 : Blow;
			Smoke->SetWorldLocationAndRotation(Eye, FRotator::ZeroRotator);
			SmokeLook->SetVectorParameterValue(TEXT("From"), FLinearColor(static_cast<float>(Can.X / 100.0), static_cast<float>(Can.Y / 100.0), static_cast<float>(Can.Z / 100.0)));
			const FVector2D Way = Air.GetClampedToMaxSize(5.0) * (Left > 0.0 ? 0.5 : 1.0);
			SmokeLook->SetVectorParameterValue(TEXT("Blow"), FLinearColor(static_cast<float>(Way.X), static_cast<float>(Way.Y), 0.f));
			SmokeLook->SetScalarParameterValue(TEXT("Clock"), static_cast<float>(T * (Left > 0.0 ? 1.9 : 1.0)));
			SmokeLook->SetScalarParameterValue(TEXT("Grown"), static_cast<float>(Grown));
			SmokeLook->SetScalarParameterValue(TEXT("Amount"), static_cast<float>(Thick));
		}
	}
}

void AWowSupplyDrop::Open()
{
	bOpened = true;
	UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>();
	const UWowWeaponComponent* W = nullptr;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It && !W; ++It)
	{
		W = It->GetWeapon() && It->GetWeapon()->GetLoadout() ? It->GetWeapon() : nullptr;
	}
	if (!Loot || !W)
	{
		return;
	}
	std::vector<Wow::WeaponData> Catalog;
	std::vector<int> Long;
	for (const Wow::WeaponSim& Sim : W->GetLoadout()->Weapons)
	{
		if (Sim.Data.Category != "pistol")
		{
			Long.push_back(static_cast<int>(Catalog.size()));
		}
		Catalog.push_back(Sim.Data);
	}
	Wow::Math::Random R(static_cast<uint64>(FMath::Abs(Mark.X) + FMath::Abs(Mark.Y) * 3.0) + 11u);
	const std::vector<Wow::Loot::Item> In = Wow::Supply::Contents(R, Long, Catalog);
	for (size_t I = 0; I < In.size(); ++I)
	{
		FWowLootItem Item;
		Item.Kind = static_cast<int32>(In[I].What);
		Item.Weapon = W->GetRowNames().IsValidIndex(In[I].Index) ? W->GetRowNames()[In[I].Index] : NAME_None;
		Item.Ammo = In[I].Ammo;
		Item.Reserve = In[I].Reserve;
		Item.Condition = static_cast<float>(In[I].Condition);
		Item.Count = In[I].Count;
		Item.Level = In[I].Level;
		// Laid out round it, on the ground.
		const FVector Out = Mark + FRotator(0.0, Yaw + 360.0 * static_cast<double>(I) / static_cast<double>(In.size()), 0.0).Vector() * 135.0;
		FHitResult Floor;
		const bool bFloor = WowSupplyLook::Blocked(GetWorld(), Out + FVector(0.0, 0.0, 90.0), Out - FVector(0.0, 0.0, 200.0), &Floor);
		Loot->Spawn(Item, (bFloor ? FVector(Floor.ImpactPoint) : Out) + FVector(0.0, 0.0, 5.0));
	}
}

void AWowSupplyDrop::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!bLetGo)
	{
		return;
	}
	if (!bDressed)
	{
		Dress();
	}
	const double T = Since();
	const double Past = T - Wow::Supply::Down();
	if (!bDown && Past >= 0.0)
	{
		// From now on something to get behind.
		bDown = true;
		Crate->SetWorldLocationAndRotation(Mark, FRotator(0.0, Yaw, 0.0));
		Crate->SetCollisionProfileName(UCollisionProfile::BlockAll_ProfileName);
	}
	if (HasAuthority() && !bOpened && Past >= Wow::Supply::Opens)
	{
		Open();
	}
	if (GetNetMode() != NM_DedicatedServer)
	{
		Draw(T);
	}
	if (Past > Wow::Supply::SmokeFor + Wow::Supply::SmokeFades + 2.0)
	{
		// (It lies there now, and nothing of it changes any more.)
		SetActorTickEnabled(false);
	}
}

// ---- Who lets it go

bool UWowSupplySubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	const UWorld* World = Cast<UWorld>(Outer);
	return Super::ShouldCreateSubsystem(Outer) && World && World->IsGameWorld();
}

TStatId UWowSupplySubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowSupplySubsystem, STATGROUP_Tickables);
}

bool UWowSupplySubsystem::FindMark(const FVector2D& Middle, double Reach, FVector& Out) const
{
	const UWorld* World = GetWorld();
	const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
	const AWowPlayArea* Place = AWowPlayArea::In(World);
	const double Floor = Place ? Place->Landmark.Z : 0.0;
	for (int32 Try = 0; Try < 90; ++Try)
	{
		const FVector2D Want = Middle + FVector2D(FMath::RandPointInCircle(static_cast<float>(Reach)));
		// The street's points first, then anywhere.
		const FVector2D On = Place && Try < 45 ? Place->OnStreet(Want) : Want;
		if (FVector2D::Distance(On, Middle) > Reach)
		{
			continue;
		}
		FVector At(On, Floor);
		FNavLocation Ground;
		if (Nav)
		{
			if (!Nav->ProjectPointToNavigation(At, Ground, FVector(300.0, 300.0, 900.0)))
			{
				continue;
			}
			At = Ground.Location;
		}
		// Nothing over it, and room round it for a crate and those who come for it.
		bool bOpen = !WowSupplyLook::Blocked(World, At + FVector(0.0, 0.0, 60.0), At + FVector(0.0, 0.0, Wow::Supply::High * 100.0));
		for (int32 K = 0; K < 8 && bOpen; ++K)
		{
			const FVector Dir = FRotator(0.0, 45.0 * K, 0.0).Vector() * Wow::Supply::Clear * 100.0;
			bOpen = !WowSupplyLook::Blocked(World, At + FVector(0.0, 0.0, 60.0), At + Dir + FVector(0.0, 0.0, 60.0)) && !WowSupplyLook::Blocked(World, At + Dir + FVector(0.0, 0.0, 60.0), At + Dir + FVector(0.0, 0.0, 3000.0));
		}
		FHitResult Hit;
		if (bOpen && WowSupplyLook::Blocked(World, At + FVector(0.0, 0.0, 100.0), At - FVector(0.0, 0.0, 200.0), &Hit))
		{
			Out = Hit.ImpactPoint;
			return true;
		}
	}
	return false;
}

AWowSupplyDrop* UWowSupplySubsystem::LetGo(const FVector& Mark, double Ago)
{
	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AWowSupplyDrop* D = GetWorld()->SpawnActor<AWowSupplyDrop>(Mark, FRotator::ZeroRotator, Params);
	if (D)
	{
		static const Wow::Balance Rules;
		const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
		D->Begin(Mark, GS ? FVector2D(WowConvert::GroundToUnreal(GS->WindNow(Rules))) / 100.0 : FVector2D::ZeroVector, Ago);
		Dropped.Add(D);
	}
	return D;
}

void UWowSupplySubsystem::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	const AWowGameState* GS = Mode ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	if (!GS)
	{
		return;
	}
	if (GS->Round != Round)
	{
		// (What came down in the last round goes with it.)
		Round = GS->Round;
		Calls.Reset();
		for (const TWeakObjectPtr<AWowSupplyDrop>& D : Dropped)
		{
			if (AWowSupplyDrop* Old = D.Get())
			{
				Old->Destroy();
			}
		}
		Dropped.Reset();
	}
	if (GS->Phase != EWowMatchPhase::Playing || GS->ZoneRadius <= 0.f)
	{
		return;
	}
	const bool bCloses = GS->ZoneState == static_cast<int32>(Wow::ShrinkingZone::State::Shrinking);
	if (bCloses != bClosed)
	{
		bClosed = bCloses;
		if (bCloses)
		{
			Mode->Radio(-1, FName(TEXT("radio.storm_comes")), -1, GS->ZoneNextCentre);
		}
	}
	if (!Calls.Due(bCloses))
	{
		return;
	}
	FVector Mark;
	if (FindMark(FVector2D(GS->ZoneNextCentre), FMath::Max(static_cast<double>(GS->ZoneNextRadius) * Wow::Supply::Within, 1200.0), Mark))
	{
		LetGo(Mark);
		Mode->Radio(-1, FName(TEXT("radio.supply_drop")), -1, Mark);
	}
}
