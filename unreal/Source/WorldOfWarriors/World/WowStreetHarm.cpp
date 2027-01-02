#include "World/WowStreetHarm.h"

#include "Audio/WowAmbienceSubsystem.h"
#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Combat/WowThrowable.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/CollisionProfile.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxSubsystem.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Materials/MaterialInterface.h"
#include "Player/WowCharacter.h"
#include "Player/WowHands.h"
#include "Survival/WowVitalsComponent.h"

namespace
{
	const FName LooseShapes[] = {FName("loose_round"), FName("loose_long"), FName("loose_leaf"), FName("loose_loaf")};
	bool IsFlat(int32 Shape) { return Shape >= 2; }     // (a leaf, a loaf: they drop, and lie flat)
	constexpr int32 MostHeaps = 48;
	constexpr double RunsFor = 1.4;        // s a fallen sack runs out for
	constexpr int32 FiresLit = 3;          // so many burning cars at once throw their light round them
	constexpr double FireSeen = 16000.0;   // cm
	constexpr double SmokeSeen = 40000.0;
	constexpr double SpiltBurns = 26.0;    // seconds the fuel on the road takes to burn off
	constexpr double BurningSeen = 7000.0; // cm: a man's burning clothes
	// The clothes' own numbers in the soldier's material (Tools/scorched.py): how black, how hot.
	constexpr int32 BlackData = 6;
	constexpr int32 HotData = 7;
	constexpr double SameCar = 60.0;       // cm: a place told by the server is this car's
	constexpr double Sinks = 7.0;          // cm a burnt car stands lower: its tyres are gone
	constexpr double ChainAfter = 0.45;    // s until a car set off by another goes up itself
	const FVector Nowhere(0.0, 0.0, -200000.0);

	template <class T>
	T* Ours(const TCHAR* Folder, const TCHAR* Name)
	{
		return LoadObject<T>(nullptr, *FString::Printf(TEXT("/Game/Streets/%s/%s.%s"), Folder, Name, Name), nullptr, LOAD_NoWarn | LOAD_Quiet);
	}

	UWowStreetHarm* HarmOf(UWorld* World) { return World ? World->GetSubsystem<UWowStreetHarm>() : nullptr; }

	// For whoever makes or checks the pictures: the nearest car to the eye takes so many shots; a blast at the nearest stall.
	FAutoConsoleCommandWithWorldAndArgs ShootCar(TEXT("wow.ShootCar"), TEXT("The nearest parked car takes this many shots (10 without a number)"),
		FConsoleCommandWithWorldAndArgsDelegate::CreateLambda([](const TArray<FString>& Args, UWorld* World)
	{
#if !UE_BUILD_SHIPPING
		UWowStreetHarm* Harm = HarmOf(World);
		const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		FVector At;
		if (Harm && PC && PC->PlayerCameraManager && World->GetNetMode() != NM_Client && Harm->NearestCar(PC->PlayerCameraManager->GetCameraLocation() + PC->PlayerCameraManager->GetCameraRotation().Vector() * 800.0, At))
		{
			FHitResult Hit;
			Hit.ImpactPoint = Hit.Location = At;
			for (int32 I = Args.Num() ? FCString::Atoi(*Args[0]) : 10; I > 0; --I)
			{
				Harm->Shot(Hit, 1, nullptr);
			}
		}
#endif
	}));
	FAutoConsoleCommandWithWorld BlastStall(TEXT("wow.BlastStall"), TEXT("A grenade's blast before the nearest stall"),
		FConsoleCommandWithWorldDelegate::CreateLambda([](UWorld* World)
	{
#if !UE_BUILD_SHIPPING
		UWowStreetHarm* Harm = HarmOf(World);
		const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		FVector At;
		if (Harm && GS && PC && PC->PlayerCameraManager && World->GetNetMode() != NM_Client && Harm->NearestStall(PC->PlayerCameraManager->GetCameraLocation() + PC->PlayerCameraManager->GetCameraRotation().Vector() * 400.0, At))
		{
			// (On the ground, a long step before it on the eye's side.)
			const FVector Where = At + (PC->PlayerCameraManager->GetCameraLocation() - At).GetSafeNormal2D() * 150.0 + FVector(0.0, 0.0, 12.0);
			GS->MulticastBlast(Where);
			Harm->Spill(Where);
		}
#endif
	}));
	// The same before the nearest of the shops' goods (of the kind its shape's name begins with); or bullets at it.
	void AtGoods(const TArray<FString>& Args, UWorld* World, bool bBlast)
	{
#if !UE_BUILD_SHIPPING
		UWowStreetHarm* Harm = HarmOf(World);
		const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		FVector At;
		if (!Harm || !GS || !PC || !PC->PlayerCameraManager || World->GetNetMode() == NM_Client)
		{
			return;
		}
		const FVector Eye = PC->PlayerCameraManager->GetCameraLocation();
		if (!Harm->NearestGoods(Eye + PC->PlayerCameraManager->GetCameraRotation().Vector() * 300.0, Args.Num() ? Args[0] : FString(TEXT("sold_crate")), At))
		{
			return;
		}
		if (bBlast)
		{
			const FVector Where = At + (Eye - At).GetSafeNormal2D() * 130.0 + FVector(0.0, 0.0, 12.0);
			GS->MulticastBlast(Where);
			Harm->Spill(Where);
			return;
		}
		for (int32 I = Args.Num() > 1 ? FCString::Atoi(*Args[1]) : 1; I > 0; --I)
		{
			const FVector Aim = At + FVector(0.0, 0.0, 10.0) - Eye;
			Harm->Grazed(Eye, Eye + Aim * 1.3);
		}
#endif
	}
	FAutoConsoleCommandWithWorldAndArgs BlastGoods(TEXT("wow.BlastGoods"), TEXT("A grenade's blast before the nearest goods of a shop: [sold_crate]"),
		FConsoleCommandWithWorldAndArgsDelegate::CreateLambda([](const TArray<FString>& Args, UWorld* World) { AtGoods(Args, World, true); }));
	FAutoConsoleCommandWithWorldAndArgs ShootGoods(TEXT("wow.ShootGoods"), TEXT("Bullets at the nearest goods of a shop: [sold_crate] [how many]"),
		FConsoleCommandWithWorldAndArgsDelegate::CreateLambda([](const TArray<FString>& Args, UWorld* World) { AtGoods(Args, World, false); }));
}

TStatId UWowStreetHarm::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowStreetHarm, STATGROUP_Tickables);
}

void UWowStreetHarm::Deinitialize()
{
	Cars.Reset();
	Stalls.Reset();
	Fires.Reset();
	Alight.Reset();
	Pieces.Reset();
	Bodies.Reset();
	Heaps.Reset();
	Free.Reset();
	Due.Reset();
	Super::Deinitialize();
}

bool UWowStreetHarm::Seen() const
{
	return GetWorld()->GetNetMode() != NM_DedicatedServer;
}

bool UWowStreetHarm::Eye(FVector& Out) const
{
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	if (!PC || !PC->PlayerCameraManager)
	{
		return false;
	}
	Out = PC->PlayerCameraManager->GetCameraLocation();
	return true;
}

AActor* UWowStreetHarm::Holder()
{
	if (!Host)
	{
		FActorSpawnParameters How;
		How.ObjectFlags |= RF_Transient;
		How.Name = TEXT("WowStreetHarmHost");       // (the same on every machine, as its cars' names are)
		How.NameMode = FActorSpawnParameters::ESpawnActorNameMode::Requested;
		Host = GetWorld()->SpawnActor<AActor>(How);
		if (Host)
		{
			USceneComponent* Root = NewObject<USceneComponent>(Host, TEXT("Root"));
			Host->SetRootComponent(Root);
			Root->RegisterComponent();
		}
	}
	return Host;
}

// Every car and stall of the level, once: they stand where they stood when the level was made.
void UWowStreetHarm::Look()
{
	if (bLooked)
	{
		return;
	}
	bLooked = true;
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	Bare = Ours<UMaterialInterface>(TEXT("Materials"), TEXT("M_StreetBare"));
	Char = Ours<UMaterialInterface>(TEXT("Materials"), TEXT("M_StreetBurnt"));
	for (TActorIterator<AActor> It(GetWorld()); It; ++It)
	{
		TInlineComponentArray<UInstancedStaticMeshComponent*> Parts(*It);
		for (UInstancedStaticMeshComponent* C : Parts)
		{
			if (!C->GetStaticMesh())
			{
				continue;
			}
			const FString Name = C->GetStaticMesh()->GetName();
			const bool bFelt = C->GetCollisionEnabled() != ECollisionEnabled::NoCollision;
			const bool bCar = How->Cars.ContainsByPredicate([&Name](const FString& Begins) { return Name.StartsWith(Begins); });
			const int32 Goods = bCar ? INDEX_NONE : How->Goods.IndexOfByPredicate([&Name](const FWowGoods& G) { return Name.StartsWith(G.Shape); });
			// (The cars that pass by are only seen, and stop no bullet; so are the shops' goods, which are thrown about.)
			if (bCar ? !bFelt : Goods == INDEX_NONE || (!bFelt && !How->Goods[Goods].Goes()))
			{
				continue;
			}
			const FBox Box = C->GetStaticMesh()->GetBoundingBox();
			const FVector Far = Box.Min.GetAbs().ComponentMax(Box.Max.GetAbs());
			for (int32 I = 0; I < C->GetInstanceCount(); ++I)
			{
				FTransform At;
				if (C->GetInstanceTransform(I, At, true) && !At.GetScale3D().IsNearlyZero())
				{
					FThing T;
					T.Of = C;
					T.Index = I;
					T.At = At.GetLocation();
					T.Goods = Goods;
					T.Reach = static_cast<float>((Far * At.GetScale3D().GetAbs()).Size());
					(bCar ? Cars : Stalls).Add(T);
				}
			}
		}
	}
	UE_LOG(LogTemp, Display, TEXT("STREET %d cars, %d stalls"), Cars.Num(), Stalls.Num());
}

