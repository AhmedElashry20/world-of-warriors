#include "World/WowStrongpoint.h"

#include "Components/SceneComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "NavigationPath.h"
#include "NavigationSystem.h"
#include "World/WowPlayArea.h"

namespace
{
	// Made by Tools/import_modes.py; without them the place is there, and has no mast.
	const TCHAR* MastPath = TEXT("/Game/Modes/SM_Mast.SM_Mast");
	const TCHAR* ClothPath = TEXT("/Game/Modes/SM_Flag.SM_Flag");
	constexpr float FlagFoot = 210.f;        // cm the flag's top is off the ground when it is down
	constexpr float HoldRaise = 0.28f;   // of the mast a second, where nobody tells how far the hold is
}

const FName AWowStrongpoint::Dressing(TEXT("ModeDressing"));

AWowStrongpoint::AWowStrongpoint()
{
	PrimaryActorTick.bCanEverTick = true;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Middle"));
}

void AWowStrongpoint::BeginPlay()
{
	Super::BeginPlay();
	// A mast is only for eyes.
	SetActorTickEnabled(GetNetMode() != NM_DedicatedServer);
}

TArray<AWowStrongpoint*> AWowStrongpoint::All(const UWorld* World)
{
	TArray<AWowStrongpoint*> Out;
	for (TActorIterator<AWowStrongpoint> It(World); It; ++It)
	{
		Out.Add(*It);
	}
	if (const AWowPlayArea* Place = AWowPlayArea::In(World))
	{
		const FVector2D From = Place->StartsOf(0);
		const FVector2D Way = Place->StartsOf(1) - From;
		Out.Sort([&](const AWowStrongpoint& A, const AWowStrongpoint& B) {
			return FVector2D::DotProduct(FVector2D(A.GetActorLocation()) - From, Way) < FVector2D::DotProduct(FVector2D(B.GetActorLocation()) - From, Way);
		});
	}
	return Out;
}

TArray<AWowStrongpoint*> AWowStrongpoint::Of(UWorld* World, EFor What, const TArray<FVector2D>& Shares)
{
	TArray<AWowStrongpoint*> Out;
	for (AWowStrongpoint* S : All(World))
	{
		if (S->NumberFor(What) >= 0)
		{
			Out.Add(S);
		}
	}
	Out.Sort([What](const AWowStrongpoint& A, const AWowStrongpoint& B) { return A.NumberFor(What) < B.NumberFor(What); });
	const AWowPlayArea* Place = AWowPlayArea::In(World);
	if (Out.Num() > 0 || World->GetNetMode() == NM_Client)
	{
		return Out;
	}
	// None in the level: plain ones, on the open street nearest each share of the way.
	const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
	FVector2D From(-9000.0, 0.0);
	FVector2D To(9000.0, 0.0);
	if (Place)
	{
		From = Place->StartsOf(0);
		To = Place->StartsOf(1);
	}
	const FVector2D Way = To - From;
	const FVector2D Across = FVector2D(-Way.Y, Way.X).GetSafeNormal();
	for (int32 I = 0; I < Shares.Num(); ++I)
	{
		const FVector2D Want = From + Way * Shares[I].X + Across * Shares[I].Y * 100.0;
		const FVector2D On = Place ? Place->OnStreet(Want) : Want;
		FVector At(On, Place ? Place->Landmark.Z : 0.0);
		FNavLocation Found;
		if (Nav && Nav->ProjectPointToNavigation(At, Found, FVector(800.0, 800.0, 1500.0)))
		{
			At = Found.Location;
		}
		FActorSpawnParameters Params;
		Params.ObjectFlags |= RF_Transient;
		if (AWowStrongpoint* S = World->SpawnActor<AWowStrongpoint>(At, FRotator::ZeroRotator, Params))
		{
			(What == EFor::Flags ? S->FlagNo : (What == EFor::Zones ? S->ZoneNo : S->FrontNo)) = I;
			S->FindWays();
			Out.Add(S);
		}
	}
	return Out;
}

FVector AWowStrongpoint::GroundAt(const UObject* Context, const FVector& At, double Reach)
{
	const UWorld* World = GEngine->GetWorldFromContextObject(Context, EGetWorldErrorMode::ReturnNull);
	const UNavigationSystemV1* Nav = World ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(World) : nullptr;
	FNavLocation On;
	return Nav && Nav->ProjectPointToNavigation(At, On, FVector(Reach, Reach, 600.0)) ? On.Location : At;
}

