#include "World/WowTownsfolk.h"

#include "Camera/PlayerCameraManager.h"
#include "Components/SceneComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/Character.h"
#include "GameFramework/PlayerController.h"
#include "Net/UnrealNetwork.h"
#include "NavigationPath.h"
#include "Misc/PackageName.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"
#include "World/WowCrowd.h"
#include "World/WowDoors.h"
#include "World/WowPigeons.h"
#include "World/WowShutters.h"

// ---- A spot ------------------------------------------------------------------------------

AWowTownSpot::AWowTownSpot()
{
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

// ---- The town ----------------------------------------------------------------------------------

AWowTownsfolk::AWowTownsfolk()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	bAlwaysRelevant = true;
	SetNetUpdateFrequency(10.f);  // (it changes ten times a second)
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	Crowd = CreateDefaultSubobject<UWowCrowd>(TEXT("Crowd"));
}

// What each of them is there for: those with a place of their own first, then the passers-by. One in
// twenty-five of these carries bread through the street, and one a tray of tea to the shops.
std::vector<Wow::People::Work> AWowTownsfolk::Works() const
{
	std::vector<Wow::People::Work> Out;
	for (int32 I = 0; I < Count; ++I)
	{
		Out.push_back(Posts.IsValidIndex(I) ? static_cast<Wow::People::Work>(FMath::Min<uint8>(Posts[I].Work, static_cast<uint8>(Wow::People::Work::Baker)))
			: I % 25 == 12 ? Wow::People::Work::Baker : I % 25 == 3 ? Wow::People::Work::Waiter : Wow::People::Work::Passing);
	}
	return Out;
}

// (The same on every machine: the map's name, not this machine's.)
uint64 AWowTownsfolk::Seed() const
{
	return Wow::Math::HashString(TCHAR_TO_UTF8(*City.ToLower())) + 17u;
}

int32 AWowTownsfolk::Outside() const
{
	int32 N = 0;
	for (const FWowTownsperson& P : Update.People)
	{
		N += P.Doing != static_cast<uint8>(Wow::Town::Doing::Inside);
	}
	return N;
}

TArray<FVector> AWowTownsfolk::Seen() const
{
	TArray<FVector> Out;
	for (const FWowTownsperson& P : Update.People)
	{
		if (P.Doing != static_cast<uint8>(Wow::Town::Doing::Inside))
		{
			Out.Add(P.Pos);
		}
	}
	return Out;
}

FString AWowTownsfolk::About(const FVector& At, double Within) const
{
	FString Out;
	for (size_t I = 0; Town && I < Town->People().size(); ++I)
	{
		const Wow::Town::Person& P = Town->People()[I];
		if (P.Now != Wow::Town::Doing::Inside && FVector::Dist2D(WowConvert::ToUnreal(P.Pos), At) < Within)
		{
			Out += FString::Printf(TEXT("[%d %.0f m off: does %d, %.1f m/s, fear %.0f, house %d, %d turns to go%s] "), static_cast<int32>(I), FVector::Dist2D(WowConvert::ToUnreal(P.Pos), At) / 100.0,
				static_cast<int32>(P.Now), P.Vel.Length(), P.Fear, P.Shelter, static_cast<int32>(P.Route.size()), P.bScared ? TEXT(", not turned yet") : TEXT(""));
		}
	}
	return Out;
}

void AWowTownsfolk::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowTownsfolk, Update);
}