int32 UWowStreetHarm::CarAt(const FVector& Where) const
{
	int32 Best = INDEX_NONE;
	double Near = FMath::Square(SameCar);
	for (int32 I = 0; I < Cars.Num(); ++I)
	{
		const double D = FVector::DistSquared(Cars[I].At, Where);
		if (D < Near)
		{
			Near = D;
			Best = I;
		}
	}
	return Best;
}

// ---- The server ------------------------------------------------------------------------

void UWowStreetHarm::Shot(const FHitResult& Hit, int32 Pellets, AController* By)
{
	Look();
	int32 Car = INDEX_NONE;
	if (const UPrimitiveComponent* On = Hit.GetComponent())
	{
		Car = Cars.IndexOfByPredicate([On, &Hit](const FThing& T) { return T.Of.Get() == On && T.Index == Hit.Item; });
	}
	else
	{
		Car = CarAt(Hit.Location);
	}
	if (Car != INDEX_NONE && !Cars[Car].bGone)
	{
		const Wow::CarHarm::Stage Was = Cars[Car].Harm.Now();
		Cars[Car].Harm.Pellet(Pellets);
		Take(Car, Was, By, 0.0);
	}
}

void UWowStreetHarm::Blasted(const FVector& Where, AController* By)
{
	Look();
	for (int32 I = 0; I < Cars.Num(); ++I)
	{
		FThing& T = Cars[I];
		if (T.bGone || FVector::DistSquared(T.At, Where) > FMath::Square((Wow::GrenadeSim::Outer + 4.0) * 100.0) || !T.Of.IsValid())
		{
			continue;
		}
		// From its side, not from its middle: a car is long.
		FTransform At;
		T.Of->GetInstanceTransform(T.Index, At, true);
		const FBox Box = T.Of->GetStaticMesh()->GetBoundingBox();
		const double Far = FVector::Dist(At.TransformPosition(Box.GetClosestPointTo(At.InverseTransformPosition(Where))), Where);
		const Wow::CarHarm::Stage Was = T.Harm.Now();
		T.Harm.Blast(Far / 100.0);
		Take(I, Was, By, ChainAfter * Dice.FRandRange(0.6f, 1.5f));
	}
}

void UWowStreetHarm::Take(int32 Car, Wow::CarHarm::Stage Was, AController* By, double Delay)
{
	FThing& T = Cars[Car];
	const Wow::CarHarm::Stage Now = T.Harm.Now();
	if (Now == Was && Now != Wow::CarHarm::Stage::Gone)
	{
		return;
	}
	if (Now == Wow::CarHarm::Stage::Gone)
	{
		if (Delay <= 0.0)
		{
			BlowUp(Car, By);
		}
		else if (!Due.ContainsByPredicate([Car](const FDue& D) { return D.Car == Car; }))
		{
			Due.Add({Car, GetWorld()->GetTimeSeconds() + Delay, By});
		}
	}
	else if (AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		GS->MulticastCarHurt(T.At, static_cast<uint8>(Now));
	}
}

void UWowStreetHarm::BlowUp(int32 Car, AController* By)
{
	AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	if (!GS || Cars[Car].bGone)
	{
		return;
	}
	const FVector At = Cars[Car].At;
	// What burns there burns who stands in it, until little is left of it.
	FTransform Stands;
	if (const UInstancedStaticMeshComponent* C = Cars[Car].Of.Get(); C && C->GetInstanceTransform(Cars[Car].Index, Stands, true))
	{
		const double Now = GetWorld()->GetTimeSeconds();
		for (const FFire::FBed& Bed : BedsOf(At, C->GetStaticMesh()->GetBoundingBox().GetExtent()))
		{
			Heats.Add({At + Stands.GetRotation().RotateVector(Bed.Off), Bed.Wide / 100.0, Now + (Bed.bSpilt ? SpiltBurns - 5.0 : GetDefault<UWowStreetHarmSettings>()->BurnsFor * 0.85), Bed.bSpilt, By});
		}
		BiteAt = FMath::Max(BiteAt, Now + Wow::Flames::Every);
	}
	GS->BurnCar(At);              // (every machine, this one first: Burnt)
	const FVector Middle = At + FVector(0.0, 0.0, 70.0);
	AWowThrowable::Harm(GetWorld(), Middle, By, FName(TEXT("car")), Host);
	AWowThrowable::Heard(GetWorld(), Middle);
	Blasted(Middle, By);
}

UWowStreetHarm::FFire::FBeds UWowStreetHarm::BedsOf(const FVector& At, const FVector& Half)
{
	FRandomStream Own(FMath::RoundToInt32(At.X) * 7919 + FMath::RoundToInt32(At.Y) * 104729);
	FFire::FBeds Out;
	// The engine, the seats and the boot, and what ran out of the tank on to the road.
	for (const FVector2D& Share : {FVector2D(-0.62, 0.05), FVector2D(-0.12, 0.3), FVector2D(0.08, -0.3), FVector2D(0.62, 0.0)})
	{
		const bool bCabin = FMath::Abs(Share.X) < 0.5;
		Out.Add({FVector(Half.X * Share.X, Half.Y * Share.Y, Half.Z * (bCabin ? 0.85 : 1.15)), Own.FRandRange(bCabin ? 250.f : 200.f, bCabin ? 320.f : 260.f), 1.f, false, 0.0});
	}
	for (int32 I = 0; I < 3; ++I)
	{
		const double Side = I % 2 == 0 ? 1.0 : -1.0;
		const float Along = Own.FRandRange(-0.5f, 0.9f), Across = Own.FRandRange(5.f, 55.f), Wide = Own.FRandRange(150.f, 240.f);
		Out.Add({FVector(Half.X * Along, Side * (Half.Y + Across), 1.0), Wide, 0.5f, true, 0.0});
	}
	return Out;
}

bool UWowStreetHarm::InFire(const FVector& Feet, FVector* Middle) const
{
	const double Now = GetWorld()->GetTimeSeconds();
	const FHeat* In = Heats.FindByPredicate([&](const FHeat& H) { return Now < H.Until && Wow::Flames::Holds(FVector::Dist2D(Feet, H.At) / 100.0, (Feet.Z - H.At.Z) / 100.0, H.Wide); });
	if (In && Middle)
	{
		*Middle = In->At;
	}
	return In != nullptr;
}

bool UWowStreetHarm::NearestFire(const FVector& To, FVector& Out) const
{
	double Near = TNumericLimits<double>::Max();
	for (const FHeat& H : Heats)
	{
		if (H.bSpilt && FVector::DistSquared(H.At, To) < Near)
		{
			Near = FVector::DistSquared(H.At, To);
			Out = H.At;
		}
	}
	return Near < TNumericLimits<double>::Max();
}

void UWowStreetHarm::StepHeat()
{
	const double Now = GetWorld()->GetTimeSeconds();
	if (Heats.IsEmpty() || Now < BiteAt)
	{
		return;
	}
	BiteAt = Now + Wow::Flames::Every;
	Heats.RemoveAll([Now](const FHeat& H) { return Now >= H.Until; });
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		UWowVitalsComponent* V = It->IsAlive() && !Wow::Drop::InAir(It->DropPhase()) ? It->GetVitals() : nullptr;
		const FVector Feet = V ? It->FeetLocation() : FVector::ZeroVector;
		const FHeat* In = V ? Heats.FindByPredicate([&Feet](const FHeat& H) { return Wow::Flames::Holds(FVector::Dist2D(Feet, H.At) / 100.0, (Feet.Z - H.At.Z) / 100.0, H.Wide); }) : nullptr;
		if (In)
		{
			// (Once however many flames he is in; it is nobody's shot, but whoever set it off has the death.)
			V->CameFrom(In->At);
			V->ApplyDamage(static_cast<float>(Wow::Flames::PerSecond * Wow::Flames::Every), false, false, In->By.Get(), FName(TEXT("fire")), false, false);
		}
	}
}

// ---- Every machine ---------------------------------------------------------------------