TArray<FVector> AWowStrongpoint::WayTo(const UObject* Context, const FVector& From, const FVector& To)
{
	TArray<FVector> Out;
	UWorld* World = GEngine->GetWorldFromContextObject(Context, EGetWorldErrorMode::ReturnNull);
	UNavigationSystemV1* Nav = World ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(World) : nullptr;
	const ANavigationData* Data = Nav ? Nav->GetDefaultNavDataInstance() : nullptr;
	FNavLocation A;
	FNavLocation B;
	if (Data && Nav->ProjectPointToNavigation(From, A, FVector(300.0, 300.0, 600.0)) && Nav->ProjectPointToNavigation(To, B, FVector(200.0, 200.0, 600.0)))
	{
		const FPathFindingResult Path = Nav->FindPathSync(FPathFindingQuery(nullptr, *Data, A.Location, B.Location));
		if (Path.IsSuccessful() && !Path.IsPartial())
		{
			for (const FNavPathPoint& P : Path.Path->GetPathPoints())
			{
				Out.Add(P.Location);
			}
		}
	}
	return Out;
}

void AWowStrongpoint::ClearAway(UWorld* World)
{
	for (TActorIterator<AActor> It(World); It; ++It)
	{
		if (It->ActorHasTag(Dressing))
		{
			It->SetActorHiddenInGame(true);
			It->SetActorEnableCollision(false);
		}
	}
}

void AWowStrongpoint::FindWays()
{
	Ways.Reset();
	UWorld* World = GetWorld();
	UNavigationSystemV1* Nav = World ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(World) : nullptr;
	const ANavigationData* Data = Nav ? Nav->GetDefaultNavDataInstance() : nullptr;
	if (!Data)
	{
		return;
	}
	// Round it at 21 m: the points a man walks in from without going round half the quarter. Neighbours are
	// one way; its middle is kept.
	constexpr int32 N = 32;
	constexpr double Far = 2100.0;
	const FVector Here = GetActorLocation();
	TArray<TOptional<FVector>> Open;
	Open.SetNum(N);
	int32 First = -1;
	for (int32 K = 0; K < N; ++K)
	{
		FNavLocation On;
		const FVector Want = Here + FRotator(0.0, 360.0 * K / N, 0.0).Vector() * Far;
		if (!Nav->ProjectPointToNavigation(Want, On, FVector(150.0, 150.0, 400.0)))
		{
			First = First < 0 ? K : First;
			continue;
		}
		const FPathFindingQuery Query(this, *Data, On.Location, Here);
		const FPathFindingResult Path = Nav->FindPathSync(Query);
		if (Path.IsSuccessful() && !Path.IsPartial() && Path.Path->GetLength() < Far * 1.35)
		{
			Open[K] = On.Location;
		}
		else
		{
			First = First < 0 ? K : First;
		}
	}
	if (First < 0)
	{
		// Open all round: from the four sides.
		for (int32 K = 0; K < N; K += N / 4)
		{
			Ways.Add(Open[K].GetValue());
		}
		return;
	}
	TArray<FVector> Run;
	for (int32 I = 1; I <= N; ++I)
	{
		const int32 K = (First + I) % N;
		if (Open[K].IsSet())
		{
			Run.Add(Open[K].GetValue());
		}
		if ((!Open[K].IsSet() || I == N) && Run.Num() > 0)
		{
			// (A very wide one, a square's side, is watched as two.)
			if (Run.Num() > 9)
			{
				Ways.Add(Run[Run.Num() / 4]);
				Ways.Add(Run[Run.Num() * 3 / 4]);
			}
			else
			{
				Ways.Add(Run[Run.Num() / 2]);
			}
			Run.Reset();
		}
	}
}

