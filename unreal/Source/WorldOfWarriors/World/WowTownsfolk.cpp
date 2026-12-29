#include "World/WowTownsfolk.h"

#include "Components/SceneComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/Character.h"
#include "Net/UnrealNetwork.h"
#include "NavigationPath.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"

// ---- A spot and a view -----------------------------------------------------------------------

AWowTownSpot::AWowTownSpot()
{
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

AWowTownspersonView::AWowTownspersonView()
{
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	// (Not replicated: the town's actor sends them all; each machine draws its own.)
}

// ---- The town ----------------------------------------------------------------------------------

AWowTownsfolk::AWowTownsfolk()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	bAlwaysRelevant = true;
	SetNetUpdateFrequency(10.f);  // (it changes ten times a second)
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

void AWowTownsfolk::EndPlay(const EEndPlayReason::Type Reason)
{
	for (AWowTownspersonView* V : Views)
	{
		if (V)
		{
			V->Destroy();
		}
	}
	Views.Reset();
	Super::EndPlay(Reason);
}

void AWowTownsfolk::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowTownsfolk, Update);
}

void AWowTownsfolk::BeginPlay()
{
	Super::BeginPlay();
	if (HasAuthority())
	{
		std::vector<Wow::Vec3> Streets;
		std::vector<Wow::Town::Spot> Stalls;
		std::vector<Wow::Town::Spot> Benches;
		for (TActorIterator<AWowTownSpot> It(GetWorld()); It; ++It)
		{
			const Wow::Town::Spot S{WowConvert::ToRules(It->GetActorLocation()), WowConvert::YawToRules(It->GetActorRotation().Yaw)};
			switch (It->Kind)
			{
			case EWowTownSpot::Stall:
				Stalls.push_back(S);
				break;
			case EWowTownSpot::Bench:
				Benches.push_back(S);
				break;
			default:
				Streets.push_back(S.At);
				break;
			}
		}
		Town = MakeUnique<Wow::Town::Townsfolk>(Streets, Stalls, Benches, Count, Wow::Math::HashString(TCHAR_TO_UTF8(*GetName())));
		// Their ways on the level's navigation (straight where it has none).
		TWeakObjectPtr<AWowTownsfolk> Weak(this);
		Town->SetRouter([Weak](const Wow::Vec3& From, const Wow::Vec3& To) {
			std::vector<Wow::Vec3> Out;
			AWowTownsfolk* Self = Weak.Get();
			UNavigationPath* Path = Self ? UNavigationSystemV1::FindPathToLocationSynchronously(Self->GetWorld(), WowConvert::ToUnreal(From), WowConvert::ToUnreal(To)) : nullptr;
			if (Path && Path->IsValid())
			{
				for (int32 I = 1; I < Path->PathPoints.Num(); ++I)
				{
					Out.push_back(WowConvert::ToRules(Path->PathPoints[I]));
				}
			}
			return Out;
		});
		Publish();
	}
}

void AWowTownsfolk::Publish()
{
	TArray<FWowTownsperson>& People = Update.People;
	People.SetNum(static_cast<int32>(Town->People().size()));
	for (int32 I = 0; I < People.Num(); ++I)
	{
		const Wow::Town::Person& P = Town->People()[static_cast<size_t>(I)];
		People[I].Pos = WowConvert::ToUnreal(P.Pos);
		People[I].Yaw = static_cast<float>(WowConvert::YawToUnreal(P.Yaw));
		People[I].Speed = static_cast<float>(P.Vel.Length() * 100.0);
		People[I].Doing = static_cast<uint8>(P.Now);
	}
	Update.Time = static_cast<float>(GetWorld()->GetTimeSeconds());
	if (GetNetMode() != NM_DedicatedServer)
	{
		OnRep_People();  // (a listen host draws them too)
	}
}

void AWowTownsfolk::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (HasAuthority() && Town)
	{
		SendLeft -= DeltaSeconds;
		if (SendLeft <= 0.0)
		{
			SendLeft += SendEvery;
			SendLeft = FMath::Max(SendLeft, 0.0);
			// Keep clear of the players.
			std::vector<Wow::Vec3> Others;
			for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
			{
				if (It->IsAlive())
				{
					Others.push_back(WowConvert::ToRules(It->GetActorLocation()));
				}
			}
			Town->Tick(SendEvery, Others);
			Publish();
		}
	}
	if (GetNetMode() != NM_DedicatedServer)
	{
		Draw(DeltaSeconds);
	}
}

void AWowTownsfolk::OnRep_People()
{
	if (!Samples.IsEmpty() && Update.Time <= Samples.Last().Time)
	{
		return;  // (an old one)
	}
	if (Samples.IsEmpty())
	{
		Render = Update.Time - Behind;
	}
	Samples.Add(Update);
	while (Samples.Num() > 4)
	{
		Samples.RemoveAt(0);
	}
}

void AWowTownsfolk::Draw(float DeltaSeconds)
{
	if (Samples.IsEmpty())
	{
		return;
	}
	// The time drawn: Behind the newest update, eased toward it (a jump after a long gap).
	const double Latest = Samples.Last().Time;
	Render += DeltaSeconds;
	if (FMath::Abs(Render - (Latest - Behind)) > 0.3)
	{
		Render = Latest - Behind;
	}
	else
	{
		Render = FMath::Lerp(Render, Latest - Behind, 1.0 - FMath::Exp(-2.0 * DeltaSeconds));
	}
	const FWowTownUpdate* A = &Samples[0];
	const FWowTownUpdate* B = &Samples.Last();
	for (int32 I = 0; I + 1 < Samples.Num(); ++I)
	{
		if (Samples[I + 1].Time >= Render)
		{
			A = &Samples[I];
			B = &Samples[I + 1];
			break;
		}
	}
	const double Span = B->Time - A->Time;
	const float T = Span > 1e-4 ? static_cast<float>(FMath::Clamp((Render - A->Time) / Span, 0.0, 1.0)) : 1.f;
	const TArray<FWowTownsperson>& Now = B->People;
	// One view per person (made the first time, on this machine only).
	while (Views.Num() < Now.Num())
	{
		FActorSpawnParameters Params;
		Params.Owner = this;
		Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
		AWowTownspersonView* V = GetWorld()->SpawnActor<AWowTownspersonView>(ViewClass ? *ViewClass : AWowTownspersonView::StaticClass(), Params);
		if (!V)
		{
			return;
		}
		V->Index = Views.Num();
		Views.Add(V);
	}
	for (int32 I = 0; I < Now.Num() && I < Views.Num(); ++I)
	{
		AWowTownspersonView* V = Views[I];
		const FWowTownsperson& From = A->People.IsValidIndex(I) ? A->People[I] : Now[I];
		const FWowTownsperson& To = Now[I];
		// (The height is the server's: its ways run on the ground.)
		const FVector At = FMath::Lerp(FVector(From.Pos), FVector(To.Pos), static_cast<double>(T));
		const float Yaw = FMath::Lerp(FRotator(0.0, From.Yaw, 0.0), FRotator(0.0, To.Yaw, 0.0), T).Yaw;
		V->SetActorLocationAndRotation(At, FRotator(0.0, Yaw, 0.0));
		V->Speed = FMath::Lerp(From.Speed, To.Speed, T);
		V->Doing = To.Doing;
	}
}

void AWowTownsfolk::HeardShot(UWorld* World, const FVector& From)
{
	if (!World)
	{
		return;
	}
	for (TActorIterator<AWowTownsfolk> It(World); It; ++It)
	{
		if (It->HasAuthority() && It->Town)
		{
			It->Town->HearShot(WowConvert::ToRules(From));
		}
	}
}