UInstancedStaticMeshComponent* UWowStreetHarm::Alone(FThing& T, const TMap<FName, UMaterialInterface*>& Instead, UMaterialInterface* All, const FVector& Moved, bool bSolid)
{
	UInstancedStaticMeshComponent* Was = T.Of.Get();
	AActor* On = Holder();
	FTransform At;
	if (!Was || !On || !Was->GetInstanceTransform(T.Index, At, true))
	{
		return nullptr;
	}
	UStaticMesh* Mesh = Was->GetStaticMesh();
	const FName Called(*FString::Printf(TEXT("%s_%d_%d"), *Mesh->GetName(), FMath::RoundToInt32(T.At.X), FMath::RoundToInt32(T.At.Y)));
	UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(On, Called, RF_Transient);
	C->SetNetAddressable();       // (a soldier may stand on it)
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(Mesh);
	C->SetCollisionProfileName(bSolid ? UCollisionProfile::BlockAll_ProfileName : UCollisionProfile::NoCollision_ProfileName);
	C->SetCollisionObjectType(ECC_WorldStatic);
	C->SetCanEverAffectNavigation(false);  // (it stands where it stood)
	C->SetCullDistances(Was->InstanceStartCullDistance, Was->InstanceEndCullDistance);
	const TArray<FName> Slots = Mesh->GetStaticMaterials().Num() ? Was->GetMaterialSlotNames() : TArray<FName>();
	for (int32 I = 0; I < C->GetNumMaterials(); ++I)
	{
		UMaterialInterface* const* Other = Slots.IsValidIndex(I) ? Instead.Find(Slots[I]) : nullptr;
		C->SetMaterial(I, Other && *Other ? *Other : All ? All : Was->GetMaterial(I));
	}
	C->SetupAttachment(On->GetRootComponent());
	C->RegisterComponent();
	// Its paint goes with it.
	const int32 Floats = Was->NumCustomDataFloats;
	C->SetNumCustomDataFloats(Floats);
	FTransform Stands = At;
	Stands.AddToTranslation(Moved);
	C->AddInstance(Stands, true);
	if (Floats > 0 && Was->PerInstanceSMCustomData.Num() >= (T.Index + 1) * Floats)
	{
		C->SetCustomData(0, MakeArrayView(&Was->PerInstanceSMCustomData[T.Index * Floats], Floats), true);
	}
	Was->UpdateInstanceTransform(T.Index, FTransform(FQuat::Identity, Nowhere, FVector(0.0)), true, true, true);
	T.bGone = true;
	return C;
}

void UWowStreetHarm::Hurt(const FVector& Where, int32 Stage)
{
	Look();
	const int32 Car = CarAt(Where);
	if (Car == INDEX_NONE || Cars[Car].bGone || !Seen())
	{
		return;
	}
	FFire* F = Fires.FindByPredicate([this, Car](const FFire& X) { return X.At.Equals(Cars[Car].At, 1.0); });
	if (!F)
	{
		F = &Fires.AddDefaulted_GetRef();
		F->At = Cars[Car].At;
		FTransform At;
		if (UInstancedStaticMeshComponent* C = Cars[Car].Of.Get())
		{
			C->GetInstanceTransform(Cars[Car].Index, At, true);
			F->Turn = At.GetRotation();
			F->Half = C->GetStaticMesh()->GetBoundingBox().GetExtent();
		}
	}
	F->Stage = FMath::Max(F->Stage, Stage);
	F->Since = GetWorld()->GetTimeSeconds();
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->PlayNear(TEXT("glass_out"), Where + FVector(0.0, 0.0, 90.0), -4.0);
	}
}

void UWowStreetHarm::Burnt(const FVector& Where, bool bNow)
{
	Look();
	const int32 Car = CarAt(Where);
	if (Car == INDEX_NONE || Cars[Car].bGone)
	{
		return;
	}
	FThing& T = Cars[Car];
	Hurt(Where, static_cast<int32>(Wow::CarHarm::Stage::Gone));
	UInstancedStaticMeshComponent* Husk = Alone(T, {}, Char, FVector(0.0, 0.0, -Sinks), true);
	FFire* F = Fires.FindByPredicate([&T](const FFire& X) { return X.At.Equals(T.At, 1.0); });
	if (!Seen() || !F)
	{
		return;
	}
	F->Husk = Husk;
	if (!bNow)
	{
		// Come upon later: cold.
		F->Since = GetWorld()->GetTimeSeconds() - GetDefault<UWowStreetHarmSettings>()->BurnsFor;
		return;
	}
	const FVector Middle = T.At + FVector(0.0, 0.0, 60.0);
	F->Beds = BedsOf(T.At, F->Half);
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->Burst(Wow::Throwables::Frag, Middle);
		Sounds->PlayNear(FString::Printf(TEXT("car_crash_%d"), Dice.RandRange(1, 3)), Middle, 2.0);
	}
	if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
	{
		Fx->CarBurst(Middle, F->Turn, F->Half);
	}
	AWowCharacter::FeelBlast(GetWorld(), Middle);
	UWowHands::Blast(GetWorld(), Middle);
	Spill(Middle);
}

void UWowStreetHarm::Spill(const FVector& Where)
{
	Look();
	if (!Seen())
	{
		return;
	}
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	const double Reach = Wow::CarHarm::FruitReach * 100.0;
	TArray<int32> Going;
	for (int32 Each = 0; Each < Stalls.Num(); ++Each)
	{
		FThing& T = Stalls[Each];
		if (T.bGone || !T.Of.IsValid() || FVector::DistSquared2D(T.At, Where) > FMath::Square(Reach + 150.0) || FMath::Abs(T.At.Z - Where.Z) > 300.0)
		{
			continue;
		}
		FTransform At;
		T.Of->GetInstanceTransform(T.Index, At, true);
		const FBox Box = T.Of->GetStaticMesh()->GetBoundingBox();
		if (FVector::Dist(At.TransformPosition(Box.GetClosestPointTo(At.InverseTransformPosition(Where))), Where) > Reach)
		{
			continue;
		}
		const FWowGoods& Goods = How->Goods[T.Goods];
		if (Goods.Goes())
		{
			Going.Add(Each);
			continue;
		}
		const TArray<const FWowLooseKind*> Kinds = KindsOf(Goods);
		if (Kinds.IsEmpty() || !Alone(T, {{FName("street"), Bare}}, nullptr, FVector::ZeroVector, true))
		{
			continue;
		}
		// Off the boards, away from the blast and over the ground: each kind from its own part of the stall.
		const FVector Half = Box.GetExtent() * FVector(0.7, 0.8, 0.0);
		const double Low = Box.Min.Z + 28.0, High = FMath::Min(Box.Max.Z * 0.85, 92.0);
		for (int32 I = 0; I < Goods.Pieces; ++I)
		{
			const double Across = Dice.FRandRange(-1.f, 1.f);
			const int32 K = FMath::Clamp(FMath::FloorToInt32((Across * 0.5 + 0.5 + Dice.FRandRange(-0.12f, 0.12f)) * Kinds.Num()), 0, Kinds.Num() - 1);
			const FVector From = At.TransformPosition(FVector(Box.GetCenter().X + Half.X * Dice.FRandRange(-1.f, 1.f), Box.GetCenter().Y + Half.Y * Across, FMath::Lerp(Low, FMath::Max(Low, High), Dice.FRand())));
			const FVector Away = (From - Where).GetSafeNormal(UE_SMALL_NUMBER, FVector::UpVector);
			const double Push = 520.0 * FMath::Square(1.0 - FMath::Clamp(FVector::Dist(From, Where) / (Reach + 150.0), 0.0, 1.0)) + 60.0;
			const FVector Loose = Dice.VRand() * 210.0;
			Throw(*Kinds[K], From, Away * Push * Dice.FRandRange(0.4f, 1.2f) + FVector(Loose.X, Loose.Y, 90.0 + FMath::Abs(Loose.Z)));
		}
		if (Goods.bPowder)
		{
			if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
			{
				for (const FWowLooseKind* K : Kinds)
				{
					Fx->Powder(At.TransformPosition(FVector(Box.GetCenter().X, Box.GetCenter().Y + Half.Y * Dice.FRandRange(-1.f, 1.f), 80.0)), FLinearColor(K->Colour));
				}
			}
		}
	}
	// The shops' goods round it, thrown from it: the nearer and the lighter the farther. (Many crates share what may lie about.)
	int32 Fruit = 0;
	for (const int32 I : Going)
	{
		Fruit += KindsOf(How->Goods[Stalls[I].Goods]).Num() ? How->Goods[Stalls[I].Goods].Pieces : 0;
	}
	const float Share = Fruit > 0 ? FMath::Min(1.f, 0.8f * How->MostLoose / Fruit) : 1.f;
	for (const int32 I : Going)
	{
		const FVector Middle = Stalls[I].At + FVector(0.0, 0.0, 15.0);
		const FVector Away = (Middle - Where).GetSafeNormal2D(UE_SMALL_NUMBER, FVector::ForwardVector);
		const double Near = 1.0 - FMath::Clamp(FVector::Dist(Middle, Where) / (Reach + 100.0), 0.0, 1.0);
		const FVector Loose = Dice.VRand() * 60.0 * (0.3 + Near);
		Knock(I, Away * (70.0 + 760.0 * Near * Near) * Dice.FRandRange(0.75f, 1.2f) + FVector(Loose.X, Loose.Y, 90.0 + 420.0 * Near * Dice.FRandRange(0.7f, 1.2f)), Share);
	}
}

TArray<const FWowLooseKind*> UWowStreetHarm::KindsOf(const FWowGoods& Goods) const
{
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	TArray<const FWowLooseKind*> Kinds;
	for (const FName& K : Goods.Kinds)
	{
		if (const FWowLooseKind* Found = How->Loose.FindByPredicate([K](const FWowLooseKind& L) { return L.Name == K; }))
		{
			Kinds.Add(Found);
		}
	}
	return Kinds;
}

FColor UWowStreetHarm::PaintOf(const FWowGoods& Goods, const FString& Shape)
{
	if (Goods.Colours.IsEmpty())
	{
		return FColor::White;
	}
	int32 Cut = INDEX_NONE;
	if (Goods.bNumbered && Shape.FindLastChar(TEXT('_'), Cut))
	{
		return Goods.Colours[FCString::Atoi(*Shape.Mid(Cut + 1)) % Goods.Colours.Num()];
	}
	return (FLinearColor(Goods.Colours[Dice.RandRange(0, Goods.Colours.Num() - 1)]) * Dice.FRandRange(0.82f, 1.05f)).ToFColor(true);
}

