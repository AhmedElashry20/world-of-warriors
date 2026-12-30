#include "World/WowStreetHarm.h"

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

namespace
{
	const FName LooseShapes[] = {FName("loose_round"), FName("loose_long"), FName("loose_leaf")};
	constexpr int32 FiresLit = 3;          // so many burning cars at once throw their light round them
	constexpr double FireSeen = 16000.0;   // cm
	constexpr double SmokeSeen = 40000.0;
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
	Pieces.Reset();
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
	FlameShape = Ours<UStaticMesh>(TEXT("Meshes"), TEXT("flames"));
	for (TActorIterator<AActor> It(GetWorld()); It; ++It)
	{
		TInlineComponentArray<UInstancedStaticMeshComponent*> Parts(*It);
		for (UInstancedStaticMeshComponent* C : Parts)
		{
			// (The cars that pass by are only seen, and stop no bullet.)
			if (!C->GetStaticMesh() || C->GetCollisionEnabled() == ECollisionEnabled::NoCollision)
			{
				continue;
			}
			const FString Name = C->GetStaticMesh()->GetName();
			const bool bCar = How->Cars.ContainsByPredicate([&Name](const FString& Begins) { return Name.StartsWith(Begins); });
			const int32 Goods = bCar ? INDEX_NONE : How->Goods.IndexOfByPredicate([&Name](const FWowGoods& G) { return Name.StartsWith(G.Shape); });
			if (!bCar && Goods == INDEX_NONE)
			{
				continue;
			}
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
	GS->BurnCar(At);              // (every machine, this one first: Burnt)
	const FVector Middle = At + FVector(0.0, 0.0, 70.0);
	AWowThrowable::Harm(GetWorld(), Middle, By, FName(TEXT("car")), Host);
	AWowThrowable::Heard(GetWorld(), Middle);
	Blasted(Middle, By);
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
	if (FlameShape)
	{
		UInstancedStaticMeshComponent* Flames = NewObject<UInstancedStaticMeshComponent>(Holder(), NAME_None, RF_Transient);
		Flames->SetMobility(EComponentMobility::Movable);
		Flames->SetStaticMesh(FlameShape);
		Flames->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		Flames->SetCanEverAffectNavigation(false);
		Flames->SetCastShadow(false);
		Flames->bAffectDistanceFieldLighting = false;
		Flames->bAffectDynamicIndirectLighting = false;
		Flames->SetupAttachment(Holder()->GetRootComponent());
		Flames->RegisterComponent();
		// The engine, the seats and the boot.
		for (const FVector2D& Share : {FVector2D(-0.62, 0.0), FVector2D(-0.1, 0.3), FVector2D(0.05, -0.3), FVector2D(0.6, 0.05)})
		{
			const FVector Off(F->Half.X * Share.X, F->Half.Y * Share.Y, F->Half.Z * (FMath::Abs(Share.X) > 0.5 ? 0.85 : 0.7));
			Flames->AddInstance(FTransform(FQuat::Identity, T.At + F->Turn.RotateVector(Off), FVector(Dice.FRandRange(0.8f, 1.25f))), true);
		}
		F->Flames = Flames;
	}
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
	for (FThing& T : Stalls)
	{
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
		TArray<const FWowLooseKind*> Kinds;
		for (const FName& K : Goods.Kinds)
		{
			if (const FWowLooseKind* Found = How->Loose.FindByPredicate([K](const FWowLooseKind& L) { return L.Name == K; }))
			{
				Kinds.Add(Found);
			}
		}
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
	P.Turn = FQuat(Dice.VRand(), Dice.FRandRange(0.f, 6.28f));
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
	if (Seen())
	{
		StepFires(DeltaTime);
		StepPieces(DeltaTime);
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
		if (UInstancedStaticMeshComponent* Flames = F.Flames.Get())
		{
			Flames->SetVisibility(Burns > 0.02f && Far < SmokeSeen);
			Flames->SetCustomPrimitiveDataFloat(0, Burns);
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
		F.PuffDue = Now + (bGone ? FMath::Lerp(1.1, 0.24, Black) : F.Stage >= 2 ? 0.3 : 0.5) * (Far > 9000.0 ? 2.0 : 1.0);
		// (Looking along its own -X, as every shape of the streets does: the engine is there.)
		const FVector Out = bGone ? FVector(F.Half.X * Dice.FRandRange(-0.6f, 0.6f), F.Half.Y * Dice.FRandRange(-0.4f, 0.4f), F.Half.Z * 1.9) : FVector(-F.Half.X * 0.66, F.Half.Y * Dice.FRandRange(-0.3f, 0.3f), F.Half.Z * 1.2);
		Fx->CarSmoke(F.At + F.Turn.RotateVector(Out), Black, bGone ? 1.f : 0.45f);
	}
	for (int32 I = Lit; I < Lamps.Num(); ++I)
	{
		Lamps[I]->SetVisibility(false);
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
				const double Hop = P.Shape == 2 || -Into < 55.0 ? 0.0 : 0.32;
				P.Velocity = Along * (P.Shape == 2 ? 0.3 : FMath::Exp(-1.5 * Dt) * (Hop > 0.0 ? 0.82 : 1.0)) - Hit.ImpactNormal * Into * Hop;
				++P.Bounces;
			}
			To = Hit.ImpactPoint + Hit.ImpactNormal * P.Half * (P.Shape == 2 ? 0.2 : 0.92);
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
		if (!Axis.IsNearlyZero() && P.Shape != 2)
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

// ---- Asked by the tests ----------------------------------------------------------------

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
		if (const double D = FVector::DistSquared(T.At, To); !T.bGone && D < Near)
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