void AWowTownsfolk::BeginPlay()
{
	Super::BeginPlay();
	if (City.IsEmpty())
	{
		City = FPackageName::GetShortName(UWorld::RemovePIEPrefix(GetOutermost()->GetName()));
	}
	if (HasAuthority())
	{
		const auto Spots = [](const TArray<FTransform>& From) {
			std::vector<Wow::Town::Spot> Out;
			for (const FTransform& T : From)
			{
				Out.push_back({WowConvert::ToRules(T.GetLocation()), WowConvert::YawToRules(T.Rotator().Yaw)});
			}
			return Out;
		};
		std::vector<Wow::Vec3> Ways;
		for (const FVector& S : Streets)
		{
			Ways.push_back(WowConvert::ToRules(S));
		}
		std::vector<Wow::Town::Spot> Shops = Spots(Stalls), Seats = Spots(Benches);
		for (TActorIterator<AWowTownSpot> It(GetWorld()); It; ++It)
		{
			const Wow::Town::Spot S{WowConvert::ToRules(It->GetActorLocation()), WowConvert::YawToRules(It->GetActorRotation().Yaw)};
			switch (It->Kind)
			{
			case EWowTownSpot::Stall:
				Shops.push_back(S);
				break;
			case EWowTownSpot::Bench:
				Seats.push_back(S);
				break;
			default:
				Ways.push_back(S.At);
				break;
			}
		}
		Town = MakeUnique<Wow::Town::Townsfolk>(Ways, Shops, Seats, Count, Seed());
		std::vector<Wow::Town::Post> Own;
		for (const FWowTownPost& P : Posts)
		{
			Own.push_back({{WowConvert::ToRules(P.At.GetLocation()), WowConvert::YawToRules(P.At.Rotator().Yaw)}, static_cast<Wow::Town::Doing>(FMath::Min<uint8>(P.Doing, static_cast<uint8>(Wow::Town::Doing::Chat)))});
		}
		Town->SetPosts(Own);
		Town->SetShelters(Spots(Doors));
		// Their ways on the level's navigation (straight where it has none).
		TWeakObjectPtr<AWowTownsfolk> Weak(this);
		Town->SetRouter([Weak](const Wow::Vec3& From, const Wow::Vec3& To) {
			std::vector<Wow::Vec3> Out;
			AWowTownsfolk* Self = Weak.Get();
			UNavigationSystemV1* Nav = Self ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(Self->GetWorld()) : nullptr;
			if (!Nav)
			{
				return Out;
			}
			UWorld* Here = Self->GetWorld();
			const auto Ways = [Here](const FVector& A, const FVector& B) -> UNavigationPath* {
				UNavigationPath* Path = UNavigationSystemV1::FindPathToLocationSynchronously(Here, A, B);
				return Path && Path->IsValid() && !Path->IsPartial() ? Path : nullptr;
			};
			// The ground a way from (or to) here begins at. A stall's keeper and a man in his chair are a step off the
			// ground one walks on, and what lies under them may be an island among the tables: then it is the nearest
			// place of the street that he sees over them.
			const auto Ground = [&](const FVector& P) {
				FNavLocation On;
				const FVector At = Nav->ProjectPointToNavigation(P, On, FVector(300.0, 300.0, 200.0)) ? On.Location : P;
				const FVector* Near = nullptr;
				double Best = 1.0e30;
				for (const FVector& S : Self->Streets)
				{
					const double D = FVector::Dist2D(S, P);
					if (D > 1000.0 || FMath::Abs(S.Z - P.Z) > 200.0 || D + 300.0 >= Best)
					{
						continue;
					}
					FHitResult Hit;
					const FVector Up(0.0, 0.0, 150.0);
					const bool bHid = Here->LineTraceSingleByObjectType(Hit, P + Up, S + Up, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects));
					if (const double Costs = D + (bHid ? 1500.0 : 0.0); Costs < Best)
					{
						Best = Costs;
						Near = &S;
					}
				}
				return !Near || Ways(At, *Near) ? At : *Near;
			};
			const FVector A = WowConvert::ToUnreal(From), B = WowConvert::ToUnreal(To);
			const FVector Start = Ground(A), End = Ground(B);
			if (UNavigationPath* Path = Ways(Start, End))
			{
				for (int32 I = FVector::Dist2D(Start, A) > 40.0 ? 0 : 1; I < Path->PathPoints.Num(); ++I)
				{
					Out.push_back(WowConvert::ToRules(Path->PathPoints[I]));
				}
				Out.push_back(To);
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
		People[I].Yaw = FRotator::CompressAxisToByte(WowConvert::YawToUnreal(P.Yaw));
		People[I].Speed = static_cast<uint8>(FMath::Clamp(FMath::RoundToInt32(P.Vel.Length() * 50.0), 0, 255));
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
			// (As many steps as the time that has gone by: at five frames a second they still run, not wade.)
			const int32 Steps = FMath::Clamp(FMath::CeilToInt32(-SendLeft / SendEvery + 1.0e-6), 1, StepsMost);
			SendLeft = FMath::Max(SendLeft + Steps * SendEvery, 0.0);
			// Keep clear of the players.
			std::vector<Wow::Vec3> Others;
			for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
			{
				if (It->IsAlive())
				{
					Others.push_back(WowConvert::ToRules(It->GetActorLocation()));
				}
			}
			AWowDoors* Houses = AWowDoors::Of(GetWorld());
			for (int32 Step = 0; Step < Steps; ++Step)
			{
				Town->Tick(SendEvery, Others);
				// (Whoever is on his way into a house, or out of one, opens its door. Who only walks by leaves it.)
				for (const Wow::Town::Person& P : Town->People())
				{
					if (Houses && P.bIndoors && P.Now != Wow::Town::Doing::Inside && P.Vel.Length() > 0.3)
					{
						Houses->LetIn(WowConvert::ToUnreal(P.Pos), WowConvert::DirToUnreal(P.Vel));
					}
				}
			}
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

double AWowTownsfolk::FeelGround(int32 Man, const FVector& At, Wow::Town::Doing Doing, float DeltaSeconds)
{
	if (Feet.Num() <= Man)
	{
		Feet.SetNum(Man + 1);
	}
	FFeet& F = Feet[Man];
	F.Left -= DeltaSeconds;
	if (F.Left <= 0.f)
	{
		// (In turns; who is far is seen no better for it. Nobody is put on a table or down a stair.)
		const APlayerController* Player = GetWorld()->GetFirstPlayerController();
		const bool bNear = Player && Player->PlayerCameraManager && FVector::DistSquared(Player->PlayerCameraManager->GetCameraLocation(), At) < FMath::Square(6000.0);
		F.Left = bNear ? FMath::FRandRange(0.12f, 0.2f) : 1.f;
		FHitResult Hit;
		const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowWalker), false, this);
		const bool bHit = bNear && Doing != Wow::Town::Doing::Sit
			&& GetWorld()->LineTraceSingleByObjectType(Hit, At + FVector(0.0, 0.0, 45.0), At - FVector(0.0, 0.0, 45.0), FCollisionObjectQueryParams(ECC_WorldStatic), Params);
		const double Off = bHit ? Hit.ImpactPoint.Z - At.Z : 0.0;
		F.To = FMath::Abs(Off) < 30.0 ? static_cast<float>(Off) : 0.f;
	}
	F.Now = FMath::FInterpTo(F.Now, F.To, DeltaSeconds, 9.f);
	return F.Now;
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
	if (!bDressed)
	{
		bDressed = true;
		const std::vector<Wow::People::Work> Each = Works();
		Crowd->Dress(Wow::People::Dress(Wow::People::CityOf(TCHAR_TO_UTF8(*City)), Each, Seed()), Each);
	}
	for (int32 I = 0; I < Now.Num() && I < Crowd->Num(); ++I)
	{
		const FWowTownsperson& From = A->People.IsValidIndex(I) ? A->People[I] : Now[I];
		const FWowTownsperson& To = Now[I];
		// (The height is the server's: its ways run on the navigation, a hand's breadth over the paving.)
		FVector At = FMath::Lerp(FVector(From.Pos), FVector(To.Pos), static_cast<double>(T));
		At.Z += FeelGround(I, At, static_cast<Wow::Town::Doing>(To.Doing), DeltaSeconds);
		const float Yaw = static_cast<float>(FRotator::DecompressAxisFromByte(From.Yaw) + FRotator::NormalizeAxis(FRotator::DecompressAxisFromByte(To.Yaw) - FRotator::DecompressAxisFromByte(From.Yaw)) * T);
		Crowd->Place(I, At, Yaw, FMath::Lerp(static_cast<float>(From.Speed), static_cast<float>(To.Speed), T) * 2.f, static_cast<Wow::Town::Doing>(To.Doing));
	}
}

void AWowTownsfolk::HeardShot(UWorld* World, const FVector& From)
{
	if (!World)
	{
		return;
	}
	AWowPigeons::Startle(World, From, Wow::Flocks::Shot);
	AWowShutters::HeardShot(World, From);
	for (TActorIterator<AWowTownsfolk> It(World); It; ++It)
	{
		if (It->HasAuthority() && It->Town)
		{
			It->Town->HearShot(WowConvert::ToRules(From));
		}
	}
}