void UWowStreetHarm::Clear(FThing& T)
{
	if (UInstancedStaticMeshComponent* Was = T.Of.Get())
	{
		Was->UpdateInstanceTransform(T.Index, FTransform(FQuat::Identity, Nowhere, FVector(0.0)), true, true, true);
	}
	T.bGone = true;
}

void UWowStreetHarm::Knock(int32 Thing, const FVector& Velocity, float Share)
{
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	FTransform At;
	if (Stalls[Thing].bGone || !Stalls[Thing].Of.IsValid() || !Stalls[Thing].Of->GetInstanceTransform(Stalls[Thing].Index, At, true))
	{
		return;
	}
	UStaticMesh* Mesh = Stalls[Thing].Of->GetStaticMesh();
	const FWowGoods& Goods = How->Goods[Stalls[Thing].Goods];
	const FBox Box = Mesh->GetBoundingBox();
	const FVector Half = Box.GetExtent();
	const FVector Foot = Stalls[Thing].At;
	Clear(Stalls[Thing]);
	int32 K = 0;
	for (const FName& Name : Goods.Toss)
	{
		const int32 Row = How->Tossed.IndexOfByPredicate([Name](const FWowTossed& X) { return X.Name == Name; });
		if (Row == INDEX_NONE)
		{
			continue;
		}
		const FWowTossed& What = How->Tossed[Row];
		UStaticMesh* As = What.Shape.IsNone() ? Mesh : Ours<UStaticMesh>(TEXT("Meshes"), *What.Shape.ToString());
		// (The first of the row is what there are many of; the others, one each.)
		const int32 Many = K++ == 0 ? FMath::Max(Goods.Tosses, 1) : 1;
		for (int32 I = 0; As && I < Many; ++I)
		{
			// From where it lay in the pile, spread over its breadth, each its own way.
			const double Up = (I + 0.5) / Many;
			FTransform From = At;
			if (Many > 1)
			{
				const FVector Off(Half.X * Dice.FRandRange(-0.3f, 0.3f), Half.Y * Dice.FRandRange(-0.6f, 0.6f), Box.Min.Z + Half.Z * 1.7 * Up);
				From.SetLocation(At.TransformPosition(FVector(Box.GetCenter().X, Box.GetCenter().Y, 0.0) + Off));
			}
			else if (As != Mesh && Box.Min.Z < -20.0)
			{
				From.SetLocation(At.TransformPosition(Box.GetCenter()));     // (off its hanger)
			}
			const double Light = 1.0 / FMath::Sqrt(FMath::Max(What.Weight, 0.05f));
			const FVector Spread = Many > 1 ? Dice.VRand() * Velocity.Size() * 0.35 : FVector::ZeroVector;
			const FVector V = (Velocity * (Many > 1 ? 0.55 + 0.6 * Up : 1.0) + Spread) * Light;
			// (Struck above its foot, what stands tall goes over: never slower than that takes.)
			const double Over1 = V.Size2D() / FMath::Max(Half.GetMax(), 8.0) * 0.45;
			const FVector Over = FVector::CrossProduct(FVector::UpVector, V).GetSafeNormal() * (V.Size2D() > 60.0 && Half.Z > 0.8 * FMath::Min(Half.X, Half.Y) ? FMath::Max(Over1, 5.0) : Over1);
			Toss(Row, As, From, V, Over + Dice.VRand() * (1.0 + V.Size() * 0.006), PaintOf(Goods, Mesh->GetName()), Goods.Heap);
		}
	}
	// What was in it.
	const TArray<const FWowLooseKind*> Kinds = KindsOf(Goods);
	for (int32 I = FMath::RoundToInt32(Goods.Pieces * Share); I > 0 && Kinds.Num(); --I)
	{
		const FVector From = At.TransformPosition(FVector(Box.GetCenter().X + Half.X * Dice.FRandRange(-0.8f, 0.8f), Box.GetCenter().Y + Half.Y * Dice.FRandRange(-0.8f, 0.8f), Box.Min.Z + Half.Z * Dice.FRandRange(1.2f, 2.1f)));
		const FVector Loose = Dice.VRand() * (60.0 + 0.4 * Velocity.Size());
		Throw(*Kinds[Dice.RandRange(0, Kinds.Num() - 1)], From, Velocity * Dice.FRandRange(0.35f, 0.95f) + FVector(Loose.X, Loose.Y, FMath::Abs(Loose.Z)));
	}
	if (Goods.bPowder)
	{
		if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
		{
			Fx->Powder(At.TransformPosition(FVector(Box.GetCenter().X, Box.GetCenter().Y, Box.Max.Z * 0.8)), FLinearColor(PaintOf(Goods, Mesh->GetName())));
		}
	}
	// What stood on it has nothing under it now.
	for (int32 I = 0; I < Stalls.Num(); ++I)
	{
		const FThing& T = Stalls[I];
		const double Up = T.At.Z - Foot.Z;
		if (!T.bGone && Up > 8.0 && Up < 90.0 && How->Goods[T.Goods].Goes() && FVector::DistSquared2D(T.At, Foot) < FMath::Square(32.0) && T.Of.IsValid() && T.Of->GetStaticMesh()->GetBoundingBox().Min.Z > -20.0)
		{
			Knock(I, Velocity * 0.4 + FVector(0.0, 0.0, 20.0), Share);
		}
	}
}

void UWowStreetHarm::Toss(int32 Row, UStaticMesh* Mesh, const FTransform& Foot, const FVector& Velocity, const FVector& Spin, const FColor& Paint, float Heap)
{
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	UInstancedStaticMeshComponent*& C = TossBodies.FindOrAdd(Mesh);
	if (!C)
	{
		C = NewObject<UInstancedStaticMeshComponent>(Holder(), NAME_None, RF_Transient);
		C->SetMobility(EComponentMobility::Movable);
		C->SetStaticMesh(Mesh);
		// (A crate without its fruit: that flies by itself.)
		if (How->Tossed[Row].Shape.IsNone() && Bare)
		{
			for (int32 I = 0; I < C->GetNumMaterials(); ++I)
			{
				if (C->GetMaterialSlotNames().IsValidIndex(I) && C->GetMaterialSlotNames()[I] == FName("street"))
				{
					C->SetMaterial(I, Bare);
				}
			}
		}
		// Seen, never felt: nobody's step, bullet or sight meets it.
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C->SetGenerateOverlapEvents(false);
		C->SetCanEverAffectNavigation(false);
		C->SetCullDistances(0, 12000);
		C->SetReceivesDecals(false);      // (the soot a blast leaves is the ground's)
		C->bAffectDistanceFieldLighting = false;
		C->bAffectDynamicIndirectLighting = false;
		C->SetupAttachment(Holder()->GetRootComponent());
		C->RegisterComponent();
		C->SetNumCustomDataFloats(3);
	}
	// The oldest makes room.
	if (Bodies.Num() >= FMath::Max(How->MostTossed, 8))
	{
		if (UInstancedStaticMeshComponent* Old = Bodies[0].Of.Get())
		{
			Old->UpdateInstanceTransform(Bodies[0].Slot, FTransform(FQuat::Identity, Nowhere, FVector(0.0)), true, true, true);
			Free.FindOrAdd(Old).Add(Bodies[0].Slot);
		}
		Bodies.RemoveAt(0);
	}
	FBody B;
	B.Of = C;
	B.Row = Row;
	const FBox Box = Mesh->GetBoundingBox();
	B.Half = Box.GetExtent().ComponentMax(FVector(0.8));
	B.Middle = Box.GetCenter();
	B.Turn = Foot.GetRotation();
	B.At = Foot.GetLocation() + B.Turn.RotateVector(B.Middle);
	B.Velocity = Velocity;
	B.Spin = Spin.GetClampedToMaxSize(24.0);
	B.Heap = Heap;
	B.Paint = Paint;
	const FTransform At(B.Turn, Foot.GetLocation());
	TArray<int32>& Empty = Free.FindOrAdd(C);
	if (Empty.Num())
	{
		B.Slot = Empty.Pop();
		C->UpdateInstanceTransform(B.Slot, At, true, true, true);
	}
	else
	{
		B.Slot = C->AddInstance(At, true);
	}
	const float Said[3] = {Paint.R / 255.f, Paint.G / 255.f, Paint.B / 255.f};
	C->SetCustomData(B.Slot, MakeArrayView(Said, 3), true);
	Bodies.Add(B);
}