bool AWowStrongpoint::Held(const AWowGameState& GS, int32& Side, float& Height) const
{
	const auto Here = [this](const FVector& P) { return FVector::DistSquared2D(P, GetActorLocation()) < FMath::Square(250.0); };
	for (const FWowFlagState& F : GS.Flags)
	{
		if (Here(F.Position))
		{
			Side = FMath::Abs(F.Progress) < 0.02f ? -1 : (F.Progress < 0.f ? 0 : 1);
			Height = FMath::Abs(F.Progress);
			return true;
		}
	}
	if (GS.HardpointRadius > 0.f && (Here(GS.HardpointCentre) || (Here(GS.HardpointNext) && GS.HardpointClock <= 20.f)))
	{
		// Nobody says how far a hold here is: it goes up while one side alone is in it and down when none is.
		const int32 H = Here(GS.HardpointCentre) ? GS.HardpointHolder : -1;
		Side = H == 0 || H == 1 ? H : -1;
		Height = -1.f;
		return true;
	}
	return false;
}

void AWowStrongpoint::Raise()
{
	UStaticMesh* MastMesh = LoadObject<UStaticMesh>(nullptr, MastPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	UStaticMesh* ClothMesh = LoadObject<UStaticMesh>(nullptr, ClothPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (!MastMesh || !ClothMesh)
	{
		SetActorTickEnabled(false);
		return;
	}
	const auto Make = [this](UStaticMesh* Mesh, float Cull) {
		UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(this);
		C->SetStaticMesh(Mesh);
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C->SetCanEverAffectNavigation(false);
		C->SetupAttachment(RootComponent);
		C->LDMaxDrawDistance = Cull;
		C->SetCachedMaxDrawDistance(Cull);
		C->RegisterComponent();
		return C;
	};
	Mast = Make(MastMesh, 30000.f);
	Cloth = Make(ClothMesh, 25000.f);
	Look = Cloth->CreateDynamicMaterialInstance(0);
	Cloth->SetVisibility(false);
}

void AWowStrongpoint::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	int32 Side = -1;
	float Height = 0.f;
	const bool bUsed = GS && Held(*GS, Side, Height);
	if (!Mast)
	{
		if (!bUsed)
		{
			SetActorTickInterval(0.5f);
			return;
		}
		Raise();
		if (!Mast)
		{
			return;
		}
	}
	SetActorTickInterval(bUsed ? 0.f : 0.5f);
	Mast->SetVisibility(bUsed);
	if (!bUsed)
	{
		Cloth->SetVisibility(false);
		Shown = -1;
		Up = 0.f;
		return;
	}
	if (Height >= 0.f)
	{
		// (The server's number comes a few times a second: followed smoothly.)
		if (Side != Shown && Up < 0.06f)
		{
			Shown = Side;
		}
		const float To = Side == Shown ? Height : 0.f;
		Up = FMath::FInterpConstantTo(Up, To, DeltaSeconds, 0.6f);
	}
	else
	{
		if (Side >= 0 && Side != Shown && Up < 0.02f)
		{
			Shown = Side;
		}
		// (Contested or left: it stays where it is a moment, then comes down slowly.)
		const bool bOurs = Side >= 0 && Side == Shown;
		Up = FMath::FInterpConstantTo(Up, bOurs ? 1.f : 0.f, DeltaSeconds, bOurs ? HoldRaise : HoldRaise * 0.6f);
	}
	Cloth->SetVisibility(Shown >= 0 && Up > 0.01f);
	if (Shown < 0)
	{
		return;
	}
	// Out along the wind; the harder it blows the straighter it stands.
	static const Wow::Balance Rules;
	const Wow::Vec2 Air = GS->WindNow(Rules);
	const double Speed = Air.Length();
	const FVector Way = WowConvert::GroundToUnreal(Air);
	const float Straight = static_cast<float>(FMath::Clamp(0.35 + Speed / 9.0, 0.35, 1.0));
	WindNow = FMath::FInterpTo(WindNow, Straight, DeltaSeconds, 0.5f);
	const float Yaw = Speed > 0.05 ? static_cast<float>(Way.Rotation().Yaw) : 35.f;
	Cloth->SetRelativeRotation(FRotator(0.f, Yaw + 7.f * FMath::Sin(GetWorld()->GetTimeSeconds() * 0.37f), 0.f));
	Cloth->SetRelativeLocation(FVector(0.f, 0.f, FMath::Lerp(FlagFoot, static_cast<float>(MastHeight) - 12.f, Up)));
	if (Look)
	{
		Look->SetScalarParameterValue(TEXT("Side"), static_cast<float>(Shown));
		Look->SetScalarParameterValue(TEXT("Wind"), WindNow);
	}
}