void UWowStreetHarm::RunOut(const FBody& B)
{
	// Out of its mouth, onto what is under that.
	const FVector Mouth = B.At + B.Turn.GetUpVector() * (B.Half.Z + B.Heap * 0.25);
	FHitResult Hit;
	if (!GetWorld()->LineTraceSingleByObjectType(Hit, B.At + FVector(0.0, 0.0, 20.0) + (Mouth - B.At), Mouth - FVector(0.0, 0.0, 120.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), FCollisionQueryParams(SCENE_QUERY_STAT(WowHeap), false, Host)))
	{
		return;
	}
	if (!HeapBody)
	{
		HeapBody = NewObject<UInstancedStaticMeshComponent>(Holder(), NAME_None, RF_Transient);
		HeapBody->SetMobility(EComponentMobility::Movable);
		HeapBody->SetStaticMesh(Ours<UStaticMesh>(TEXT("Meshes"), TEXT("loose_heap")));
		HeapBody->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		HeapBody->SetGenerateOverlapEvents(false);
		HeapBody->SetCanEverAffectNavigation(false);
		HeapBody->SetCullDistances(0, 9000);
		HeapBody->SetReceivesDecals(false);
		HeapBody->bAffectDistanceFieldLighting = false;
		HeapBody->bAffectDynamicIndirectLighting = false;
		HeapBody->SetupAttachment(Holder()->GetRootComponent());
		HeapBody->RegisterComponent();
		HeapBody->SetNumCustomDataFloats(3);
	}
	FHeap H;
	H.Since = GetWorld()->GetTimeSeconds();
	const FVector Out = FVector::VectorPlaneProject(B.Turn.GetUpVector(), Hit.ImpactNormal).GetSafeNormal(UE_SMALL_NUMBER, FVector::ForwardVector);
	H.At = FTransform(FRotationMatrix::MakeFromZX(Hit.ImpactNormal, Out).ToQuat(), Hit.ImpactPoint, FVector(B.Heap * 0.01 * Dice.FRandRange(0.85f, 1.15f)));
	FTransform Small = H.At;
	Small.SetScale3D(FVector(0.02));
	const float Said[3] = {B.Paint.R / 255.f, B.Paint.G / 255.f, B.Paint.B / 255.f};
	if (Heaps.Num() < MostHeaps)
	{
		H.Slot = HeapBody->AddInstance(Small, true);
		Heaps.Add(H);
	}
	else
	{
		HeapNext = (HeapNext + 1) % Heaps.Num();
		H.Slot = Heaps[HeapNext].Slot;
		Heaps[HeapNext] = H;
	}
	HeapBody->SetCustomData(H.Slot, MakeArrayView(Said, 3), true);
}

void UWowStreetHarm::Grazed(const FVector& From, const FVector& End)
{
	const double Long = FVector::Dist(From, End);
	if (!Seen() || Long < 1.0)
	{
		return;
	}
	Look();
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	const FVector Dir = (End - From) / Long;
	// What already lies there hops.
	for (FBody& B : Bodies)
	{
		const FVector Near = From + Dir * FMath::Clamp(FVector::DotProduct(B.At - From, Dir), 0.0, Long);
		if (FVector::DistSquared(Near, B.At) < FMath::Square(FMath::Min(B.Half.GetMax(), B.Half.Size() * 0.7)))
		{
			const double Light = 1.0 / FMath::Max(How->Tossed[B.Row].Weight, 0.2f);
			B.Velocity += Dir * 130.0 * Light + FVector(0.0, 0.0, 110.0 * FMath::Min(Light, 1.5));
			B.Spin += FVector::CrossProduct(Near - B.At, Dir) * 0.5 * Light + Dice.VRand() * 2.0;
			B.bRests = false;
			B.Quiet = 0.0;
			B.Heard = -10.0;
		}
	}
	int32 Best = INDEX_NONE;
	float First = 2.f;
	FVector At = FVector::ZeroVector;
	for (int32 I = 0; I < Stalls.Num(); ++I)
	{
		const FThing& T = Stalls[I];
		if (T.bGone || FVector::DistSquared(From + Dir * FMath::Clamp(FVector::DotProduct(T.At - From, Dir), 0.0, Long), T.At) > FMath::Square(T.Reach) || !How->Goods[T.Goods].Goes() || !T.Of.IsValid())
		{
			continue;
		}
		FTransform Stands;
		T.Of->GetInstanceTransform(T.Index, Stands, true);
		FVector Met, Normal;
		float When = 2.f;
		if (FMath::LineExtentBoxIntersection(T.Of->GetStaticMesh()->GetBoundingBox(), Stands.InverseTransformPosition(From), Stands.InverseTransformPosition(End), FVector::ZeroVector, Met, Normal, When) && When < First)
		{
			First = When;
			Best = I;
			At = Stands.TransformPosition(Met);
		}
	}
	if (Best == INDEX_NONE)
	{
		return;
	}
	FThing& T = Stalls[Best];
	const FWowGoods& Goods = How->Goods[T.Goods];
	if (++T.Struck >= FMath::Max(Goods.Shots, 1))
	{
		Knock(Best, Dir * 170.0 + FVector(0.0, 0.0, 130.0), 1.f);
		return;
	}
	// A few of what is in it jump out, or a puff of it.
	const TArray<const FWowLooseKind*> Kinds = KindsOf(Goods);
	for (int32 I = Dice.RandRange(1, 3); I > 0 && Kinds.Num(); --I)
	{
		const FVector Loose = Dice.VRand() * 80.0;
		Throw(*Kinds[Dice.RandRange(0, Kinds.Num() - 1)], At + FVector(Loose.X, Loose.Y, 60.0) * 0.12, Dir * -60.0 + FVector(Loose.X, Loose.Y, 170.0 + Loose.Z));
	}
	UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>();
	if (Fx && Goods.bPowder)
	{
		Fx->Powder(At, FLinearColor(PaintOf(Goods, T.Of->GetStaticMesh()->GetName())), 0.35f);
	}
	const FWowTossed* What = How->Tossed.FindByPredicate([&Goods](const FWowTossed& X) { return X.Name == Goods.Toss[0]; });
	UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>();
	if (Sounds && What && !What->Sound.IsEmpty())
	{
		Sounds->PlayNear(FString::Printf(TEXT("%s_%d"), *What->Sound, Dice.RandRange(1, FMath::Max(What->Takes, 1))), At, What->Loud - 6.0);
	}
}

void UWowStreetHarm::Throw(const FWowLooseKind& Kind, const FVector& From, const FVector& Velocity)
{
	if (LooseBodies.IsEmpty())
	{
		for (const FName& Shape : LooseShapes)
		{
			UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(Holder(), NAME_None, RF_Transient);
			C->SetMobility(EComponentMobility::Movable);
			C->SetStaticMesh(Ours<UStaticMesh>(TEXT("Meshes"), *Shape.ToString()));
			// Seen, never felt: nobody's step, bullet or sight meets it.
			C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			C->SetGenerateOverlapEvents(false);
			C->SetCanEverAffectNavigation(false);
			C->SetCullDistances(0, 7000);
			C->SetReceivesDecals(false);
			C->bAffectDistanceFieldLighting = false;
			C->bAffectDynamicIndirectLighting = false;
			C->SetupAttachment(Holder()->GetRootComponent());
			C->RegisterComponent();
			C->SetNumCustomDataFloats(3);
			LooseBodies.Add(C);
		}
	}
	FPiece P;
	for (int32 I = 0; I < UE_ARRAY_COUNT(LooseShapes); ++I)
	{
		P.Shape = Kind.Shape == LooseShapes[I] ? I : P.Shape;
	}
	P.At = From;
	P.Velocity = Velocity;
	P.Turn = IsFlat(P.Shape) ? FQuat(FVector::UpVector, Dice.FRandRange(0.f, 6.28f)) * FQuat(Dice.VRand(), Dice.FRandRange(0.f, 1.2f)) : FQuat(Dice.VRand(), Dice.FRandRange(0.f, 6.28f));
	P.Half = Kind.Wide * 0.5f * Dice.FRandRange(0.88f, 1.1f);
	UInstancedStaticMeshComponent* C = LooseBodies[P.Shape];
	const FTransform At(P.Turn, P.At, FVector(P.Half * 0.02));
	const int32 Most = FMath::Max(16, GetDefault<UWowStreetHarmSettings>()->MostLoose);
	const FLinearColor Shade = FLinearColor(Kind.Colour) * Dice.FRandRange(0.8f, 1.08f);
	const FColor Said = Shade.ToFColor(true);
	const float Paint[3] = {Said.R / 255.f, Said.G / 255.f, Said.B / 255.f};
	if (Pieces.Num() >= Most)
	{
		// The oldest of its shape is this one now.
		for (int32 Tried = 0; Tried < Pieces.Num(); ++Tried)
		{
			PieceNext = (PieceNext + 1) % Pieces.Num();
			if (Pieces[PieceNext].Shape == P.Shape)
			{
				P.Slot = Pieces[PieceNext].Slot;
				Pieces[PieceNext] = P;
				C->UpdateInstanceTransform(P.Slot, At, true, false, true);
				C->SetCustomData(P.Slot, MakeArrayView(Paint, 3), true);
				return;
			}
		}
		return;
	}
	P.Slot = C->AddInstance(At, true);
	C->SetCustomData(P.Slot, MakeArrayView(Paint, 3), true);
	Pieces.Add(P);
}

void UWowStreetHarm::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	if (Due.Num())
	{
		const double Now = GetWorld()->GetTimeSeconds();
		for (int32 I = Due.Num() - 1; I >= 0; --I)
		{
			if (Now >= Due[I].At)
			{
				const FDue D = Due[I];
				Due.RemoveAt(I);
				BlowUp(D.Car, D.By.Get());
				I = FMath::Min(I, Due.Num());
			}
		}
	}
	if (GetWorld()->GetNetMode() != NM_Client)
	{
		StepHeat();
	}
	if (Seen())
	{
		StepFires(DeltaTime);
		StepBurning(DeltaTime);
		StepPieces(DeltaTime);
		StepBodies(DeltaTime);
	}
}

void UWowStreetHarm::StepFires(float DeltaTime)
{
	FVector From;
	if (Fires.IsEmpty() || !Eye(From))
	{
		return;
	}
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>();
	const double Now = GetWorld()->GetTimeSeconds();
	Fires.Sort([&From](const FFire& A, const FFire& B) { return FVector::DistSquared(A.At, From) < FVector::DistSquared(B.At, From); });
	int32 Lit = 0;
	for (FFire& F : Fires)
	{
		const double Age = Now - F.Since;
		const double Far = FVector::Dist(F.At, From);
		const bool bGone = F.Stage >= static_cast<int32>(Wow::CarHarm::Stage::Gone);
		// How hard it burns: up at once, falling off towards the end.
		const float Burns = F.Stage == static_cast<int32>(Wow::CarHarm::Stage::Burns) ? 0.35f
			: bGone ? static_cast<float>(FMath::Clamp(Age / 0.6, 0.0, 1.0) * FMath::Clamp((How->BurnsFor - Age) / (How->BurnsFor * 0.45), 0.0, 1.0)) : 0.f;
		if (UInstancedStaticMeshComponent* Husk = F.Husk.Get())
		{
			Husk->SetCustomPrimitiveDataFloat(0, FMath::Max(Burns, 0.f));
		}
		if (Fx && Burns > 0.02f && Far < SmokeSeen)
		{
			if (F.Beds.IsEmpty())
			{
				// (Not gone up yet: fire under the bonnet.)
				F.Beds.Add({FVector(-F.Half.X * 0.62, 0.0, F.Half.Z * 1.25), 170.f, 1.f, false, 0.0});
			}
			for (FFire::FBed& Bed : F.Beds)
			{
				const float Left = Bed.bSpilt ? static_cast<float>(FMath::Clamp((SpiltBurns - Age) / 9.0, 0.0, 1.0)) * Burns : Burns;
				Bed.Left = Left;
				if (Now < Bed.Due || Left <= 0.02f)
				{
					continue;
				}
				Bed.Due = Now + Dice.FRandRange(0.38f, 0.56f);
				Fx->Flame(F.At + F.Turn.RotateVector(Bed.Off), Bed.Wide, Bed.Tall, Left);
			}
		}
		else
		{
			for (FFire::FBed& Bed : F.Beds)
			{
				Bed.Left = 0.f;
			}
		}
		if (Burns > 0.05f && Far < 9000.0)
		{
			if (UWowAmbienceSubsystem* Air = GetWorld()->GetSubsystem<UWowAmbienceSubsystem>())
			{
				const int32 Id = 0x0F1E0000 + (FMath::RoundToInt32(F.At.X) * 31 + FMath::RoundToInt32(F.At.Y)) % 30000;
				Air->Mover(Id, (Id & 1) ? FName("car_fire_1") : FName("car_fire_2"), F.At + FVector(0.0, 0.0, 90.0), FMath::Lerp(-20.f, -7.f, FMath::Sqrt(FMath::Min(Burns, 1.f))), 1.f);
			}
		}
		if (Burns > 0.03f && Lit < FiresLit && Far < FireSeen)
		{
			if (!Lamps.IsValidIndex(Lit))
			{
				UPointLightComponent* L = NewObject<UPointLightComponent>(Holder(), NAME_None, RF_Transient);
				L->SetupAttachment(Holder()->GetRootComponent());
				L->SetMobility(EComponentMobility::Movable);
				L->SetIntensityUnits(ELightUnits::Candelas);
				L->SetAttenuationRadius(1600.f);
				L->SetSourceRadius(45.f);
				L->SetLightColor(FLinearColor(1.f, 0.42f, 0.12f));
				L->SetCastShadows(true);
				L->RegisterComponent();
				Lamps.Add(L);
			}
			UPointLightComponent* L = Lamps[Lit++];
			const float Flick = 0.78f + 0.22f * FMath::PerlinNoise1D(static_cast<float>(Now) * 7.f + static_cast<float>(F.At.X)) + 0.12f * FMath::PerlinNoise1D(static_cast<float>(Now) * 19.f);
			L->SetVisibility(true);
			L->SetWorldLocation(F.At + FVector(0.0, 0.0, F.Half.Z * 2.0 + 55.0 + 14.0 * Flick));
			L->SetIntensity(70.f * Burns * Flick);
		}
		// Its smoke: black while it burns, then grey and thin.
		const bool bSmokes = !bGone || Age < How->BurnsFor + How->SmokesFor;
		if (!Fx || !bSmokes || Far > SmokeSeen || Now < F.PuffDue)
		{
			continue;
		}
		const float Black = bGone ? FMath::Clamp(static_cast<float>(1.0 - (Age - How->BurnsFor * 0.6) / How->BurnsFor), 0.f, 1.f) : F.Stage >= 2 ? 0.75f : 0.25f;
		F.PuffDue = Now + (bGone ? FMath::Lerp(1.1, 0.19, Black) : F.Stage >= 2 ? 0.3 : 0.5) * (Far > 9000.0 ? 2.0 : 1.0);
		// (Looking along its own -X, as every shape of the streets does: the engine is there.)
		const FVector Out = bGone ? FVector(F.Half.X * Dice.FRandRange(-0.6f, 0.6f), F.Half.Y * Dice.FRandRange(-0.4f, 0.4f), F.Half.Z * 1.9) : FVector(-F.Half.X * 0.66, F.Half.Y * Dice.FRandRange(-0.3f, 0.3f), F.Half.Z * 1.2);
		Fx->CarSmoke(F.At + F.Turn.RotateVector(Out), Black, bGone ? 1.f : 0.45f);
	}
	for (int32 I = Lit; I < Lamps.Num(); ++I)
	{
		Lamps[I]->SetVisibility(false);
	}
}

float UWowStreetHarm::Burning(const AWowCharacter* Who) const
{
	const FAlight* A = Alight.Find(const_cast<AWowCharacter*>(Who));
	return A ? A->Burns : 0.f;
}

void UWowStreetHarm::StepBurning(float DeltaTime)
{
	FVector From;
	if (!Eye(From))
	{
		return;
	}
	const bool bFire = Fires.ContainsByPredicate([](const FFire& F) { return F.Beds.ContainsByPredicate([](const FFire::FBed& B) { return B.Left > 0.12f; }); });
	if (!bFire && Alight.IsEmpty())
	{
		return;
	}
	const auto In = [this](const FVector& Feet)
	{
		for (const FFire& F : Fires)
		{
			if (FVector::DistSquared(F.At, Feet) > FMath::Square(700.0))
			{
				continue;
			}
			for (const FFire::FBed& B : F.Beds)
			{
				const FVector At = F.At + F.Turn.RotateVector(B.Off);
				if (B.Left > 0.12f && Wow::Flames::Holds(FVector::Dist2D(Feet, At) / 100.0, (Feet.Z - At.Z) / 100.0, B.Wide / 100.0))
				{
					return true;
				}
			}
		}
		return false;
	};
	if (bFire)
	{
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			if (!Alight.Contains(*It) && FVector::DistSquared(It->GetActorLocation(), From) < FMath::Square(BurningSeen) && !Wow::Drop::InAir(It->DropPhase()) && In(It->FeetLocation()))
			{
				Alight.Add(*It);
			}
		}
	}
	UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>();
	const double Now = GetWorld()->GetTimeSeconds();
	for (auto It = Alight.CreateIterator(); It; ++It)
	{
		AWowCharacter* Who = It->Key.Get();
		USkeletalMeshComponent* Body = Who ? Who->GetMesh() : nullptr;
		if (!Body)
		{
			It.RemoveCurrent();
			continue;
		}
		FAlight& A = It->Value;
		const bool bIn = bFire && In(Who->FeetLocation());
		if (!bIn && A.Burns <= 0.f)
		{
			continue;      // (out; he is kept for the black on him)
		}
		A.Burns = static_cast<float>(Wow::Flames::Burning(A.Burns, bIn, DeltaTime));
		A.Black = static_cast<float>(Wow::Flames::Blackened(A.Black, A.Burns, DeltaTime));
		// (His body, his sleeves as he sees them, the cloth on his head: each is a mesh of its own.)
		Who->ForEachComponent<UMeshComponent>(false, [&A](UMeshComponent* M)
		{
			M->SetCustomPrimitiveDataFloat(BlackData, A.Black);
			M->SetCustomPrimitiveDataFloat(HotData, A.Burns);
		});
		if (!Fx || FVector::DistSquared(Who->GetActorLocation(), From) > FMath::Square(BurningSeen))
		{
			continue;
		}
		// (Before his own eyes only what burns on his legs: higher up it would be a wall of fire.)
		const APlayerController* PC = Cast<APlayerController>(Who->GetController());
		const bool bOwn = PC && PC->IsLocalController() && PC->GetViewTarget() == Who;
		static const FName Legs[] = {FName("calf_l"), FName("calf_r"), FName("thigh_l"), FName("thigh_r")};
		static const FName Whole[] = {FName("calf_l"), FName("calf_r"), FName("thigh_l"), FName("thigh_r"), FName("pelvis"), FName("spine_02"), FName("lowerarm_l"), FName("upperarm_r")};
		const auto On = [&](const TArrayView<const FName>& Bones)
		{
			const FName Bone = Bones[Dice.RandRange(0, Bones.Num() - 1)];
			return Body->DoesSocketExist(Bone) ? Body->GetSocketLocation(Bone) : Who->FeetLocation() + FVector(0.0, 0.0, Dice.FRandRange(25.f, 90.f));
		};
		const TArrayView<const FName> Bones = bOwn ? TArrayView<const FName>(Legs) : TArrayView<const FName>(Whole);
		const FVector Carried = Who->GetVelocity();
		if (A.Burns > 0.15f && Now >= A.FlameDue)
		{
			A.FlameDue = Now + Dice.FRandRange(0.07f, 0.13f);
			// (On the side of him that is seen: in the middle of him he would hide it himself.)
			const FVector Limb = On(Bones);
			Fx->Flame(Limb + (From - Limb).GetSafeNormal2D() * (bOwn ? 0.0 : 24.0) - FVector(0.0, 0.0, 16.0), Dice.FRandRange(42.f, 66.f), 1.1f, A.Burns * 0.8f, Carried);
		}
		if (bOwn && A.Burns > 0.3f && Now >= A.EyeDue)
		{
			// What licks up before him, low and to the sides: he sees that he burns, and still sees whom he aims at.
			A.EyeDue = Now + Dice.FRandRange(0.10f, 0.18f);
			const FRotator Looks(0.0, PC->GetControlRotation().Yaw, 0.0);
			const double Side = (Dice.FRand() < 0.5f ? -1.0 : 1.0) * Dice.FRandRange(22.f, 62.f);
			Fx->Flame(From + Looks.RotateVector(FVector(Dice.FRandRange(66.f, 88.f), Side, -62.0)), Dice.FRandRange(34.f, 50.f), 1.1f, A.Burns * 0.75f, Carried);
		}
		if (Now >= A.SmokeDue)
		{
			A.SmokeDue = Now + Dice.FRandRange(0.10f, 0.2f);
			Fx->Smoulder(On(Bones), FMath::Max(A.Burns, 0.35f), Carried);
		}
		if (UWowAmbienceSubsystem* Air = A.Burns > 0.2f ? GetWorld()->GetSubsystem<UWowAmbienceSubsystem>() : nullptr)
		{
			Air->Mover(0x0F1F0000 + static_cast<int32>(Who->GetUniqueID() % 60000), FName("car_fire_2"), Who->GetActorLocation(), FMath::Lerp(-26.f, -13.f, A.Burns), 1.35f);
		}
	}
}

void UWowStreetHarm::StepPieces(float DeltaTime)
{
	if (Pieces.IsEmpty())
	{
		return;
	}
	const UWorld* World = GetWorld();
	// Whoever walks among them never treads on one: it rolls out of his way, to the side it lies on.
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const FVector Feet = It->GetActorLocation() - FVector(0.0, 0.0, It->GetSimpleCollisionHalfHeight());
		const FVector Goes = It->GetVelocity() * FVector(1.0, 1.0, 0.0);
		const double Pace = Goes.Size();
		for (FPiece& P : Pieces)
		{
			const FVector To = P.At - Feet;
			const double Clear = 34.0 + P.Half + Pace * 0.05;
			if (FMath::Abs(To.Z) > 60.0 || To.SizeSquared2D() > FMath::Square(Clear))
			{
				continue;
			}
			FVector Aside = To.GetSafeNormal2D(UE_SMALL_NUMBER, FVector::RightVector);
			if (Pace > 40.0)
			{
				const FVector Side = FVector::CrossProduct(FVector::UpVector, Goes / Pace);
				Aside = (Aside * 0.45 + Side * (FVector::DotProduct(Side, To) < 0.0 ? -1.0 : 1.0)).GetSafeNormal2D();
			}
			P.Velocity = Aside * (110.0 + 0.75 * Pace) + Goes * 0.25 + FVector(0.0, 0.0, 10.0);
			P.bRests = false;
		}
	}
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	// (Through the emptied stalls: they fall out of them, not onto the box that stops a walker there.)
	const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowLoose), false, Host);
	const double Dt = FMath::Min<double>(DeltaTime, 0.05);
	bool bMoved[UE_ARRAY_COUNT(LooseShapes)] = {};
	for (FPiece& P : Pieces)
	{
		if (P.bRests)
		{
			continue;
		}
		P.Velocity.Z -= 980.0 * Dt;
		const FVector Step = P.Velocity * Dt;
		FVector To = P.At + Step;
		FHitResult Hit;
		if (World->LineTraceSingleByObjectType(Hit, P.At, To + Step.GetSafeNormal() * P.Half, Statics, Params))
		{
			const double Into = FVector::DotProduct(P.Velocity, Hit.ImpactNormal);
			P.Under = Hit.ImpactNormal;
			if (Into < 0.0)
			{
				const FVector Along = P.Velocity - Hit.ImpactNormal * Into;
				// It hops lower each time, then rolls until the ground has slowed it; leaves only drop.
				const double Hop = IsFlat(P.Shape) || -Into < 55.0 ? 0.0 : 0.32;
				P.Velocity = Along * (IsFlat(P.Shape) ? 0.3 : FMath::Exp(-1.5 * Dt) * (Hop > 0.0 ? 0.82 : 1.0)) - Hit.ImpactNormal * Into * Hop;
				++P.Bounces;
			}
			To = Hit.ImpactPoint + Hit.ImpactNormal * P.Half * (IsFlat(P.Shape) ? P.Shape == 2 ? 0.2 : 0.09 : 0.92);
			if (IsFlat(P.Shape))
			{
				P.Turn = (FQuat::FindBetweenNormals(P.Turn.GetUpVector(), Hit.ImpactNormal) * P.Turn).GetNormalized();
			}
			if (P.Velocity.SizeSquared() < FMath::Square(9.0) && Hit.ImpactNormal.Z > 0.8)
			{
				P.bRests = true;
				P.Velocity = FVector::ZeroVector;
			}
		}
		else if (To.Z < -50000.0)
		{
			P.bRests = true;
		}
		// Turning as fast as it rolls.
		const FVector Axis = FVector::CrossProduct(P.Under, P.Velocity).GetSafeNormal();
		if (!Axis.IsNearlyZero() && !IsFlat(P.Shape))
		{
			P.Turn = (FQuat(Axis, FMath::Min(P.Velocity.Size() * Dt / P.Half, 1.2)) * P.Turn).GetNormalized();
		}
		P.At = To;
		LooseBodies[P.Shape]->UpdateInstanceTransform(P.Slot, FTransform(P.Turn, P.At, FVector(P.Half * 0.02)), true, false, true);
		bMoved[P.Shape] = true;
	}
	for (int32 I = 0; I < LooseBodies.Num(); ++I)
	{
		if (bMoved[I])
		{
			LooseBodies[I]->MarkRenderStateDirty();
		}
	}
}

// Each a stiff body of its own size, by its corners (or the two rims of a round one) against the ground under it and the
// wall before it: a corner that meets them is stopped, rubs, and turns the rest over it.
void UWowStreetHarm::StepBodies(float DeltaTime)
{
	const UWorld* World = GetWorld();
	const double Now = World->GetTimeSeconds();
	bool bHeaps = false;
	for (const FHeap& H : Heaps)
	{
		if (const double Age = Now - H.Since; Age < RunsFor + 0.2 && HeapBody)
		{
			// (Wide first, then higher.)
			const double Grown = FMath::Clamp(Age / RunsFor, 0.02, 1.0);
			FTransform At = H.At;
			At.SetScale3D(H.At.GetScale3D() * FVector(FMath::Sqrt(Grown), FMath::Sqrt(Grown), Grown));
			HeapBody->UpdateInstanceTransform(H.Slot, At, true, false, true);
			bHeaps = true;
		}
	}
	if (bHeaps)
	{
		HeapBody->MarkRenderStateDirty();
	}
	if (Bodies.IsEmpty())
	{
		return;
	}
	const UWowStreetHarmSettings* How = GetDefault<UWowStreetHarmSettings>();
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const FVector Feet = It->GetActorLocation() - FVector(0.0, 0.0, It->GetSimpleCollisionHalfHeight());
		const FVector Goes = It->GetVelocity() * FVector(1.0, 1.0, 0.0);
		const double Pace = Goes.Size();
		for (FBody& B : Bodies)
		{
			const FVector To = B.At - Feet;
			if (Pace < 30.0 || FMath::Abs(To.Z) > 70.0 || To.SizeSquared2D() > FMath::Square(26.0 + FMath::Min(B.Half.X, B.Half.Y)) || FVector::DotProduct(To, Goes) < 0.0)
			{
				continue;
			}
			// Pushed aside by his shins, not carried along.
			const FVector Side = FVector::CrossProduct(FVector::UpVector, Goes / Pace);
			const FVector Aside = (To.GetSafeNormal2D() * 0.5 + Side * (FVector::DotProduct(Side, To) < 0.0 ? -1.0 : 1.0)).GetSafeNormal2D();
			const double Light = 1.0 / FMath::Sqrt(FMath::Max(How->Tossed[B.Row].Weight, 0.2f));
			const FVector Wants = Aside * (90.0 + 0.5 * Pace) * FMath::Min(Light, 1.4) + Goes * 0.3;
			if (FVector::DotProduct(B.Velocity, Aside) < FVector::DotProduct(Wants, Aside))
			{
				B.Velocity = FVector(Wants.X, Wants.Y, FMath::Max(B.Velocity.Z, 25.0));
				B.Spin += FVector::CrossProduct(FVector::UpVector, Wants) / FMath::Max(B.Half.GetMax(), 8.0) * 0.4;
				B.bRests = false;
				B.Quiet = 0.0;
			}
		}
	}
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowTossed), false, Host);
	const double Dt = FMath::Min<double>(DeltaTime, 0.05);
	const int32 Parts = FMath::Clamp(FMath::CeilToInt32(Dt * 150.0), 1, 8);
	const double Each = Dt / Parts;
	UWowSoundSubsystem* Sounds = World->GetSubsystem<UWowSoundSubsystem>();
	int32 Said = 0;
	TSet<UInstancedStaticMeshComponent*> Moved;
	for (FBody& B : Bodies)
	{
		UInstancedStaticMeshComponent* C = B.Of.Get();
		if (B.bRests || !C)
		{
			continue;
		}
		const FWowTossed& What = How->Tossed[B.Row];
		const double Reach = B.Half.Size();
		// What it can meet within this frame: the ground under it, and what it flies at.
		FVector4d Planes[2];
		int32 Many = 0;
		FHitResult Hit;
		if (World->LineTraceSingleByObjectType(Hit, B.At + FVector(0.0, 0.0, FMath::Min(Reach, 15.0)), B.At - FVector(0.0, 0.0, Reach + FMath::Abs(B.Velocity.Z) * Dt + 6.0), Statics, Params) && !Hit.bStartPenetrating)
		{
			Planes[Many++] = FVector4d(Hit.ImpactNormal, FVector::DotProduct(Hit.ImpactNormal, Hit.ImpactPoint));
		}
		const FVector Flies = B.Velocity.GetSafeNormal2D();
		if (!Flies.IsNearlyZero() && World->LineTraceSingleByObjectType(Hit, B.At, B.At + Flies * (Reach + B.Velocity.Size2D() * Dt + 2.0), Statics, Params) && !Hit.bStartPenetrating && Hit.ImpactNormal.Z < 0.7)
		{
			Planes[Many++] = FVector4d(Hit.ImpactNormal, FVector::DotProduct(Hit.ImpactNormal, Hit.ImpactPoint));
		}
		const FVector H = B.Half * FVector(What.Body, What.Body, 1.0);
		const FVector Inertia = (What.bRound ? FVector((3.0 * H.X * H.X + 4.0 * H.Z * H.Z) / 12.0, (3.0 * H.Y * H.Y + 4.0 * H.Z * H.Z) / 12.0, H.X * H.Y / 2.0)
			: FVector(H.Y * H.Y + H.Z * H.Z, H.X * H.X + H.Z * H.Z, H.X * H.X + H.Y * H.Y) / 3.0).ComponentMax(FVector(4.0));
		const int32 Round = What.bRound ? 12 : 4;
		double Hardest = 0.0;
		bool bTouches = false;
		for (int32 Part = 0; Part < Parts; ++Part)
		{
			B.Velocity.Z -= 980.0 * Each;
			for (int32 K = 0; K < Many; ++K)
			{
				const FVector N(Planes[K].X, Planes[K].Y, Planes[K].Z);
				double Deepest = 0.0;
				for (int32 J = 0; J < Round * 2; ++J)
				{
					const double A = UE_DOUBLE_TWO_PI * (J % Round + 0.5) / Round;
					const double Out = What.bRound ? 1.0 : UE_DOUBLE_SQRT_2;
					const FVector R = B.Turn.RotateVector(FVector(H.X * FMath::Cos(A) * Out, H.Y * FMath::Sin(A) * Out, J < Round ? -H.Z : H.Z));
					const double Deep = Planes[K].W - FVector::DotProduct(N, B.At + R);
					if (Deep <= 0.0)
					{
						continue;
					}
					Deepest = FMath::Max(Deepest, Deep);
					bTouches = true;
					const auto Eases = [&B, &Inertia, &R](const FVector& Along)
					{
						const FVector L = B.Turn.UnrotateVector(FVector::CrossProduct(R, Along)) / Inertia;
						return 1.0 + FVector::DotProduct(Along, FVector::CrossProduct(B.Turn.RotateVector(L), R));
					};
					const auto Push = [&B, &Inertia, &R](const FVector& By)
					{
						B.Velocity += By;
						B.Spin += B.Turn.RotateVector(B.Turn.UnrotateVector(FVector::CrossProduct(R, By)) / Inertia);
					};
					FVector U = B.Velocity + FVector::CrossProduct(B.Spin, R);
					const double Into = FVector::DotProduct(U, N);
					if (Into >= 0.0)
					{
						continue;
					}
					Hardest = FMath::Max(Hardest, -Into);
					const double Stops = -(1.0 + (-Into > 70.0 ? What.Springs : 0.0)) * Into / Eases(N);
					Push(N * Stops);
					U = B.Velocity + FVector::CrossProduct(B.Spin, R);
					const FVector Slides = U - N * FVector::DotProduct(U, N);
					if (const double Fast = Slides.Size(); Fast > 0.5)
					{
						const FVector T = Slides / Fast;
						Push(T * -FMath::Min(0.55 * Stops, Fast / Eases(T)));
					}
				}
				B.At += N * FMath::Max(0.0, Deepest - 0.15) * 0.5;
			}
			B.At += B.Velocity * Each;
			B.Spin = B.Spin.GetClampedToMaxSize(30.0) * FMath::Exp(-(bTouches ? 1.6 : 0.15) * Each);
			if (const double Fast = B.Spin.Size(); Fast > 1.e-4)
			{
				B.Turn = (FQuat(B.Spin / Fast, Fast * Each) * B.Turn).GetNormalized();
			}
		}
		if (Sounds && !What.Sound.IsEmpty() && Hardest > 130.0 && Now - B.Heard > 0.6 && Said < 4)
		{
			B.Heard = Now;
			++Said;
			Sounds->PlayNear(FString::Printf(TEXT("%s_%d"), *What.Sound, Dice.RandRange(1, FMath::Max(What.Takes, 1))), B.At, What.Loud + FMath::Clamp(20.0 * FMath::LogX(10.0, Hardest / 450.0), -14.0, 2.0));
		}
		if (B.Heap > 0.f && bTouches && B.Turn.GetUpVector().Z < 0.55)
		{
			RunOut(B);
			B.Heap = 0.f;
		}
		B.Quiet = bTouches && B.Velocity.SizeSquared() < FMath::Square(9.0) && B.Spin.SizeSquared() < FMath::Square(0.5) ? B.Quiet + Dt : 0.0;
		if (B.Quiet > 0.3 || B.At.Z < -50000.0)
		{
			B.bRests = true;
			B.Velocity = B.Spin = FVector::ZeroVector;
		}
		C->UpdateInstanceTransform(B.Slot, FTransform(B.Turn, B.At - B.Turn.RotateVector(B.Middle)), true, false, true);
		Moved.Add(C);
	}
	for (UInstancedStaticMeshComponent* C : Moved)
	{
		C->MarkRenderStateDirty();
	}
}

// ---- Asked by the tests ----------------------------------------------------------------

bool UWowStreetHarm::NearestGoods(const FVector& To, const FString& Begins, FVector& Out)
{
	Look();
	double Near = UE_BIG_NUMBER;
	for (const FThing& T : Stalls)
	{
		if (const double D = FVector::DistSquared(T.At, To); !T.bGone && D < Near && T.Of.IsValid() && T.Of->GetStaticMesh()->GetName().StartsWith(Begins) && GetDefault<UWowStreetHarmSettings>()->Goods[T.Goods].Goes())
		{
			Near = D;
			Out = T.At;
		}
	}
	return Near < UE_BIG_NUMBER;
}

void UWowStreetHarm::TossedNow(int32& Out, int32& Still, int32& Heaped) const
{
	Out = Bodies.Num();
	Still = 0;
	for (const FBody& B : Bodies)
	{
		Still += B.bRests ? 1 : 0;
	}
	Heaped = Heaps.Num();
}

TArray<FVector> UWowStreetHarm::TossedAt() const
{
	TArray<FVector> Out;
	for (const FBody& B : Bodies)
	{
		Out.Add(B.At);
	}
	return Out;
}

int32 UWowStreetHarm::CarsStanding()
{
	Look();
	return Cars.Num() - CarsBurnt();
}

int32 UWowStreetHarm::CarsBurnt() const
{
	int32 N = 0;
	for (const FThing& T : Cars)
	{
		N += T.bGone ? 1 : 0;
	}
	return N;
}

bool UWowStreetHarm::NearestCar(const FVector& To, FVector& Out)
{
	Look();
	double Near = UE_BIG_NUMBER;
	for (const FThing& T : Cars)
	{
		if (const double D = FVector::DistSquared(T.At, To); !T.bGone && D < Near)
		{
			Near = D;
			Out = T.At;
		}
	}
	return Near < UE_BIG_NUMBER;
}

bool UWowStreetHarm::NearestStall(const FVector& To, FVector& Out)
{
	Look();
	double Near = UE_BIG_NUMBER;
	for (const FThing& T : Stalls)
	{
		if (const double D = FVector::DistSquared(T.At, To); !T.bGone && D < Near && !GetDefault<UWowStreetHarmSettings>()->Goods[T.Goods].Goes())
		{
			Near = D;
			Out = T.At;
		}
	}
	return Near < UE_BIG_NUMBER;
}

float UWowStreetHarm::NearestPiece(const FVector& To) const
{
	double Near = UE_BIG_NUMBER;
	for (const FPiece& P : Pieces)
	{
		Near = FMath::Min(Near, FVector::DistSquared(P.At, To));
	}
	return static_cast<float>(FMath::Sqrt(Near));
}

TArray<FVector> UWowStreetHarm::PiecesAt() const
{
	TArray<FVector> Out;
	for (const FPiece& P : Pieces)
	{
		Out.Add(P.At);
	}
	return Out;
}
