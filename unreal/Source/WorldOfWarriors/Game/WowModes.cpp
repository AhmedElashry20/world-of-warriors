#include "Game/WowModes.h"

#include "Combat/WowLootSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Misc/Crc.h"
#include "EngineUtils.h"
#include "Engine/GameInstance.h"
#include "Game/WowBackendSubsystem.h"
#include "Game/WowGameState.h"
#include "GameFramework/GameSession.h"
#include "GameFramework/PlayerStart.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowDrop.h"
#include "Rules/WowLifeState.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowCaravan.h"
#include "AI/WowBotController.h"
#include "AI/WowOpenGround.h"
#include "Survival/WowInteractable.h"
#include "NavigationSystem.h"
#include "Rules/WowTraining.h"
#include "Survival/WowAnimal.h"
#include "World/WowLivingNpc.h"
#include "World/WowPlayArea.h"
#include "World/WowPlane.h"
#include "WorldOfWarriors.h"

namespace
{
	// The ground's height (cm) where the match is played: under the first player start (a trace
	// down to the static world; without one, a capsule's half height under the start).
	double GroundHeight(UWorld* World)
	{
		if (TActorIterator<APlayerStart> It(World); It)
		{
			const FVector From = It->GetActorLocation();
			FHitResult Hit;
			if (World->LineTraceSingleByObjectType(Hit, From, From - FVector(0.0, 0.0, 1000.0),
					FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
			{
				return Hit.ImpactPoint.Z;
			}
			return From.Z - 90.0;
		}
		return 0.0;
	}

	// A rules' place on the ground there: on a hill each place has its own height (`FloorZ`: a map's that
	// lists no streets).
	FVector OnGround(const UWorld* World, const Wow::Vec2& P, double FloorZ)
	{
		const FVector At = WowConvert::GroundToUnreal(P, FloorZ);
		const AWowPlayArea* Place = AWowPlayArea::In(World);
		return Place ? FVector(At.X, At.Y, Place->GroundAt(FVector2D(At), FloorZ)) : At;
	}
}

// ---- Combat operation ----------------------------------------------------------------------

AWowCombatOpGameMode::AWowCombatOpGameMode()
{
	bBotsDress = true;
	// Rounds end by the last team standing (or the circle); the limit is out of reach.
	ScoreLimit = 1000;
	TimeLimit = 1200.f;
	// The boarding at most.
	Warmup = static_cast<float>(BoardingTime);
	// (Everyone for himself or his own from the drop on: no two sides with a home to come back to.)
	bSquadPlay = false;
	// Each match its own air: now and then a sandstorm.
	WeatherSeed = -1;
	bChooseWeapons = false;  // (long guns are found)
	ModeKey = FName(TEXT("mode.op"));
	OrderKey = FName(TEXT("brief.op"));
}

void AWowCombatOpGameMode::StripGuns(AWowCharacter* Soldier) const
{
	// Everyone starts with the pistol only; long guns are found.
	UWowWeaponComponent* W = Soldier ? Soldier->GetWeapon() : nullptr;
	if (Wow::Loadout* L = W ? W->GetLoadout() : nullptr)
	{
		L->StripPrimary();
		W->Changed();
	}
}

void AWowCombatOpGameMode::TakeArea()
{
	if (const AWowPlayArea* Place = AWowPlayArea::In(GetWorld()))
	{
		const Wow::Rect Part = Wow::Objective::PartOf(WowConvert::AreaToRules<Wow::Rect>(Place->Box()), TeamSize * 2, Match ? Match->Round : 1);
		FightArea = FBox2D(ForceInit);
		FightArea += FVector2D(WowConvert::GroundToUnreal({Part.X, Part.Y}, 0.0));
		FightArea += FVector2D(WowConvert::GroundToUnreal({Part.X + Part.W, Part.Y + Part.H}, 0.0));
	}
}

void AWowCombatOpGameMode::OnPlayStarted()
{
	const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
	TakeArea();
	Zone = MakeUnique<Wow::ShrinkingZone>(WowConvert::AreaToRules<Wow::Rect>(FightArea), static_cast<uint64>(Match->Round) * 104729u + 7u);
	PlayBegan = GetWorld()->GetTimeSeconds();
	AWowCharacter* Any = nullptr;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		if (It->IsAlive() && It->GetController())
		{
			StripGuns(*It);
			Any = Any ? Any : *It;
		}
	}
	if (bDropFromPlane && Any)
	{
		StartPlane();
	}
	UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>();
	if (!Loot || !Any)
	{
		return;
	}
	Loot->Clear();
	const uint64 Seed = static_cast<uint64>(Match->Round) * 7919u + 1u;
	TArray<FVector> Spots;
	for (TActorIterator<AActor> It(GetWorld()); It; ++It)
	{
		if (It->ActorHasTag(LootSpotTag))
		{
			Spots.Add(It->GetActorLocation());
		}
	}
	if (Place)
	{
		Spots.Append(Place->Loot.FilterByPredicate([this](const FVector& At) { return FightArea.IsInside(FVector2D(At)); }));
		// (More places than things: which of them are filled is the round's, not the list's first ones.)
		FRandomStream Deal(Match->Round * 7907 + 13);
		for (int32 I = Spots.Num() - 1; I > 0; --I)
		{
			Spots.Swap(I, Deal.RandRange(0, I));
		}
	}
	const bool bFound = Spots.IsEmpty();
	if (bFound)
	{
		Spots = FindSpots(Seed);
	}
	TArray<FName> Guns = LootGuns;
	if (Guns.IsEmpty() && Any->GetWeapon())
	{
		Guns = Any->GetWeapon()->GetRowNames();
	}
	const double Parts = FightArea.GetArea() / FMath::Square(Wow::Objective::PartLeast * 100.0);
	Loot->FillSpots(Spots, Seed, Guns, Any, FMath::Clamp(FMath::RoundToInt(Wow::Loot::LootMax * Parts), Wow::Loot::LootMax, Wow::Loot::LootWide));
	UE_LOG(LogWow, Log, TEXT("operation: round %d, %d places of loot%s"), Match->Round, Spots.Num(), bFound ? TEXT(" (found)") : TEXT(""));
}

TArray<FVector> AWowCombatOpGameMode::FindSpots(uint64 Seed) const
{
	TArray<FVector> Out;
	UWorld* World = GetWorld();
	const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
	if (!Nav)
	{
		return Out;
	}
	Wow::Math::Random R(Wow::Math::Mix(Seed));
	const FVector2D Size = FightArea.GetSize();
	const int32 Want = FMath::Clamp(FMath::RoundToInt(Size.X * Size.Y / 10000.0 / FMath::Max(LootSpread, 50.f)), 60, Wow::Loot::LootMax);
	const FCollisionObjectQueryParams Ground(FCollisionObjectQueryParams::AllStaticObjects);
	for (int32 Try = 0; Try < Want * 12 && Out.Num() < Want; ++Try)
	{
		const FVector2D Flat(R.Range(FightArea.Min.X, FightArea.Max.X), R.Range(FightArea.Min.Y, FightArea.Max.Y));
		FNavLocation On;
		if (!Nav->ProjectPointToNavigation(OnGround(GetWorld(), WowConvert::GroundToRules(FVector(Flat, 0.0)), AreaGround) + FVector(0.0, 0.0, 100.0), On, FVector(600.0, 600.0, 1500.0)))
		{
			continue;
		}
		FVector At = On.Location;
		// Two in three by a wall: what people leave lies at the foot of a house.
		if (Try % 3 != 0)
		{
			double Nearest = 700.0;
			FVector Beside = At;
			for (int32 K = 0; K < 8; ++K)
			{
				const FVector Way = FRotator(0.0, 45.0 * K, 0.0).Vector();
				FHitResult Hit;
				if (World->LineTraceSingleByObjectType(Hit, At + FVector(0.0, 0.0, 90.0), At + FVector(0.0, 0.0, 90.0) + Way * Nearest, Ground) && FMath::Abs(Hit.ImpactNormal.Z) < 0.3)
				{
					Nearest = FMath::Max(Hit.Distance, 1.0f);
					Beside = At + Way * FMath::Max(0.0, Nearest - 75.0);
				}
			}
			At = Beside;
		}
		// On the ground itself (the mesh floats a little over it), in the open air above.
		FHitResult Floor;
		if (!World->LineTraceSingleByObjectType(Floor, At + FVector(0.0, 0.0, 80.0), At - FVector(0.0, 0.0, 120.0), Ground) || Floor.ImpactNormal.Z < 0.8)
		{
			continue;
		}
		At = Floor.ImpactPoint;
		if (!FightArea.IsInside(FVector2D(At)) || Out.ContainsByPredicate([&At](const FVector& O) { return FVector::DistSquared2D(O, At) < FMath::Square(350.0); }))
		{
			continue;
		}
		Out.Add(At);
	}
	return Out;
}

// Whether the whole of it is clear of whatever stands there: the towers of today are higher than it flies.
static bool IsClear(const UWorld& World, const Wow::Drop::Flight& F)
{
	// (Its wings are 20 m each way: as much again to spare, and the height of a house over and under.)
	const FCollisionShape Room = FCollisionShape::MakeBox(FVector(1700.0, 4500.0, 1500.0));
	const FCollisionObjectQueryParams Standing(ECC_WorldStatic);
	for (double S = -Wow::Drop::Approach; S <= F.Duration + Wow::Drop::FlyOff; S += 1.0)
	{
		const Wow::Drop::PlanePose P = F.PoseAt(S);
		const FQuat Way = WowConvert::DirToUnreal(P.Velocity).GetSafeNormal2D().ToOrientationQuat();
		if (World.OverlapAnyTestByObjectType(WowConvert::ToUnreal(P.At), Way, Standing, Room))
		{
			return false;
		}
	}
	return true;
}

Wow::Drop::Flight AWowCombatOpGameMode::FlightOfRound(uint64 Seed) const
{
	// The round's own line; where a tower stands in it, the first of the next ones that goes between them;
	// and only where none does, higher.
	constexpr int32 Lines = 48, Floors = 16;
	constexpr double Up = 40.0;
	const Wow::Rect Area = WowConvert::AreaToRules<Wow::Rect>(FightArea);
	const double Ground = AreaGround / 100.0;
	for (int32 H = 0; H < Floors; ++H)
	{
		for (int32 K = 0; K < Lines; ++K)
		{
			const Wow::Drop::Flight F = Wow::Drop::Flight::For(Area, Ground + Up * H, Seed + static_cast<uint64>(K) * 6151u);
			if (IsClear(*GetWorld(), F))
			{
				UE_LOG(LogWow, Log, TEXT("The plane's line: number %d, %.0f m over the ground"), K, Wow::Drop::Height + Up * H);
				return F;
			}
		}
	}
	UE_LOG(LogWow, Warning, TEXT("No line over this ground is clear of what stands on it"));
	return Wow::Drop::Flight::For(Area, Ground, Seed);
}

AWowPlane* AWowCombatOpGameMode::PlaneOfRound()
{
	const int32 Round = Match ? Match->Round : 1;
	if (Plane.IsValid() && PlaneRound == Round)
	{
		return Plane.Get();
	}
	if (AWowPlane* Old = Plane.Get())
	{
		Old->Destroy();
	}
	PlaneRound = Round;
	AboardFor = 0.0;
	TakeArea();
	// (Over hills it keeps its height off the highest of them.)
	const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
	AreaGround = GroundHeight(GetWorld());
	AreaGround = Place ? Place->GroundForPlane(FightArea, AreaGround) : AreaGround;
	const uint64 Seed = static_cast<uint64>(Round) * 15485863u + 3u;
	const Wow::Drop::Flight F = FlightOfRound(Seed);
	// The strip lies out behind where the plane will come from, a little across its line.
	const FVector Line = WowConvert::DirToUnreal(F.Velocity).GetSafeNormal2D();
	const FVector2D Mid = FightArea.GetCenter();
	const FVector Strip = FVector(Mid, AreaGround + StripHigh + Wow::Drop::Hold::Sill * 100.0) - Line * StripFar;
	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AWowPlane* New = GetWorld()->SpawnActor<AWowPlane>(AWowPlane::StaticClass(), Strip, FRotator::ZeroRotator, Params);
	if (New)
	{
		New->Prepare(F, Strip, static_cast<float>(Line.Rotation().Yaw - 32.0 * F.Turn));
	}
	Plane = New;
	return New;
}

void AWowCombatOpGameMode::RestartPlayer(AController* NewPlayer)
{
	Super::RestartPlayer(NewPlayer);
	if (bDropFromPlane && Match && NewPlayer && NewPlayer->GetPawn())
	{
		Board(NewPlayer);
	}
}

void AWowCombatOpGameMode::Board(AController* C)
{
	AWowCharacter* Soldier = C->GetPawn<AWowCharacter>();
	UWowMovementComponent* Move = Soldier ? Cast<UWowMovementComponent>(Soldier->GetCharacterMovement()) : nullptr;
	const bool bWarm = Match->CurrentPhase == Wow::TeamMatch::Phase::Warmup;
	AWowPlane* On = bWarm ? PlaneOfRound() : Plane.Get();
	if (!Move || !On || (!bWarm && On->Seconds() > 0.0))
	{
		return;
	}
	StripGuns(Soldier);
	const FRotator Ahead(0.0, On->GetActorRotation().Yaw, 0.0);
	Soldier->SetActorRotation(Ahead);
	const int32 Seat = On->SeatOf(Soldier);
	Move->StartDrop(On, bWarm ? Wow::Drop::Hold::Queue(On->OrderOf(Soldier)) : Wow::Drop::Hold::Seat(Seat));
	C->SetControlRotation(Ahead);
	if (APlayerController* PC = Cast<APlayerController>(C))
	{
		PC->ClientSetRotation(Ahead, true);
	}
}

void AWowCombatOpGameMode::StartPlane()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	AWowPlane* On = PlaneOfRound();
	if (!GS || !On)
	{
		return;
	}
	GS->PlaneStart = On->Roll();
	GS->PlaneFrom = On->GetSortie().From;
	GS->PlaneVelocity = On->GetSortie().Velocity;
	GS->PlaneDuration = On->GetSortie().Duration;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		UWowMovementComponent* Move = Cast<UWowMovementComponent>(It->GetCharacterMovement());
		if (!It->IsAlive() || !It->GetController() || !Move)
		{
			continue;
		}
		const bool bIn = Move->DropPhase() == Wow::Drop::Phase::Plane
			&& On->ToHold(It->GetActorLocation()).Z < Wow::Drop::Hold::Hinge - 0.2;
		if (!bIn)
		{
			Move->StartDrop(On, Wow::Drop::Hold::Seat(On->SeatOf(*It)));
		}
	}
	UE_LOG(LogWow, Log, TEXT("operation: the plane rolls, over the area in %.1f s, across it in %.1f s"), Wow::Drop::RollTime + Wow::Drop::Approach, GS->PlaneDuration);
}

void AWowCombatOpGameMode::Tick(float DeltaSeconds)
{
	// The boarding ends as soon as all are in the hold and still for a moment.
	if (bDropFromPlane && Match && Match->CurrentPhase == Wow::TeamMatch::Phase::Warmup && Plane.IsValid())
	{
		// (The players in their seats already: the commander has said enough.)
		if (Plane->AllAboard(true))
		{
			Plane->MoveOut();
		}
		AboardFor = Plane->AllAboard(false) ? AboardFor + DeltaSeconds : 0.0;
		if (AboardFor > 2.5)
		{
			Match->Clock = 0.0;
		}
	}
	Super::Tick(DeltaSeconds);
}

void AWowCombatOpGameMode::TickPlane()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	AWowPlane* On = Plane.Get();
	if (!GS || !On || GS->PlaneDuration <= 0.f)
	{
		return;
	}
	const double Left = On->GetSortie().Duration - On->Seconds();
	if (On->Seconds() > 0.0 && Left < 5.0)
	{
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			UWowMovementComponent* Move = Cast<UWowMovementComponent>(It->GetCharacterMovement());
			if (Move && Move->DropPhase() == Wow::Drop::Phase::Plane)
			{
				// The last of them run for it; at the area's edge it is out, wherever it stands.
				if (Left <= 0.0)
				{
					Move->LeavePlane();
				}
				else
				{
					Move->RunOut();
				}
			}
		}
	}
	// The plane flies off and is gone.
	if (On->Leg() == AWowPlane::ELeg::Gone)
	{
		GS->PlaneDuration = 0.f;
		// (Seen going, by those still in the air.)
		On->SetLifeSpan(40.f);
		Plane = nullptr;
	}
}

AWowCombatOpGameMode::FFour AWowCombatOpGameMode::FourOf(const AController* Bot) const
{
	constexpr int32 Size = 4;
	FFour Out;
	const AWowPlayerState* Mine = Bot ? Bot->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!Mine || !GameState)
	{
		return Out;
	}
	// Players first, in the order they came; the bots after them, in theirs.
	const auto Key = [](const AWowPlayerState* P) { return P->MatchId >= 0 ? P->MatchId : 1000000 - P->MatchId; };
	const auto Before = [&](int32 Of) {
		int32 N = 0;
		for (const APlayerState* P : GameState->PlayerArray)
		{
			const AWowPlayerState* O = ::Cast<AWowPlayerState>(P);
			N += O && O->Team == Mine->Team && Key(O) < Of ? 1 : 0;
		}
		return N;
	};
	const int32 Rank = Before(Key(Mine));
	int32 Sides[2] = {0, 0};
	for (const APlayerState* P : GameState->PlayerArray)
	{
		const AWowPlayerState* O = ::Cast<AWowPlayerState>(P);
		if (O && (O->Team == 0 || O->Team == 1))
		{
			++Sides[O->Team];
		}
	}
	Out.Of = 2 * FMath::Max(1, FMath::DivideAndRoundUp(FMath::Max(Sides[0], Sides[1]), Size));
	Out.Man = Rank % Size;
	Out.Number = Rank / Size * 2 + (Mine->Team == 1 ? 1 : 0);
	for (const APlayerState* P : GameState->PlayerArray)
	{
		const AWowPlayerState* O = ::Cast<AWowPlayerState>(P);
		if (!O || O == Mine || O->Team != Mine->Team || O->MatchId < 0 || Before(Key(O)) / Size != Rank / Size)
		{
			continue;
		}
		const AWowCharacter* Him = O->GetPawn<AWowCharacter>();
		// (One whose body stands aside from the match leads nobody.)
		if (Him && Him->IsPlayerControlled() && Him->IsAlive() && !Him->IsKnocked() && Him->GetCharacterMovement()->MovementMode != MOVE_None)
		{
			Out.Lead = Him;
			break;
		}
	}
	return Out;
}

const AWowCharacter* AWowCombatOpGameMode::BotLead(const AController* Bot) const
{
	return FourOf(Bot).Lead;
}

bool AWowCombatOpGameMode::BotLands(const AController* Bot, Wow::Vec2& Out) const
{
	if (!Zone)
	{
		return false;
	}
	const FFour Four = FourOf(Bot);
	const double Around = Four.Man * 1.7 + Four.Number;
	const Wow::Vec2 Aside{std::cos(Around) * 11.0, std::sin(Around) * 11.0};
	if (Four.Lead)
	{
		// (By his shadow on the ground, in steps: a place is looked for anew only when he has gone on.)
		const Wow::Vec2 Him = WowConvert::GroundToRules(Four.Lead->GetActorLocation());
		Out = Wow::Vec2{std::round(Him.X / 12.0) * 12.0, std::round(Him.Y / 12.0) * 12.0} + Aside;
		return true;
	}
	// Each four has its own part of the ground, those of the two sides by turns round the middle: time to find a gun.
	const double Turn = Wow::Math::Tau * (static_cast<double>(Four.Number) / Four.Of + 0.381966 * PlaneRound);
	const double Ring = Zone->Radius * (0.5 + 0.06 * (Four.Number % 3));
	Out = Zone->Centre + Wow::Vec2{std::cos(Turn), std::sin(Turn)} * Ring + Aside;
	const Wow::Rect& All = Zone->Ground();
	Out.X = FMath::Clamp(Out.X, All.X + 30.0, All.X + All.W - 30.0);
	Out.Y = FMath::Clamp(Out.Y, All.Y + 30.0, All.Y + All.H - 30.0);
	return true;
}

const AWowPickup* AWowCombatOpGameMode::BotFetches(const AController* Bot, TFunctionRef<bool(const AWowPickup&)> May) const
{
	const AWowCharacter* Body = Bot ? Bot->GetPawn<AWowCharacter>() : nullptr;
	const UWowWeaponComponent* W = Body ? Body->GetWeapon() : nullptr;
	const Wow::Loadout* L = W ? W->GetLoadout() : nullptr;
	const UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>();
	// (Out in the harm of the circle the circle comes first.)
	if (!Zone || !L || !Loot || Match->CurrentPhase != Wow::TeamMatch::Phase::Playing || !Zone->Contains(WowConvert::GroundToRules(Body->GetActorLocation())))
	{
		return nullptr;
	}
	// (One who keeps with a player does not go far from him for it.)
	const AWowCharacter* Lead = FourOf(Bot).Lead;
	const double Leash = L->PrimaryEmpty() ? 7000.0 : 2600.0;
	const auto Inside = [&](const AWowPickup& P) {
		return Zone->Contains(WowConvert::GroundToRules(P.GetActorLocation())) && (!Lead || FVector::Dist2D(P.GetActorLocation(), Lead->GetActorLocation()) < Leash) && May(P);
	};
	const bool bEarly = GetWorld()->GetTimeSeconds() - PlayBegan < 190.0;
	if (L->PrimaryEmpty())
	{
		return Loot->Wanted(Body, true, 15000.0, Inside);
	}
	return Loot->Wanted(Body, false, bEarly ? 4500.0 : 1100.0, Inside);
}

bool AWowCombatOpGameMode::BotGoal(const AController* Bot, FVector& Out) const
{
	const AWowCharacter* Body = Bot ? Bot->GetPawn<AWowCharacter>() : nullptr;
	if (!Zone || !Body || !Bot->GetPlayerState<AWowPlayerState>() || Match->CurrentPhase != Wow::TeamMatch::Phase::Playing)
	{
		return false;
	}
	const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
	const FFour Four = FourOf(Bot);
	const double Around = Four.Man * 1.7 + Four.Number;
	const Wow::Vec2 Aside{std::cos(Around), std::sin(Around)};
	FNavLocation On;
	if (Four.Lead && !Wow::Drop::InAir(Four.Lead->DropPhase()) && Zone->Contains(WowConvert::GroundToRules(Four.Lead->GetActorLocation())))
	{
		// With him, each on a side of his own.
		Out = WowConvert::GroundToUnreal(WowConvert::GroundToRules(Four.Lead->GetActorLocation()) + Aside * 6.0, Four.Lead->FeetLocation().Z);
		if (Nav && Nav->ProjectPointToNavigation(Out, On, FVector(450.0, 450.0, 260.0)))
		{
			Out = On.Location;
		}
		else if (Nav && Nav->ProjectPointToNavigation(OnGround(GetWorld(), WowConvert::GroundToRules(Out), AreaGround) + FVector(0.0, 0.0, 100.0), On, FVector(1200.0, 1200.0, 2000.0)))
		{
			Out = On.Location;  // (he is on a roof: below it)
		}
		return true;
	}
	// A place for the four in the circle to come, another every so often: they meet others.
	const int32 Turn = static_cast<int32>((GetWorld()->GetTimeSeconds() + 11.0 * Four.Number) / 42.0);
	const double Reach = FMath::Max(Zone->NextRadius * 0.9, 6.0);
	const Wow::Vec2 Spot = Wow::Objective::SpotIn(Zone->NextCentre, Reach, Four.Number * 5 + Turn * 3) + Aside * FMath::Min(5.0, Zone->NextRadius * 0.4);
	Out = WowConvert::GroundToUnreal(Spot, Body->GetActorLocation().Z);
	if (Nav && Nav->ProjectPointToNavigation(OnGround(GetWorld(), Spot, AreaGround) + FVector(0.0, 0.0, 100.0), On, FVector(1200.0, 1200.0, 2000.0)))
	{
		Out = On.Location;
	}
	return true;
}

bool AWowCombatOpGameMode::MateStands(const AWowCharacter* Soldier) const
{
	const AWowPlayerState* Mine = Soldier ? Soldier->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!Mine || !Match || Match->CurrentPhase != Wow::TeamMatch::Phase::Playing)
	{
		return false;
	}
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		if (*It != Soldier && It->IsAlive() && !It->IsKnocked() && PS && PS->Team == Mine->Team)
		{
			return true;
		}
	}
	return false;
}

void AWowCombatOpGameMode::OnSoldierKnocked(AWowCharacter* Soldier)
{
	// Nobody of his side left on his feet: they are out, all who are down.
	if (MateStands(Soldier) || (Soldier && Soldier->IsAlive() && !Soldier->IsKnocked()))
	{
		return;
	}
	const AWowPlayerState* Mine = Soldier ? Soldier->GetPlayerState<AWowPlayerState>() : nullptr;
	TArray<AWowCharacter*> Down;
	for (TActorIterator<AWowCharacter> It(GetWorld()); Mine && It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		if (It->IsAlive() && It->IsKnocked() && PS && PS->Team == Mine->Team && It->GetVitals())
		{
			Down.Add(*It);
		}
	}
	for (AWowCharacter* C : Down)
	{
		if (C->IsAlive())
		{
			C->GetVitals()->GiveUp();
		}
	}
}

void AWowCombatOpGameMode::OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With)
{
	// Loot drops for whoever comes by (PROJECT_NOTES.md section 4: combat operations).
	if (AWowCharacter* Fallen = Victim ? Victim->GetPawn<AWowCharacter>() : nullptr)
	{
		if (UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>())
		{
			Loot->DropAll(Fallen);
		}
	}
	Super::OnSoldierKilled(Victim, Killer, bHead, With);
	// (The last one standing gone: those who lie waiting for him are out too.)
	OnSoldierKnocked(Victim ? Victim->GetPawn<AWowCharacter>() : nullptr);
}

void AWowCombatOpGameMode::TickPlay(float DeltaSeconds)
{
	if (!Zone)
	{
		return;
	}
	TickPlane();
	// The first wait runs from the last landing: nobody aboard, falling or under a canopy.
	bool bInAir = false, bAboard = false;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		if (It->IsAlive() && It->GetController())
		{
			bInAir |= Wow::Drop::InAir(It->DropPhase());
			bAboard |= It->DropPhase() == Wow::Drop::Phase::Plane;
		}
	}
	// (Whoever is caught somewhere does not keep everybody waiting.)
	AirSince = bInAir && !bAboard ? AirSince + DeltaSeconds : 0.0;
	bInAir &= AirSince < Wow::Drop::HoldMost;
	if (AWowGameState* GS = GetGameState<AWowGameState>())
	{
		GS->bZoneHeld = bInAir;
	}
	if (!bInAir)
	{
		Zone->Tick(DeltaSeconds);
	}
	// Outside the circle hurts (armour does not help); who is left standing on each side.
	// (Not aboard, falling or under a parachute: the circle counts from the ground, as PUBG's.)
	int32 Alive[2] = {0, 0};
	TArray<AWowCharacter*> Outside;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		AWowCharacter* C = *It;
		if (!C->IsAlive() || C->ActorHasTag(AWowPlane::ChiefTag))
		{
			continue;
		}
		const AWowPlayerState* PS = C->GetPlayerState<AWowPlayerState>();
		if (PS && PS->Team >= 0 && PS->Team < 2)
		{
			++Alive[PS->Team];
		}
		if (!Wow::Drop::InAir(C->DropPhase()) && !Zone->Contains(WowConvert::GroundToRules(C->GetActorLocation())))
		{
			Outside.Add(C);
		}
	}
	for (AWowCharacter* C : Outside)
	{
		if (UWowVitalsComponent* V = C->GetVitals())
		{
			V->ApplyDamage(static_cast<float>(Zone->DamagePerSecond() * DeltaSeconds), false, false, nullptr, FName(TEXT("zone")));
		}
	}
	if (Alive[0] == 0 || Alive[1] == 0)
	{
		Match->EndRound(Alive[0] > 0 ? 0 : (Alive[1] > 0 ? 1 : Wow::TeamMatch::Draw));
	}
}

void AWowCombatOpGameMode::SyncModeState()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS || !Zone)
	{
		return;
	}
	GS->ZoneState = static_cast<int32>(Zone->CurrentState);
	GS->ZoneClock = static_cast<float>(Zone->Clock);
	GS->ZoneCentre = WowConvert::GroundToUnreal(Zone->Centre);
	GS->ZoneRadius = static_cast<float>(Zone->Radius * 100.0);
	GS->ZoneNextCentre = WowConvert::GroundToUnreal(Zone->NextCentre);
	GS->ZoneNextRadius = static_cast<float>(Zone->NextRadius * 100.0);
}

// ---- Life mode ---------------------------------------------------------------------------------

namespace
{
	FString NewId(const TCHAR* Kind)
	{
		return FString::Printf(TEXT("%s:%s"), Kind, *FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower());
	}
}

AWowLifeGameMode::AWowLifeGameMode()
{
	// A world, not a match: no score to reach, no clock to run out, no bots filling teams.
	ScoreLimit = 1000000000;
	TimeLimit = 1.0e9f;
	// One world's weather, the same on every server (by the shared calendar).
	WeatherSeed = 7;
	bChooseWeapons = false;  // (what he owns he carries)
	bBots = false;
	bSquadPlay = false;
}

void AWowLifeGameMode::InitGameState()
{
	Super::InitGameState();
	if (AWowGameState* GS = GetGameState<AWowGameState>())
	{
		GS->bWorld = true;
		GS->CalendarSeconds = WorldCalendarNow() - GS->GetServerWorldTimeSeconds();
	}
}

void AWowLifeGameMode::BeginPlay()
{
	Super::BeginPlay();
	GetGameState<AWowGameState>()->OnRep_World();
	if (UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr)
	{
		Backend->OnSettled.AddUObject(this, &AWowLifeGameMode::OnEntrySettled);
	}
}

bool AWowLifeGameMode::CanDamage(AController* /*Shooter*/, AController* /*Victim*/) const
{
	const AWowGameState* GS = GetGameState<AWowGameState>();
	return GS && GS->Phase == EWowMatchPhase::Playing;
}

bool AWowLifeGameMode::IsTrainingTarget(AController* Attacker, AActor* Target) const
{
	if (Cast<AWowAnimal>(Target))
	{
		return true;
	}
	const AWowCharacter* Body = Cast<AWowCharacter>(Target);
	return Attacker && Body && Body->IsAlive() && !Body->IsAsleep() && Cast<AWowBotController>(Body->GetController()) != nullptr;
}

FString AWowLifeGameMode::CharacterIdOf(const AController* C)
{
	const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!PS)
	{
		return FString();
	}
	return !PS->CharacterId.IsEmpty() ? PS->CharacterId : (PS->Record.IsSet() ? PS->Record->Id : FString());
}

FString AWowLifeGameMode::KeyOf(const AController* C)
{
	// Only players have a character here (raiders and other bots keep nothing).
	if (!Cast<APlayerController>(C))
	{
		return FString();
	}
	const FString Id = CharacterIdOf(C);
	if (!Id.IsEmpty())
	{
		return TEXT("char:") + Id;
	}
	const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!PS)
	{
		return FString();
	}
	// A guest with no online identity (development without an online subsystem): this connection's
	// own number, never its name (two guests called the same must not share a body); such a guest is
	// a stranger again after a reconnect.
	const FUniqueNetIdRepl& Net = PS->GetUniqueId();
	return Net.IsValid() ? TEXT("net:") + Net->ToString() : FString::Printf(TEXT("conn:%d"), PS->GetPlayerId());
}

APawn* AWowLifeGameMode::BodyOf(const FString& Key) const
{
	for (FConstControllerIterator It = GetWorld()->GetControllerIterator(); It; ++It)
	{
		if (const AController* C = It->Get())
		{
			if (KeyOf(C) == Key)
			{
				return C->GetPawn();
			}
		}
	}
	return nullptr;
}

FString AWowLifeGameMode::KeyOfLane(const FString& Lane)
{
	return Lane.StartsWith(TEXT("items:")) ? TEXT("char:") + Lane.RightChop(6) : Lane;
}

void AWowLifeGameMode::KeepGear(const AController* C)
{
	const AWowCharacter* Body = C ? C->GetPawn<AWowCharacter>() : nullptr;
	const FString Key = KeyOf(C);
	if (!Body || !Body->GetVitals() || Key.IsEmpty())
	{
		return;
	}
	SyncSupplies(C);
	KeepBody(Key, CharacterIdOf(C), Body);
}

bool AWowLifeGameMode::Leave(AController* C)
{
	AWowCharacter* Body = C ? C->GetPawn<AWowCharacter>() : nullptr;
	const FString Key = KeyOf(C);
	EndLinger(Key);  // an older one, should there be (before this body is kept: this one is newer)
	KeepGear(C);
	FKeep* K = Kept.Find(Key);
	if (!Body || !K || !Body->IsAlive())
	{
		return false;
	}
	K->bVitals = true;
	K->bSaveDue = true;  // its state saved now (it may join another server next)
	Lingering.Add(Key, FLinger{Body, GetWorld()->GetTimeSeconds() + LingerSeconds});
	C->UnPossess();
	// Unpossessed, it still falls, sinks and swims.
	if (UCharacterMovementComponent* Move = Body->GetCharacterMovement())
	{
		Move->bRunPhysicsWithNoController = true;
	}
	return true;
}

AWowCharacter* AWowLifeGameMode::AnyBodyOf(const FString& Key) const
{
	if (AWowCharacter* Controlled = Cast<AWowCharacter>(BodyOf(Key)))
	{
		return Controlled;
	}
	const FLinger* L = Lingering.Find(Key);
	return L ? L->Body.Get() : nullptr;
}

void AWowLifeGameMode::PostLogin(APlayerController* NewPlayer)
{
	// The same character joining again here (a dropped connection not yet timed out, a second
	// client): the newest wins. The old one leaves first, its body kept for this one to take back.
	const FString Key = KeyOf(NewPlayer);
	if (!CharacterIdOf(NewPlayer).IsEmpty())
	{
		TArray<APlayerController*> Older;
		for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
		{
			APlayerController* Other = It->Get();
			if (Other && Other != NewPlayer && KeyOf(Other) == Key)
			{
				Older.Add(Other);
			}
		}
		for (APlayerController* Old : Older)
		{
			Leave(Old);
			if (GameSession)
			{
				GameSession->KickPlayer(Old, FText::FromStringTable(FName(TEXT("WowStrings")), TEXT("kick.replaced")));
			}
		}
		FKeep& K = Kept.FindOrAdd(Key);
		K.CharacterId = CharacterIdOf(NewPlayer);
		K.ClaimAt = 0.0;  // claim it for this server now
	}
	Super::PostLogin(NewPlayer);
}

void AWowLifeGameMode::Respawn(AController* C)
{
	const AWowCharacter* Body = C ? Cast<AWowCharacter>(C->GetPawn()) : nullptr;
	if (Body && Body->IsAlive())
	{
		return;
	}
	Super::Respawn(C);
}

bool AWowLifeGameMode::CanRespawn(AController* C) const
{
	return Cast<APlayerController>(C) != nullptr;
}

bool AWowLifeGameMode::BotGoal(const AController* Bot, FVector& Out) const
{
	// A clear's raider holds its place.
	if (const FString* Holder = ClearRaiderOf.Find(Bot))
	{
		const FClearLive* Live = Clears.Find(*Holder);
		if (Live)
		{
			Out = Live->Place;
			return true;
		}
		return false;
	}
	// A raider goes for its caravan.
	const FString* Key = RaiderOf.Find(Bot);
	const FEscortLive* Live = Key ? Escorts.Find(*Key) : nullptr;
	const AWowCaravan* Caravan = Live ? Live->Caravan.Get() : nullptr;
	if (!Caravan)
	{
		return false;
	}
	Out = Caravan->GetActorLocation();
	return true;
}

bool AWowLifeGameMode::BotMayTarget(const AController* Bot, const AWowCharacter* Other) const
{
	// A clear's raider fights the one sent for it, whoever shot at it, and whoever comes near its place.
	if (const FString* Holder = ClearRaiderOf.Find(Bot))
	{
		if (!Other || !Cast<APlayerController>(Other->GetController()))
		{
			return false;
		}
		if (KeyOf(Other->GetController()) == *Holder)
		{
			return true;
		}
		if (const AWowBotController* Raider = Cast<AWowBotController>(Bot); Raider && Raider->HurtBy(Other->GetController(), 20.0))
		{
			return true;
		}
		const FClearLive* Live = Clears.Find(*Holder);
		return Live && FVector::Dist(Live->Place, Other->GetActorLocation()) <= RaiderInterest;
	}
	const FString* Key = RaiderOf.Find(Bot);
	if (!Key)
	{
		return true;  // not a raider
	}
	if (!Other || !Cast<APlayerController>(Other->GetController()))
	{
		return false;
	}
	if (KeyOf(Other->GetController()) == *Key)
	{
		return true;  // the escort
	}
	// Whoever shot at it lately, from wherever.
	if (const AWowBotController* Raider = Cast<AWowBotController>(Bot))
	{
		if (Raider->HurtBy(Other->GetController(), 20.0))
		{
			return true;
		}
	}
	const FEscortLive* Live = Escorts.Find(*Key);
	const AWowCaravan* Caravan = Live ? Live->Caravan.Get() : nullptr;
	return Caravan && FVector::Dist(Caravan->GetActorLocation(), Other->GetActorLocation()) <= RaiderInterest;
}

void AWowLifeGameMode::ToastTo(const FString& Key, const TCHAR* Toast, int32 Number) const
{
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
	{
		if (AWowPlayerController* PC = Cast<AWowPlayerController>(It->Get()))
		{
			if (KeyOf(PC) == Key)
			{
				PC->ClientToast(Toast, NAME_None, Number);
			}
		}
	}
}

FString AWowLifeGameMode::OnEscortStart(AWowCharacter* Who, const Wow::Escort::Def& Def)
{
	const AController* C = Who ? Who->GetController() : nullptr;
	const FString Key = KeyOf(C);
	if (Key.IsEmpty() || !Who->IsAlive())
	{
		return FString();
	}
	FKeep* Had = Kept.Find(Key);
	if (Had && Had->Escort.Active())
	{
		return TEXT("toast.escort_busy");
	}
	EndEscort(Key);  // the last one's leftovers (its caravan, its raiders) go now
	AWowCaravanRoute* Route = AWowCaravanRoute::Find(GetWorld(), FName(UTF8_TO_TCHAR(Def.Route.c_str())));
	if (!Route || !CaravanClass)
	{
		UE_LOG(LogTemp, Warning, TEXT("Life: escort %s has no route '%s' in the level or no CaravanClass"),
			UTF8_TO_TCHAR(Def.Id.c_str()), UTF8_TO_TCHAR(Def.Route.c_str()));
		return TEXT("toast.escort_unavailable");
	}
	FKeep& K = Kept.FindOrAdd(Key);
	const UWowVitalsComponent* V = Who->GetVitals();
	const Wow::Escort::Event E = K.Escort.Start(Def, Route->LengthMetres(), V ? V->GameDay() : 0, Who->Rules());
	if (E.R != Wow::Escort::Result::Started)
	{
		return UTF8_TO_TCHAR(E.Key.c_str());
	}
	FVector Forward;
	const FVector Start = Route->At(0.0, &Forward);
	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AWowCaravan* Caravan = GetWorld()->SpawnActor<AWowCaravan>(CaravanClass, Start, FRotator(0.0, Forward.Rotation().Yaw, 0.0), Params);
	if (!Caravan)
	{
		K.Escort.Abandon();
		return TEXT("toast.escort_unavailable");
	}
	FEscortLive Live;
	Live.Caravan = Caravan;
	Live.Route = Route;
	Escorts.Add(Key, Live);
	K.bChangedSinceClaim = true;
	return UTF8_TO_TCHAR(E.Key.c_str());
}

void AWowLifeGameMode::SpawnRaiders(const FString& Key, int32 Count, int32 Wave)
{
	FEscortLive* Live = Escorts.Find(Key);
	FKeep* K = Kept.Find(Key);
	AWowCaravanRoute* Route = Live ? Live->Route.Get() : nullptr;
	if (!Live || !K || !Route)
	{
		return;
	}
	// Ahead of the caravan and off to one side of the way (the side changes wave to wave).
	FVector Forward;
	const FVector Ahead = Route->At(FMath::Min(K->Escort.Length(), K->Escort.Along() + 45.0), &Forward);
	const FVector Side = FVector::CrossProduct(Forward, FVector::UpVector).GetSafeNormal() * (Wave % 2 == 0 ? 2500.0 : -2500.0);
	// Not more than so many raiders on the server at once.
	Count = FMath::Min(Count, MaxRaiders - RaiderOf.Num() - ClearRaiderOf.Num());
	for (int32 I = 0; I < Count; ++I)
	{
		FActorSpawnParameters Params;
		Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
		AWowBotController* Bot = GetWorld()->SpawnActor<AWowBotController>(BotControllerClass ? *BotControllerClass : AWowBotController::StaticClass(), Params);
		if (!Bot)
		{
			continue;
		}
		if (AWowPlayerState* PS = Bot->GetPlayerState<AWowPlayerState>())
		{
			PS->Team = RaiderTeam;
			PS->SetPlayerName(TEXT("RAIDER"));
		}
		// On walkable ground there (the navigation mesh: never a tree's crown or a roof's ridge to fall
		// from), else traced down from above; facing the way.
		FVector Spot = Ahead + Side + Forward * (static_cast<double>(I) * 250.0);
		FNavLocation OnNav;
		UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
		FHitResult Ground;
		if (Nav && Nav->ProjectPointToNavigation(Spot, OnNav, FVector(600.0, 600.0, 3000.0)))
		{
			Spot = OnNav.Location;
		}
		else if (GetWorld()->LineTraceSingleByObjectType(Ground, Spot + FVector(0.0, 0.0, 3000.0), Spot - FVector(0.0, 0.0, 3000.0),
					 FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			Spot = Ground.ImpactPoint;
		}
		Spot.Z += 100.0;
		const FRotator Facing(0.0, (-Side).Rotation().Yaw, 0.0);
		Bot->SetControlRotation(Facing);
		APawn* Body = SpawnDefaultPawnAtTransform(Bot, FTransform(Facing, Spot));
		if (!Body)
		{
			Bot->Destroy();
			continue;
		}
		Bot->Possess(Body);
		SetPlayerDefaults(Body);
		Live->Raiders.Add(Bot);
		RaiderOf.Add(Bot, Key);
	}
}

void AWowLifeGameMode::EndEscort(const FString& Key)
{
	FEscortLive Live;
	if (!Escorts.RemoveAndCopyValue(Key, Live))
	{
		return;
	}
	if (AWowCharacter* Body = AnyBodyOf(Key))
	{
		if (UWowVitalsComponent* Its = Body->GetVitals())
		{
			Its->SetEscort(-1.f, 0.f, false);
		}
	}
	if (AWowCaravan* Caravan = Live.Caravan.Get())
	{
		Caravan->Destroy();
	}
	for (const TWeakObjectPtr<AController>& R : Live.Raiders)
	{
		if (AController* Bot = R.Get())
		{
			RaiderOf.Remove(Bot);
			if (APawn* Body = Bot->GetPawn())
			{
				Body->Destroy();
			}
			Bot->Destroy();
		}
	}
	for (auto It = RaiderOf.CreateIterator(); It; ++It)
	{
		if (It.Value() == Key)
		{
			It.RemoveCurrent();
		}
	}
}

void AWowLifeGameMode::StepEscorts(float DeltaSeconds)
{
	const double Now = GetWorld()->GetTimeSeconds();
	TArray<FString> Keys;
	Escorts.GetKeys(Keys);
	for (const FString& Key : Keys)
	{
		FEscortLive* Live = Escorts.Find(Key);
		FKeep* K = Kept.Find(Key);
		AWowCaravan* Caravan = Live ? Live->Caravan.Get() : nullptr;
		AWowCaravanRoute* Route = Live ? Live->Route.Get() : nullptr;
		AWowCharacter* Body = Cast<AWowCharacter>(BodyOf(Key));  // its player's (a body left behind does not escort)
		UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
		if (!Live || !K)
		{
			EndEscort(Key);
			continue;
		}
		Wow::Escort::Run& Run = K->Escort;
		if (!Run.Active() || !Caravan || !Route)
		{
			if (Run.Active())
			{
				const std::string Was = Run.Definition().Id;
				Run.Abandon();
				ToastTo(Key, TEXT("toast.escort_lost"));
				LivingOutcome(Key, K->Living.EscortEnded(Was, false));
			}
			// Over: the caravan stands a while, the raiders go with it.
			if (Live->EndAt < 0.0)
			{
				Live->EndAt = Now + 15.0;
				// Stopped where it is (the clients' reckoning must not run it on).
				if (Caravan)
				{
					Caravan->Halt();
				}
				// (On any body of its: one a logout left behind may be taken back.)
				if (AWowCharacter* Any = AnyBodyOf(Key))
				{
					if (UWowVitalsComponent* Its = Any->GetVitals())
					{
						Its->SetEscort(-1.f, 0.f, false);
					}
				}
			}
			if (Now >= Live->EndAt)
			{
				EndEscort(Key);
			}
			continue;
		}
		const Wow::Escort::Def& D = Run.Definition();
		const bool bAlive = Body && Body->IsAlive();
		const double Dist = Body ? FVector::Dist(Body->GetActorLocation(), Caravan->GetActorLocation()) / 100.0 : TNumericLimits<double>::Max();
		int32 Near = 0;
		for (const TWeakObjectPtr<AController>& R : Live->Raiders)
		{
			const AWowCharacter* Raider = R.IsValid() ? Cast<AWowCharacter>(R->GetPawn()) : nullptr;
			if (Raider && Raider->IsAlive() && FVector::Dist(Raider->GetActorLocation(), Caravan->GetActorLocation()) <= D.RaidRange * 100.0)
			{
				++Near;
			}
		}
		const int32 Day = V ? V->GameDay() : 0;
		for (const Wow::Escort::Event& E : Run.Step(DeltaSeconds, Dist, Near, bAlive, Day))
		{
			switch (E.R)
			{
			case Wow::Escort::Result::Wave:
				SpawnRaiders(Key, E.Raiders, E.Wave);
				ToastTo(Key, TEXT("toast.escort_raid"));
				break;
			case Wow::Escort::Result::Arrived:
			{
				// A caravan brought through raids trains the head (Tactics: an operation carried out).
				if (V && E.Slot >= 0)
				{
					V->Train(TEXT("operation"));
				}
				// (The pay is told when the backend has it: a slot of the day used on another server pays nothing.)
				ToastTo(Key, K->CharacterId.IsEmpty() ? TEXT("toast.escort_arrived_unpaid") : TEXT("toast.escort_arrived"), static_cast<int32>(E.Pay));
				UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
				if (Backend && !K->CharacterId.IsEmpty() && E.Slot >= 0)
				{
					// Named by the character, the day and the day's slot: the same on every server.
					const FString Pay = UTF8_TO_TCHAR(Wow::Escort::PayId(TCHAR_TO_UTF8(*K->CharacterId), E.Day, E.Slot).c_str());
					const FString Reason = TEXT("life:escort:") + FString(UTF8_TO_TCHAR(D.Id.c_str()));
					if (E.Pay > 0)
					{
						Backend->QueueReward(Pay, TEXT("char:") + K->CharacterId, E.Pay, Reason);
					}
					if (E.Xp > 0.0)
					{
						Backend->QueueXp(TEXT("xp:") + Pay, K->CharacterId, E.Xp, Reason);
					}
				}
				// A Living World escort brought in: the person's own reward too.
				LivingOutcome(Key, K->Living.EscortEnded(D.Id, true));
				break;
			}
			case Wow::Escort::Result::Lost:
				ToastTo(Key, UTF8_TO_TCHAR(E.Key.c_str()));
				LivingOutcome(Key, K->Living.EscortEnded(D.Id, false));
				break;
			default:
				break;
			}
		}
		// The caravan where the rules have it, and its escort's HUD.
		Caravan->Track(Route, Run.Along());
		const float Progress = Run.Length() > 0.0 ? static_cast<float>(Run.Along() / Run.Length()) : 0.f;
		Caravan->SetState(static_cast<float>(Run.CaravanHealth()), static_cast<float>(D.Health), Progress);
		if (V && Run.Active())
		{
			V->SetEscort(Progress, static_cast<float>(Run.CaravanHealth()), !Run.Moving());
		}
		else if (AWowCharacter* Any = AnyBodyOf(Key))
		{
			if (UWowVitalsComponent* Its = Any->GetVitals())
			{
				Its->SetEscort(-1.f, 0.f, false);
			}
		}
		if (!Run.Active() && Live->EndAt < 0.0)
		{
			Live->EndAt = Now + 15.0;
		}
	}
}

int32 AWowLifeGameMode::Today() const
{
	const AWowGameState* GS = GetGameState<AWowGameState>();
	static const Wow::Balance Defaults;
	return GS ? Wow::Life::DayAt(GS->GetServerWorldTimeSeconds() + GS->CalendarSeconds, Defaults) : 0;
}

FString AWowLifeGameMode::LifeText(const FKeep& K, int32 Today)
{
	Wow::LifeSave::State S;
	S.Health = FMath::Max(0.0, K.Health);
	S.Fatigue = FMath::Max(0.0, K.Fatigue);
	S.Hunger = FMath::Max(0.0, K.Hunger);
	S.Thirst = FMath::Max(0.0, K.Thirst);
	S.FlaskMl = FMath::Max(0.0, K.FlaskMl);
	S.Vest = FMath::Max(0.f, K.Vest);
	S.Helmet = FMath::Max(0.f, K.Helmet);
	S.BleedRate = FMath::IsFinite(K.BleedRate) ? FMath::Max(0.0, K.BleedRate) : 0.0;
	S.bLegWound = K.bLegWound;
	S.bArmWound = K.bArmWound;
	S.bKit = K.Kit.IsSet();
	if (S.bKit)
	{
		S.Kit = K.Kit.GetValue();
	}
	// Only today's takes (older ones are free again anyway): the text stays small.
	for (const auto& D : K.Daily.Days())
	{
		if (D.second >= Today)
		{
			S.Daily.insert(D);
		}
	}
	for (const FName& T : K.TakenToday)
	{
		S.TakenToday.push_back(TCHAR_TO_UTF8(*T.ToString()));
	}
	S.TakenDay = K.TakenDay;
	S.Job = K.Job.Save();
	S.Escorts = K.Escort.GetCounts();
	S.bLiving = K.Living.Active();
	if (S.bLiving)
	{
		S.Living = K.Living.Save();
	}
	std::string Text = Wow::LifeSave::Write(S);
	if (Text.size() > 15000)
	{
		// (Never expected: so many takes in one day. Without them it still fits.)
		S.Daily.clear();
		S.TakenToday.clear();
		Text = Wow::LifeSave::Write(S);
	}
	return UTF8_TO_TCHAR(Text.c_str());
}

bool AWowLifeGameMode::ReadLife(const FString& Text, FKeep& K)
{
	Wow::LifeSave::State S;
	if (!Wow::LifeSave::Read(TCHAR_TO_UTF8(*Text), S))
	{
		return false;
	}
	K.bBody = true;
	// Alive when saved: the next body goes on from it; dead (evacuated): looked after at the base.
	K.bVitals = S.Health > 0.0;
	K.Health = S.Health;
	K.Fatigue = S.Fatigue;
	K.Hunger = S.Hunger;
	K.Thirst = S.Thirst;
	K.FlaskMl = S.FlaskMl;
	K.Vest = static_cast<float>(S.Vest);
	K.Helmet = static_cast<float>(S.Helmet);
	K.BleedRate = S.BleedRate;
	K.bLegWound = S.bLegWound;
	K.bArmWound = S.bArmWound;
	K.Kit.Reset();
	if (S.bKit)
	{
		K.Kit = S.Kit;
	}
	K.Daily.SetDays(S.Daily);
	K.TakenToday.Reset();
	for (const std::string& T : S.TakenToday)
	{
		K.TakenToday.Add(FName(UTF8_TO_TCHAR(T.c_str())));
	}
	K.TakenDay = S.TakenDay;
	K.Job.Restore(S.Job);
	K.Escort.SetCounts(S.Escorts);
	K.Living = Wow::Living::Run();
	if (S.bLiving)
	{
		K.Living.Restore(S.Living);
	}
	return true;
}

void AWowLifeGameMode::LoadLife(const FString& Key, bool bWasMine, int32 Gen)
{
	FKeep* K = Kept.Find(Key);
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	// Only for the claim it was asked for (one this server still holds).
	if (!K || !Backend || K->bLifeLoading || !K->bClaimed || Gen != K->ClaimGen)
	{
		return;
	}
	K->bLifeLoading = true;
	Backend->LoadLife(K->CharacterId, FWowLifeLoaded::CreateWeakLambda(this, [this, Key, bWasMine, Gen](const TOptional<FWowLifeState>& Life) {
		FKeep* Keep = Kept.Find(Key);
		if (!Keep)
		{
			return;
		}
		Keep->bLifeLoading = false;
		if (!Keep->bClaimed)
		{
			return;  // released meanwhile
		}
		if (Gen != Keep->ClaimGen)
		{
			// Claimed again since: that claim's read was held back by this one; ask it now.
			if (Keep->LifeVersion < 0)
			{
				LoadLife(Key, Keep->bLastWasMine, Keep->ClaimGen);
			}
			return;
		}
		if (!Life.IsSet())
		{
			// Not read: again, a little later each time (no save meanwhile: it would write over it).
			UE_LOG(LogTemp, Warning, TEXT("Life: %s's state could not be read; again in %.0f s"), *Keep->CharacterId, Keep->LoadRetry);
			FTimerHandle Again;
			GetWorldTimerManager().SetTimer(Again, FTimerDelegate::CreateWeakLambda(this, [this, Key, bWasMine, Gen]() { LoadLife(Key, bWasMine, Gen); }),
				static_cast<float>(Keep->LoadRetry), false);
			Keep->LoadRetry = FMath::Min(60.0, Keep->LoadRetry * 2.0);
			return;
		}
		Keep->LoadRetry = 5.0;
		Keep->LifeVersion = Life->Version;
		// What it was elsewhere (or here before a restart), unless something happened to it here
		// since the claim (a death, an escort taken): then this is the newer, and is saved over it.
		const bool bTake = !Life->State.IsEmpty() && !Keep->bChangedSinceClaim && (!bWasMine || !Keep->bBody);
		if (bTake)
		{
			FKeep Read = *Keep;
			if (ReadLife(Life->State, Read))
			{
				*Keep = Read;
				Keep->LastSaved = Life->State;
				// On the body it plays now (its supplies stay the backend's items).
				if (AWowCharacter* Body = AnyBodyOf(Key))
				{
					if (Body->IsAlive())
					{
						ApplyKeep(*Keep, Body, false);
						Keep->bVitals = false;
					}
				}
			}
			else
			{
				UE_LOG(LogTemp, Warning, TEXT("Life: %s's saved state is damaged; it starts afresh"), *Keep->CharacterId);
			}
		}
		else if (Keep->bChangedSinceClaim)
		{
			Keep->bSaveDue = true;  // this one is newer: saved over the backend's now
		}
		Keep->SaveAt = GetWorld()->GetTimeSeconds() + SaveEvery;
	}));
}

void AWowLifeGameMode::SaveLives()
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled())
	{
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	for (TPair<FString, FKeep>& Pair : Kept)
	{
		FKeep& K = Pair.Value;
		if (K.CharacterId.IsEmpty() || !K.bClaimed || K.LifeVersion < 0 || K.bLifeSaving || K.bLifeLoading)
		{
			continue;
		}
		if ((!K.bSaveDue && (K.SaveAt < 0.0 || Now < K.SaveAt)) || Now < K.RetryAt)
		{
			continue;
		}
		// What its living body is now (a body left behind or between bodies: what was kept).
		if (const AWowCharacter* Body = Cast<AWowCharacter>(BodyOf(Pair.Key)))
		{
			if (Body->IsAlive())
			{
				KeepBody(Pair.Key, K.CharacterId, Body);
			}
		}
		K.SaveAt = Now + SaveEvery;
		const FString Text = LifeText(K, Today());
		if (Text == K.LastSaved)
		{
			K.bSaveDue = false;
			continue;
		}
		K.bLifeSaving = true;
		const FString Key = Pair.Key;
		if (Text == K.RefusedText)
		{
			K.bSaveDue = false;  // refused before: not again (a later change sends again)
			continue;
		}
		const int32 SavedGen = K.ClaimGen;
		Backend->SaveLife(K.CharacterId, K.LifeVersion, Text, FWowLifeSavedDone::CreateWeakLambda(this, [this, Key, Text, SavedGen](EWowLifeSaved How, int32 Version) {
			FKeep* Keep = Kept.Find(Key);
			if (!Keep)
			{
				return;
			}
			Keep->bLifeSaving = false;
			if (SavedGen != Keep->ClaimGen)
			{
				return;  // an answer for an older claim: the newer one reads and saves for itself
			}
			switch (How)
			{
			case EWowLifeSaved::Saved:
				Keep->LifeVersion = Version;
				Keep->LastSaved = Text;
				Keep->RefusedText.Reset();
				// Still due if it changed while this save was out (a death, a body's end).
				Keep->bSaveDue = LifeText(*Keep, Today()) != Text;
				break;
			case EWowLifeSaved::Stale:
			{
				// Another version there: ours whose answer was lost (then it is this very text), or
				// another server's (this one's claim lapsed meanwhile): then that one is the newer.
				UWowBackendSubsystem* B = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
				if (!B)
				{
					break;
				}
				Keep->bLifeLoading = true;
				const int32 Gen = Keep->ClaimGen;
				B->LoadLife(Keep->CharacterId, FWowLifeLoaded::CreateWeakLambda(this, [this, Key, Text, Gen](const TOptional<FWowLifeState>& Life) {
					FKeep* K2 = Kept.Find(Key);
					if (!K2)
					{
						return;
					}
					K2->bLifeLoading = false;
					if (!K2->bClaimed)
					{
						return;
					}
					if (Gen != K2->ClaimGen)
					{
						if (K2->LifeVersion < 0)
						{
							LoadLife(Key, K2->bLastWasMine, K2->ClaimGen);
						}
						return;
					}
					if (!Life.IsSet())
					{
						K2->RetryAt = GetWorld()->GetTimeSeconds() + 5.0;
						return;
					}
					if (Life->State == Text)
					{
						K2->LifeVersion = Life->Version;  // ours: adopted
						K2->LastSaved = Text;
						K2->bSaveDue = LifeText(*K2, Today()) != Text;
						return;
					}
					UE_LOG(LogTemp, Warning, TEXT("Life: %s was saved by another server meanwhile; taking that"), *K2->CharacterId);
					StartOver(Key);
					if (FKeep* K3 = Kept.Find(Key))
					{
						K3->ClaimGen += 1;
						K3->bLastWasMine = false;
						LoadLife(Key, false, K3->ClaimGen);
					}
				}));
				break;
			}
			case EWowLifeSaved::Refused:
				// Malformed or unknown: trying again will not help (and must not hold the claim).
				UE_LOG(LogTemp, Error, TEXT("Life: %s's state was refused by the backend; not saved"), *Keep->CharacterId);
				Keep->bSaveDue = false;
				Keep->RefusedText = Text;
				Keep->SaveAt = GetWorld()->GetTimeSeconds() + 300.0;
				break;
			case EWowLifeSaved::NotHolder:
				Keep->ClaimAt = 0.0;  // claim it again, then save
				Keep->RetryAt = GetWorld()->GetTimeSeconds() + 2.0;
				break;
			case EWowLifeSaved::Failed:
				Keep->RetryAt = GetWorld()->GetTimeSeconds() + 5.0;
				break;
			}
		}));
	}
}

void AWowLifeGameMode::StartOver(const FString& Key)
{
	FKeep* K = Kept.Find(Key);
	if (!K)
	{
		return;
	}
	EndEscort(Key);
	K = Kept.Find(Key);
	FKeep Fresh;
	Fresh.CharacterId = K->CharacterId;
	// The day's counts stay (the run itself is over).
	K->Escort.Abandon();
	Fresh.Escort = K->Escort;
	Fresh.bClaimed = K->bClaimed;
	Fresh.ClaimAt = K->ClaimAt;
	Fresh.ClaimGen = K->ClaimGen;  // (an older load's answer stays ignored)
	Fresh.MoneyAt = 0.0;
	*K = Fresh;
	FLinger Left;
	if (Lingering.RemoveAndCopyValue(Key, Left) && Left.Body.IsValid())
	{
		Left.Body->Destroy();
	}
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
	{
		APlayerController* C = It->Get();
		if (!C || KeyOf(C) != Key)
		{
			continue;
		}
		if (APawn* Body = C->GetPawn())
		{
			C->UnPossess();
			Body->Destroy();
		}
		RestartPlayer(C);
	}
}

void AWowLifeGameMode::Refuse(APlayerController* C, const TCHAR* Why)
{
	if (!C)
	{
		return;
	}
	// Its body goes without being kept or left behind (nothing it did here counts).
	if (APawn* Body = C->GetPawn())
	{
		C->UnPossess();
		Body->Destroy();
	}
	if (GameSession)
	{
		GameSession->KickPlayer(C, FText::FromStringTable(FName(TEXT("WowStrings")), Why));
	}
}

void AWowLifeGameMode::KeepClaims()
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled())
	{
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	for (TPair<FString, FKeep>& Pair : Kept)
	{
		FKeep& K = Pair.Value;
		if (K.CharacterId.IsEmpty())
		{
			continue;
		}
		// Here while its player is, or the body a logout left, or while what it did here is still on
		// its way to the backend (the next server must read it).
		// (The text is made only for a character with no body here: one with a body is here anyway.)
		const bool bBodiless = BodyOf(Pair.Key) == nullptr && !Lingering.Contains(Pair.Key);
		const FString Unsent = bBodiless && K.bClaimed && K.LifeVersion >= 0 ? LifeText(K, Today()) : K.LastSaved;
		const bool bUnsaved = K.bClaimed && (K.bSaveDue || K.bLifeSaving || (Unsent != K.LastSaved && Unsent != K.RefusedText));
		const bool bQueued = K.bClaimed && (Backend->HasMoneyLane(K.CharacterId) || Backend->HasLane(ItemsLane(K.CharacterId)));
		if (bUnsaved && !K.bSaveDue && !K.bLifeSaving && BodyOf(Pair.Key) == nullptr)
		{
			K.bSaveDue = true;  // gone, with something not yet saved: saved now, then released
		}
		const bool bHere = BodyOf(Pair.Key) != nullptr || Lingering.Contains(Pair.Key) || bUnsaved || bQueued || [&]() {
			for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
			{
				if (It->Get() && KeyOf(It->Get()) == Pair.Key)
				{
					return true;
				}
			}
			return false;
		}();
		if (!bHere)
		{
			if (K.bClaimed)
			{
				Backend->ReleaseSession(K.CharacterId);
				K.bClaimed = false;
				K.LifeVersion = -1;  // read again when it comes back (another server may save meanwhile)
			}
			K.ClaimAt = -1.0;
			continue;
		}
		if (K.ClaimAt < 0.0)
		{
			K.ClaimAt = Now;  // (back after a release)
		}
		if (K.bClaiming || Now < K.ClaimAt)
		{
			continue;
		}
		K.bClaiming = true;
		const FString Key = Pair.Key;
		K.ClaimAskedAt = Now;
		Backend->ClaimSession(K.CharacterId, ClaimTtl, FWowClaimed::CreateWeakLambda(this, [this, Key](EWowClaim How, bool bWasMine) {
			FKeep* Keep = Kept.Find(Key);
			if (!Keep)
			{
				return;
			}
			Keep->bClaiming = false;
			const double At = GetWorld()->GetTimeSeconds();
			if (How == EWowClaim::Claimed)
			{
				// (Not mine on a renewal: this server's claim lapsed and another held it meanwhile.)
				const bool bFresh = !Keep->bClaimed || !bWasMine;
				Keep->bClaimed = true;
				Keep->ClaimAt = At + ClaimEvery;
				Keep->ClaimedAt = Keep->ClaimAskedAt;  // (the claim runs from when it was asked)
				if (bFresh)
				{
					Keep->bLastWasMine = bWasMine;
					if (!bWasMine && Keep->bBody)
					{
						// Played on another server since this one kept it: what is kept here is old. Its
						// body starts again (the items read; the state from the backend below).
						UE_LOG(LogTemp, Log, TEXT("Life: %s played elsewhere since; its kept state here is dropped"), *Keep->CharacterId);
						StartOver(Key);
						Keep = Kept.Find(Key);
					}
					Keep->ClaimGen += 1;
					if (!bWasMine && Keep->bBody)
					{
						Keep->bChangedSinceClaim = false;  // (started over: nothing here is newer)
					}
					Keep->LifeVersion = -1;
					LoadLife(Key, bWasMine, Keep->ClaimGen);
				}
				return;
			}
			if (How == EWowClaim::Failed)
			{
				// The backend unreachable: play on while the claim lasts, ask again soon. Past its time
				// this server no longer holds it: the supplies wait and nothing is saved until it does.
				Keep->ClaimAt = At + 5.0;
				if (Keep->bClaimed && Keep->ClaimedAt >= 0.0 && At - Keep->ClaimedAt > ClaimTtl - 5)
				{
					UE_LOG(LogTemp, Warning, TEXT("Life: %s's claim lapsed (backend unreachable); its supplies wait"), *Keep->CharacterId);
					Keep->bClaimed = false;
					Keep->LifeVersion = -1;
					if (AWowCharacter* Body = AnyBodyOf(Key))
					{
						if (UWowVitalsComponent* V = Body->GetVitals())
						{
							V->SetSuppliesLocked(true);
						}
					}
					Keep->Synced.Reset();
					Keep->Written.Reset();
					Keep->BaselineAt = 0.0;
				}
				return;
			}
			// Held by another server: this one may not play it.
			UE_LOG(LogTemp, Warning, TEXT("Life: %s is playing on another server; refused here"), *Keep->CharacterId);
			Keep->bClaimed = false;
			Keep->ClaimAt = At + ClaimEvery;  // (not again at once)
			Keep->bSaveDue = false;  // superseded: the other server's is the newer
			Keep->LifeVersion = -1;
			FLinger Left;
			if (Lingering.RemoveAndCopyValue(Key, Left) && Left.Body.IsValid())
			{
				Left.Body->Destroy();
			}
			TArray<APlayerController*> Here;
			for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
			{
				if (It->Get() && KeyOf(It->Get()) == Key)
				{
					Here.Add(It->Get());
				}
			}
			for (APlayerController* C : Here)
			{
				Refuse(C, TEXT("kick.elsewhere"));
			}
		}));
	}
}

void AWowLifeGameMode::RestartPlayer(AController* NewPlayer)
{
	// Back while the body it left is still in the world: that body, where it stands, as it is (a
	// reconnect is no way out of a fight, nor a trip home).
	FLinger Left;
	const FString Key = NewPlayer && !NewPlayer->GetPawn() ? KeyOf(NewPlayer) : FString();
	if (!Key.IsEmpty() && Lingering.RemoveAndCopyValue(Key, Left))
	{
		AWowCharacter* Body = Left.Body.Get();
		if (Body && Body->IsAlive() && !Body->GetController())
		{
			if (UCharacterMovementComponent* Move = Body->GetCharacterMovement())
			{
				Move->bRunPhysicsWithNoController = false;
			}
			NewPlayer->SetControlRotation(Body->GetActorRotation());
			NewPlayer->Possess(Body);
			if (FKeep* K = Kept.Find(Key))
			{
				K->bVitals = false;
				K->MoneyAt = 0.0;
			}
			return;
		}
		if (Body)
		{
			Body->Destroy();
		}
	}
	Super::RestartPlayer(NewPlayer);
}

void AWowLifeGameMode::EndLinger(const FString& Key)
{
	FLinger Gone;
	if (!Lingering.RemoveAndCopyValue(Key, Gone))
	{
		return;
	}
	AWowCharacter* Body = Gone.Body.Get();
	if (!Body)
	{
		return;
	}
	if (Body->IsAlive())
	{
		// What it carries and how it is now (it went on getting hungry) is what the player comes
		// back with; not a parcel (it leaves the world with the body: a logout is no trip home).
		if (UWowVitalsComponent* V = Body->GetVitals())
		{
			V->GetJob().Lose(V->GetSheet());
			V->JobChanged();
		}
		FKeep* K = Kept.Find(Key);
		KeepBody(Key, K ? K->CharacterId : FString(), Body);
		if (K)
		{
			K->bSaveDue = true;
		}
	}
	Body->Destroy();
}

void AWowLifeGameMode::OnBodyKilled(AWowCharacter* Body, AController* Killer)
{
	FString Key;
	for (const TPair<FString, FLinger>& L : Lingering)
	{
		if (L.Value.Body.Get() == Body)
		{
			Key = L.Key;
			break;
		}
	}
	if (Key.IsEmpty())
	{
		return;
	}
	// Killed while its player was away: a death like any other (the gear kept, the money taken),
	// and the player comes back evacuated.
	Lingering.Remove(Key);
	FKeep* K = Kept.Find(Key);
	if (!K)
	{
		return;
	}
	KeepBody(Key, K->CharacterId, Body);
	K->bVitals = false;
	K->bSaveDue = true;
	K->bChangedSinceClaim = true;
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (Backend && !K->CharacterId.IsEmpty())
	{
		Backend->QueueDeathPenalty(NewId(TEXT("death")), K->CharacterId, Body->Rules().DeathMoneyPercent, TEXT("life:death"));
	}
}

void AWowLifeGameMode::OnJobDelivered(AWowCharacter* Who, const Wow::Jobs::Outcome& Out)
{
	const AController* C = Who ? Who->GetController() : nullptr;
	const FString Id = CharacterIdOf(C);
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (Id.IsEmpty() || !Backend || Out.Slot < 0)
	{
		return;  // a guest works for nothing kept
	}
	// Named by the character, the day and the day's slot (the same on every server): sent until the
	// backend has them, never twice, and no more than the day's deliveries across servers.
	const FString Pay = UTF8_TO_TCHAR(Wow::Jobs::PayId(TCHAR_TO_UTF8(*Id), Out.Day, Out.Slot).c_str());
	const FString Reason = TEXT("life:") + FString(UTF8_TO_TCHAR(Out.Instance.c_str()));
	if (Out.Pay > 0)
	{
		Backend->QueueReward(Pay, TEXT("char:") + Id, Out.Pay, Reason);
	}
	if (Out.Xp > 0.0)
	{
		Backend->QueueXp(TEXT("xp:") + Pay, Id, Out.Xp, Reason);
	}
}

FString AWowLifeGameMode::OnBuy(AWowCharacter* Who, const Wow::Shop::Offer& Offer)
{
	const AController* C = Who ? Who->GetController() : nullptr;
	const FString Id = CharacterIdOf(C);
	const FString Key = KeyOf(C);
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	const FKeep* K = Kept.Find(Key);
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	// Only a character whose items are the backend's (a guest has no money; a body still reading
	// its items waits).
	if (Id.IsEmpty() || !Backend || !Backend->IsEnabled() || !K || !K->Written.IsSet() || K->Synced.Get() != Who || !V || V->AreSuppliesLocked())
	{
		return TEXT("toast.shop_closed");
	}
	// No more than one carries (a second pair of goggles: refused before it is paid for).
	if (!Wow::Shop::CanBuy(V->GetSheet(), Offer))
	{
		return TEXT("toast.shop_have");
	}
	const std::string Buyer = TCHAR_TO_UTF8(*Key);
	if (Purchases.Waiting(Buyer))
	{
		return TEXT("toast.shop_wait");
	}
	const FString Tx = NewId(TEXT("buy"));
	if (!Purchases.Add(TCHAR_TO_UTF8(*Tx), Buyer, Offer))
	{
		return TEXT("toast.shop_wait");
	}
	const FString Item = UTF8_TO_TCHAR(Offer.Item.c_str());
	if (!Backend->QueuePurchase(Tx, Id, UTF8_TO_TCHAR(Offer.Shop.c_str()), Item, Offer.Count, Offer.Price,
			TEXT("life:shop:") + FString(UTF8_TO_TCHAR(Offer.Id.c_str()))))
	{
		Wow::Shop::Pending::Order Dropped;
		Purchases.Settle(TCHAR_TO_UTF8(*Tx), false, Dropped);
		return TEXT("toast.shop_closed");
	}
	return TEXT("toast.shop_paying");
}

FString AWowLifeGameMode::OnSell(AWowCharacter* Who, const Wow::Shop::Offer& Offer)
{
	const AController* C = Who ? Who->GetController() : nullptr;
	const FString Id = CharacterIdOf(C);
	const FString Key = KeyOf(C);
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	FKeep* K = Kept.Find(Key);
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (Id.IsEmpty() || !Backend || !Backend->IsEnabled() || !K || !K->Written.IsSet() || K->Synced.Get() != Who || !V || V->AreSuppliesLocked())
	{
		return TEXT("toast.shop_closed");
	}
	const std::string Seller = TCHAR_TO_UTF8(*Key);
	if (Purchases.Waiting(Seller))
	{
		return TEXT("toast.shop_wait");
	}
	// What it has gathered and not yet sent goes first (the sale must find it at the backend).
	SyncSupplies(C);
	const auto Told0 = K->Written.GetValue().find(Offer.Item);
	const int Backed = Told0 == K->Written.GetValue().end() ? 0 : Told0->second;
	if (!Wow::Shop::CanSell(V->GetSheet(), Offer) || Backed < Offer.Count)
	{
		return TEXT("toast.shop_nothing_to_sell");
	}
	const FString Tx = NewId(TEXT("sale"));
	if (!Purchases.Add(TCHAR_TO_UTF8(*Tx), Seller, Offer))
	{
		return TEXT("toast.shop_wait");
	}
	// Off the body now (not eaten meanwhile), and off what the backend is told: the sale moves them.
	Wow::Shop::TakeForSale(V->GetSheet(), Offer);
	int& Told = K->Written.GetValue()[Offer.Item];
	Told -= Offer.Count;
	if (Told <= 0)
	{
		K->Written.GetValue().erase(Offer.Item);
	}
	V->Changed();
	if (!Backend->QueueSale(Tx, Id, UTF8_TO_TCHAR(Offer.Shop.c_str()), UTF8_TO_TCHAR(Offer.Item.c_str()), Offer.Count, Offer.Price,
			TEXT("life:shop:") + FString(UTF8_TO_TCHAR(Offer.Id.c_str()))))
	{
		Wow::Shop::Pending::Order Back;
		Purchases.Settle(TCHAR_TO_UTF8(*Tx), true, Back);
		HandOver(Key, Back, nullptr);
		return TEXT("toast.shop_closed");
	}
	return TEXT("toast.shop_selling");
}

void AWowLifeGameMode::HandOver(const FString& Key, const Wow::Shop::Pending::Order& Order, const TCHAR* Toast)
{
	FKeep* K = Kept.Find(Key);
	if (!K)
	{
		return;
	}
	const FString Item = UTF8_TO_TCHAR(Order.Item.c_str());
	AWowCharacter* Body = AnyBodyOf(Key);
	UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
	if (!K->Written.IsSet())
	{
		return;  // its items are being read again: the read brings them
	}
	// On the body that follows the backend, alive or dead (a dead one still syncs until it goes:
	// without them there, its next sync would take them back off the backend). What the backend
	// was told grows by what the body took (a full stack takes less: the rest is not sent back).
	if (V && K->Synced.Get() == Body && !V->AreSuppliesLocked())
	{
		const auto Had = V->GetSheet().Supplies.find(Order.Item);
		const int Before = Had == V->GetSheet().Supplies.end() ? 0 : Had->second;
		Wow::Needs::AddItem(V->GetSheet(), Order.Item, Order.Count);
		const int Took = V->GetSheet().Supplies[Order.Item] - Before;
		K->Written.GetValue()[Order.Item] += Took;
		if (Took < Order.Count)
		{
			UE_LOG(LogTemp, Warning, TEXT("Life: %s's %s stack is full; %d stay at the backend"), *K->CharacterId, *Item, Order.Count - Took);
		}
		V->Changed();
		AWowPlayerController* PC = Toast ? Cast<AWowPlayerController>(Body->GetController()) : nullptr;
		if (PC)
		{
			PC->ClientToast(Toast, FName(*Item), Order.Count);
		}
		if (!Body->IsAlive())
		{
			K->Supplies.FindOrAdd(Item) += Took;  // its gear was kept at the death, before these
		}
	}
	else
	{
		// No body following the backend (between bodies): the next one takes them with the rest.
		K->Written.GetValue()[Order.Item] += Order.Count;
		K->Supplies.FindOrAdd(Item) += Order.Count;
	}
}

void AWowLifeGameMode::KeepBody(const FString& Key, const FString& CharacterId, const AWowCharacter* Body)
{
	UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
	if (!V || Key.IsEmpty())
	{
		return;
	}
	FKeep& K = Kept.FindOrAdd(Key);
	if (!CharacterId.IsEmpty())
	{
		K.CharacterId = CharacterId;
	}
	K.bBody = true;
	const Wow::Character& Now = V->GetSheet();
	K.Health = Now.Health;
	K.Fatigue = Now.Fatigue;
	K.Hunger = Now.Hunger;
	K.Thirst = Now.Thirst;
	K.BleedRate = Now.BleedRate;
	K.bLegWound = Now.bLegWound;
	K.bArmWound = Now.bArmWound;
	if (UWowWeaponComponent* W = Body->GetWeapon())
	{
		if (const Wow::Loadout* L = W->GetLoadout())
		{
			K.Kit = L->Pack();
		}
	}
	// The supplies only from a body that holds the backend's items (a guest's always): a body still
	// waiting for them carries nothing real, and would wipe what was read.
	if (K.CharacterId.IsEmpty() || (K.Synced.Get() == Body && !V->AreSuppliesLocked()))
	{
		K.Supplies.Reset();
		for (const auto& S : V->GetSheet().Supplies)
		{
			K.Supplies.Add(UTF8_TO_TCHAR(S.first.c_str()), S.second);
		}
	}
	K.FlaskMl = V->GetSheet().FlaskMl;
	K.Vest = V->GetVest();
	K.Helmet = V->GetHelmet();
	K.Daily = V->GetDaily();
	K.Job = V->GetJob();
	K.TakenToday = V->GetTakenToday();
	K.TakenDay = V->GetTakenDay();
}

void AWowLifeGameMode::ApplyKeep(const FKeep& K, AWowCharacter* Soldier, bool bSupplies)
{
	UWowVitalsComponent* V = Soldier->GetVitals();
	if (K.Kit.IsSet())
	{
		if (UWowWeaponComponent* W = Soldier->GetWeapon())
		{
			if (Wow::Loadout* L = W->GetLoadout())
			{
				L->Unpack(K.Kit.GetValue());
				W->Changed();
			}
		}
	}
	Wow::Character& Sheet = V->GetSheet();
	if (bSupplies)
	{
		Sheet.Supplies.clear();
		for (const TPair<FString, int32>& S : K.Supplies)
		{
			Sheet.Supplies[TCHAR_TO_UTF8(*S.Key)] = S.Value;
		}
	}
	Sheet.FlaskMl = K.FlaskMl;
	if (K.bVitals && K.Health > 0.0)
	{
		// Back from a logout: as it left (no free meal or healing by reconnecting). The cap waits for
		// the character's record (its Endurance; ApplyRecordMidPlay clamps once it is in).
		const AWowPlayerState* PS = Soldier->GetPlayerState<AWowPlayerState>();
		Sheet.Health = PS && PS->Record.IsSet() ? FMath::Min(K.Health, Wow::Vitals::MaxHealth(Sheet, Soldier->Rules())) : K.Health;
		Sheet.Fatigue = K.Fatigue;
		Sheet.Hunger = K.Hunger;
		Sheet.Thirst = K.Thirst;
		// Its wounds too (no healing by reconnecting).
		Sheet.BleedRate = FMath::Clamp(K.BleedRate, 0.0, Soldier->Rules().BleedMax);
		Sheet.bLegWound = K.bLegWound;
		Sheet.bArmWound = K.bArmWound;
	}
	V->SetArmour(K.Vest, K.Helmet);
	V->SetDaily(K.Daily, K.TakenToday, K.TakenDay);
	V->SetJob(K.Job);
	V->Changed();
}

void AWowLifeGameMode::SetPlayerDefaults(APawn* PlayerPawn)
{
	Super::SetPlayerDefaults(PlayerPawn);
	AWowCharacter* Soldier = Cast<AWowCharacter>(PlayerPawn);
	UWowVitalsComponent* V = Soldier ? Soldier->GetVitals() : nullptr;
	const AController* C = PlayerPawn ? PlayerPawn->GetController() : nullptr;
	if (!V || !C || !Cast<APlayerController>(C))
	{
		return;  // (a raider: a soldier's body, no life to keep)
	}
	V->SetNeedsEnabled(true);
	const FString Key = KeyOf(C);
	// The body it left behind goes (its state taken first: this one carries on from it).
	EndLinger(Key);
	FKeep* Found = Kept.Find(Key);
	// Back from an evacuation or a reconnect: the gear the last body carried (fed and watered at
	// the base), the palms already picked today staying picked.
	if (Found && Found->bBody)
	{
		ApplyKeep(*Found, Soldier);
		Found->bVitals = false;
	}
	const FString Id = CharacterIdOf(C);
	if (Id.IsEmpty())
	{
		return;  // a guest: its starter kit, nothing in the backend
	}
	FKeep& K = Kept.FindOrAdd(Key);
	K.CharacterId = Id;
	K.MoneyAt = 0.0;  // its money on the HUD
	if (K.bBody && K.Written.IsSet() && K.bClaimed && K.LifeVersion >= 0)
	{
		// The kept supplies are what the backend was last told (and this server holds the
		// character): this body goes on from there.
		K.Synced = PlayerPawn;
		return;
	}
	// A first body: it carries what the backend holds (its starter kit was given there, at
	// creation), read once the character's queued changes are in. Nothing until then (and nothing
	// eaten, cooked or gathered: the read would overwrite it).
	V->GetSheet().Supplies.clear();
	V->SetSuppliesLocked(true);
	V->Changed();
	K.Synced.Reset();
	K.Written.Reset();
	K.BaselineAt = 0.0;
}

void AWowLifeGameMode::SyncSupplies(const AController* C)
{
	const AWowCharacter* Body = C ? C->GetPawn<AWowCharacter>() : nullptr;
	UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
	FKeep* K = Kept.Find(KeyOf(C));
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	// Only the body that took the backend's items sends changes (a body not yet baselined has
	// nothing the backend agreed to). A body that has just died is still synced.
	if (!V || !K || !Backend || K->CharacterId.IsEmpty() || !K->Written.IsSet() || K->Synced.Get() != Body)
	{
		return;
	}
	const std::map<std::string, int> Changes = Wow::Life::SupplyChanges(K->Written.GetValue(), V->GetSheet().Supplies);
	if (Changes.empty())
	{
		return;
	}
	TMap<FString, int32> Out;
	for (const auto& Ch : Changes)
	{
		Out.Add(UTF8_TO_TCHAR(Ch.first.c_str()), Ch.second);
	}
	if (Backend->QueueSupplies(NewId(TEXT("sup")), K->CharacterId, Out, TEXT("life:supplies")))
	{
		K->Written = V->GetSheet().Supplies;
	}
}

bool AWowLifeGameMode::OnGathered(AWowCharacter* Who, FName Source, int32 Day, const std::map<std::string, int>& Before,
	const std::map<std::string, int>& After)
{
	const AController* C = Who ? Who->GetController() : nullptr;
	FKeep* K = C ? Kept.Find(KeyOf(C)) : nullptr;
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!K || K->CharacterId.IsEmpty() || !Backend)
	{
		return true;
	}
	// A gather of its own, its id made of the character, the source and the day: taken once a day
	// across every server (a second one is a duplicate, and the items are read back).
	const std::map<std::string, int> Gained = Wow::Life::SupplyChanges(Before, After);
	TMap<FString, int32> Out;
	for (const auto& G : Gained)
	{
		Out.Add(UTF8_TO_TCHAR(G.first.c_str()), G.second);
	}
	const std::string Key = TCHAR_TO_UTF8(*FString::Printf(TEXT("%s:%s:%d"), *K->CharacterId, *Source.ToString(), Day));
	const FString Id = FString::Printf(TEXT("gather:%016llx"), static_cast<unsigned long long>(Wow::Math::HashString(Key)));
	if (!Backend->QueueSupplies(Id, K->CharacterId, Out, TEXT("life:gather")))
	{
		// Taken here already today (the same id done or queued): not given again, not sent as a
		// plain change either.
		if (UWowVitalsComponent* V = Who->GetVitals())
		{
			V->GetSheet().Supplies = Before;
			V->Changed();
		}
		return false;
	}
	if (K->Written.IsSet() && K->Synced.Get() == Who)
	{
		for (const auto& G : Gained)
		{
			K->Written.GetValue()[G.first] += G.second;
		}
	}
	return true;
}

void AWowLifeGameMode::OnEntrySettled(const FString& Id, const FString& Lane, EWowSettled How)
{
	const FString Key = KeyOfLane(Lane);
	FKeep* K = Kept.Find(Key);
	if (!K)
	{
		return;
	}
	// Its money changed (or may have): read again once the lane is through.
	if (Lane.StartsWith(TEXT("char:")))
	{
		K->MoneyAt = 0.0;
	}
	// A sale answered: done once applied (its money read again); refused: the goods given back;
	// given up: not known, the items read again (below, with the purchases').
	if (Id.StartsWith(TEXT("sale:")))
	{
		K->MoneyAt = 0.0;
		Wow::Shop::Pending::Order Order;
		const bool bSold = How == EWowSettled::Applied || How == EWowSettled::Duplicate;
		const bool bKnown = Purchases.Settle(TCHAR_TO_UTF8(*Id), true, Order);
		if (bKnown && How == EWowSettled::Refused)
		{
			HandOver(Key, Order, TEXT("toast.shop_wont_buy"));
		}
		else if (bKnown && bSold)
		{
			if (const AWowCharacter* Body = AnyBodyOf(Key))
			{
				if (AWowPlayerController* PC = Cast<AWowPlayerController>(Body->GetController()))
				{
					PC->ClientToast(TEXT("toast.sold"), FName(UTF8_TO_TCHAR(Order.Item.c_str())), Order.Count);
				}
			}
		}
		if (How != EWowSettled::GivenUp)
		{
			return;
		}
		UE_LOG(LogTemp, Warning, TEXT("Life: %s's sale %s was given up; reading the items again"), *K->CharacterId, *Id);
		K->Synced.Reset();
		K->Written.Reset();
		K->BaselineAt = 0.0;
		if (const AWowCharacter* Body = AnyBodyOf(Key))
		{
			if (UWowVitalsComponent* V = Body->GetVitals())
			{
				V->SetSuppliesLocked(true);
			}
		}
		return;
	}
	// A purchase answered: handed over once applied (a duplicate: applied before a lost reply);
	// refused (not enough money) or given up: nothing sold.
	if (Id.StartsWith(TEXT("buy:")))
	{
		Wow::Shop::Pending::Order Order;
		const bool bSold = How == EWowSettled::Applied || How == EWowSettled::Duplicate;
		if (Purchases.Settle(TCHAR_TO_UTF8(*Id), bSold, Order))
		{
			HandOver(Key, Order, TEXT("toast.bought"));
		}
		else if (!bSold)
		{
			if (const AWowCharacter* Body = AnyBodyOf(Key))
			{
				if (AWowPlayerController* PC = Cast<AWowPlayerController>(Body->GetController()))
				{
					PC->ClientToast(How == EWowSettled::Refused ? TEXT("toast.shop_no_money") : TEXT("toast.shop_closed"), NAME_None, 0);
				}
			}
		}
		if (How != EWowSettled::GivenUp)
		{
			return;
		}
		// Given up: whether it was applied is not known, so the backend's items are read again
		// (once the item changes queued are in: they stand on their own, nothing is dropped).
		UE_LOG(LogTemp, Warning, TEXT("Life: %s's purchase %s was given up; reading the items again"), *K->CharacterId, *Id);
		K->Synced.Reset();
		K->Written.Reset();
		K->BaselineAt = 0.0;
		if (const AWowCharacter* Body = AnyBodyOf(Key))
		{
			if (UWowVitalsComponent* V = Body->GetVitals())
			{
				V->SetSuppliesLocked(true);
			}
		}
		return;
	}
	// An escort's pay the backend already had (the day's slot used on another server): not paid.
	if (How == EWowSettled::Duplicate && Id.StartsWith(TEXT("escort:")))
	{
		ToastTo(Key, TEXT("toast.escort_not_paid"));
		return;
	}
	// A delivery's pay the backend already had (the day's slot used on another server): not paid.
	if (How == EWowSettled::Duplicate && Id.StartsWith(TEXT("job:")))
	{
		if (const AWowCharacter* Body = AnyBodyOf(Key))
		{
			if (const UWowVitalsComponent* V = Body->GetVitals())
			{
				V->ToastJob({Wow::Jobs::Result::None, "toast.job_not_paid"});
			}
		}
		return;
	}
	const bool bSupplies = Id.StartsWith(TEXT("sup:")) || Id.StartsWith(TEXT("gather:"));
	const bool bLost = (How == EWowSettled::Refused || How == EWowSettled::GivenUp) && bSupplies;
	const bool bAlreadyTaken = How == EWowSettled::Duplicate && Id.StartsWith(TEXT("gather:"));
	if (!bLost && !bAlreadyTaken)
	{
		return;
	}
	// The game and the backend no longer agree on this character's items: the backend is the
	// truth. Its later changes are dropped, and its items read back once the rest is in.
	UE_LOG(LogTemp, Warning, TEXT("Life: %s's supplies differ from the backend (%s); reading them again"), *K->CharacterId, *Id);
	if (UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr)
	{
		Backend->DropLane(ItemsLane(K->CharacterId), TEXT("sup:"));
	}
	K->Synced.Reset();
	K->Written.Reset();
	K->BaselineAt = 0.0;
	if (const AWowCharacter* Body = AnyBodyOf(Key))
	{
		if (UWowVitalsComponent* V = Body->GetVitals())
		{
			V->SetSuppliesLocked(true);
		}
	}
}

void AWowLifeGameMode::ReadMoney()
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled())
	{
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	for (TPair<FString, FKeep>& Pair : Kept)
	{
		FKeep& K = Pair.Value;
		if (K.MoneyAt < 0.0 || K.bMoneyReading || Now < K.MoneyAt || K.CharacterId.IsEmpty())
		{
			continue;
		}
		if (Backend->HasMoneyLane(K.CharacterId) || Backend->HasSale(K.CharacterId))
		{
			K.MoneyAt = Now + 1.0;  // what is on its way first
			continue;
		}
		K.bMoneyReading = true;
		K.MoneyAt = -1.0;
		const FString Key = Pair.Key;
		Backend->LoadMoney(K.CharacterId, FWowMoneyLoaded::CreateWeakLambda(this, [this, Key](const TOptional<int64>& Money) {
			FKeep* Keep = Kept.Find(Key);
			if (!Keep)
			{
				return;
			}
			Keep->bMoneyReading = false;
			if (!Money.IsSet())
			{
				Keep->MoneyAt = FMath::Max(Keep->MoneyAt, GetWorld()->GetTimeSeconds() + 5.0);
				return;
			}
			if (AWowCharacter* Body = AnyBodyOf(Key))
			{
				if (UWowVitalsComponent* V = Body->GetVitals())
				{
					V->SetMoney(Money.GetValue());
				}
			}
		}));
	}
}

void AWowLifeGameMode::ReadBaselines()
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend)
	{
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	for (TPair<FString, FKeep>& Pair : Kept)
	{
		FKeep& K = Pair.Value;
		if (K.BaselineAt < 0.0 || K.bReading || Now < K.BaselineAt || K.CharacterId.IsEmpty())
		{
			continue;
		}
		// Not before this server holds the character (another may be playing it: it would be refused)
		// and has read its state.
		if (!K.bClaimed || K.LifeVersion < 0)
		{
			K.BaselineAt = Now + 1.0;
			continue;
		}
		// Its queued item changes and purchases first: the read must see them.
		if (Backend->HasLane(ItemsLane(K.CharacterId)) || Backend->HasPurchase(K.CharacterId))
		{
			K.BaselineAt = Now + 1.0;
			continue;
		}
		K.bReading = true;
		const FString Key = Pair.Key;
		const FString Lane = ItemsLane(K.CharacterId);
		Backend->LoadItems(K.CharacterId, FWowItemsLoaded::CreateWeakLambda(this, [this, Key, Lane](const TOptional<TMap<FString, int32>>& Items) {
			FKeep* Keep = Kept.Find(Key);
			if (!Keep)
			{
				return;
			}
			Keep->bReading = false;
			UWowBackendSubsystem* B = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
			if (!Items.IsSet() || (B && (B->HasLane(Lane) || B->HasPurchase(Keep->CharacterId))))
			{
				Keep->BaselineAt = GetWorld()->GetTimeSeconds() + (Items.IsSet() ? 1.0 : 5.0);
				return;
			}
			std::map<std::string, int> Have;
			for (const TPair<FString, int32>& I : Items.GetValue())
			{
				Have[TCHAR_TO_UTF8(*I.Key)] = I.Value;
			}
			Keep->Written = Have;
			Keep->BaselineAt = -1.0;
			AWowCharacter* Soldier = AnyBodyOf(Key);  // its player's, or the one it left behind
			if (UWowVitalsComponent* V = Soldier && Soldier->IsAlive() ? Soldier->GetVitals() : nullptr)
			{
				V->GetSheet().Supplies = Have;
				V->SetSuppliesLocked(false);
				V->Changed();
				Keep->Synced = Soldier;
			}
			Keep->Supplies.Reset();
			for (const TPair<FString, int32>& I : Items.GetValue())
			{
				Keep->Supplies.Add(I.Key, I.Value);
			}
		}));
	}
}

void AWowLifeGameMode::TopUpPurses()
{
	const double Now = GetWorld()->GetTimeSeconds();
	if (Now < PurseLookAt)
	{
		return;
	}
	PurseLookAt = Now + 60.0;
	// The balance the world plays by: a body's (they all read the same asset). With nobody in the
	// world there is nobody to buy from the shops, so no day is counted on the defaults.
	TActorIterator<AWowCharacter> AnyBody(GetWorld());
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!AnyBody || !Backend || !Backend->IsEnabled())
	{
		return;
	}
	const Wow::Balance& Rules = AnyBody->Rules();
	const int32 Day = WorldDay(Rules);
	// The shops of this world: those its stalls name.
	TSet<FString> Shops;
	for (TActorIterator<AWowShopStall> It(GetWorld()); It; ++It)
	{
		Wow::Shop::Offer O;
		if (It->Find(O) && !O.Shop.empty())
		{
			Shops.Add(UTF8_TO_TCHAR(O.Shop.c_str()));
		}
	}
	const double Floor = FMath::Max(0.0, Rules.ShopPurseFloor);
	TWeakObjectPtr<UWowBackendSubsystem> WeakBackend(Backend);
	TWeakObjectPtr<AWowLifeGameMode> WeakThis(this);
	for (const FString& Shop : Shops)
	{
		const FString Account = TEXT("shop:") + Shop;
		const int32* Done = PurseDays.Find(Shop);
		if ((Done && *Done == Day) || PurseReading.Contains(Shop) || Backend->HasLane(Account))
		{
			continue;  // seen to today, being read, or a sale of its still on its way: next minute
		}
		// The reward's id fits the outbox's 64 characters whatever the shop's name: a long name is
		// replaced by its checksum (the same on every server).
		FString Id = FString::Printf(TEXT("purse:%s:%d"), *Shop, Day);
		if (Id.Len() > 64)
		{
			Id = FString::Printf(TEXT("purse:#%08x:%d"), FCrc::StrCrc32(*Shop), Day);
		}
		PurseReading.Add(Shop);
		Backend->LoadAccountMoney(Account, FWowMoneyLoaded::CreateLambda([WeakThis, WeakBackend, Account, Shop, Day, Floor, Id](const TOptional<int64>& Has) {
			AWowLifeGameMode* Self = WeakThis.Get();
			if (Self)
			{
				Self->PurseReading.Remove(Shop);
			}
			UWowBackendSubsystem* B = WeakBackend.Get();
			if (!Self || !B || !Has.IsSet() || B->HasLane(Account))
			{
				return;  // a failed read (or a sale queued meanwhile) is tried again next minute
			}
			Self->PurseDays.Add(Shop, Day);
			if (static_cast<double>(Has.GetValue()) < Floor)
			{
				// Once a shop and a day, whichever server sends it first (the same id from every server).
				B->QueueReward(Id, Account, static_cast<int64>(Floor) - Has.GetValue(), TEXT("shop purse"));
			}
		}));
	}
}

void AWowLifeGameMode::TickPlay(float DeltaSeconds)
{
	Super::TickPlay(DeltaSeconds);
	ReadBaselines();
	ReadMoney();
	KeepClaims();
	SaveLives();
	TopUpPurses();
	StepEscorts(DeltaSeconds);
	StepLiving();
	StepVoices();
	// Bodies left behind whose time is up.
	const double Now = GetWorld()->GetTimeSeconds();
	TArray<FString> Done;
	for (const TPair<FString, FLinger>& L : Lingering)
	{
		if (!L.Value.Body.IsValid() || Now >= L.Value.Until)
		{
			Done.Add(L.Key);
		}
	}
	for (const FString& Key : Done)
	{
		EndLinger(Key);
	}
	SyncLeft -= DeltaSeconds;
	if (SyncLeft > 0.0)
	{
		return;
	}
	SyncLeft = SyncEvery;
	for (FConstControllerIterator It = GetWorld()->GetControllerIterator(); It; ++It)
	{
		SyncSupplies(It->Get());
	}
}

void AWowLifeGameMode::EndPlay(const EEndPlayReason::Type Reason)
{
	if (UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr)
	{
		Backend->OnSettled.RemoveAll(this);
		// A last save of each character here (best effort: the answers may not come). The claims are
		// not released: they lapse on their own, after any save still on its way.
		for (TPair<FString, FKeep>& Pair : Kept)
		{
			FKeep& K = Pair.Value;
			if (!K.bClaimed || K.LifeVersion < 0 || K.bLifeSaving || K.CharacterId.IsEmpty())
			{
				continue;
			}
			if (const AWowCharacter* Body = Cast<AWowCharacter>(BodyOf(Pair.Key)))
			{
				if (Body->IsAlive())
				{
					KeepBody(Pair.Key, K.CharacterId, Body);
				}
			}
			const FString Text = LifeText(K, Today());
			if (Text != K.LastSaved)
			{
				Backend->SaveLife(K.CharacterId, K.LifeVersion, Text, FWowLifeSavedDone());
			}
		}
	}
	Super::EndPlay(Reason);
}

void AWowLifeGameMode::Logout(AController* Exiting)
{
	// (The controller keeps the gear as its body leaves: AWowPlayerController::PawnLeavingGame.)
	KeepGear(Exiting);
	// A clear's raiders go with the player (they come back with it: StepLiving).
	EndClear(KeyOf(Exiting));
	Super::Logout(Exiting);
}

void AWowLifeGameMode::OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With)
{
	// A clear's raider (Living World): one more down for the one who was asked, near the place.
	if (FString* Holder = Victim ? ClearRaiderOf.Find(Victim) : nullptr)
	{
		const FString Key = *Holder;
		ClearRaiderOf.Remove(Victim);
		FClearLive* Live = Clears.Find(Key);
		FKeep* K = Kept.Find(Key);
		const APawn* Fell = Victim->GetPawn();
		if (Live)
		{
			Live->Raiders.RemoveAll([Victim](const TWeakObjectPtr<AController>& R) { return R.Get() == Victim; });
		}
		if (K && Live && Fell && Killer && KeyOf(Killer) == Key)
		{
			const AWowCharacter* By = Killer->GetPawn<AWowCharacter>();
			static const Wow::Balance Defaults;
			LivingOutcome(Key, K->Living.RaiderDown(FVector::Dist(Fell->GetActorLocation(), Live->Place) / 100.0, By ? By->Rules() : Defaults));
		}
		if (APawn* Body = Victim->GetPawn())
		{
			Body->SetLifeSpan(10.f);
		}
		Victim->SetLifeSpan(1.f);
		Super::OnSoldierKilled(Victim, Killer, bHead, With);
		return;
	}
	// A raider: its body lies a while, its controller goes (nothing kept).
	if (FString* Its = Victim ? RaiderOf.Find(Victim) : nullptr)
	{
		if (FEscortLive* Live = Escorts.Find(*Its))
		{
			Live->Raiders.RemoveAll([Victim](const TWeakObjectPtr<AController>& R) { return R.Get() == Victim; });
		}
		RaiderOf.Remove(Victim);
		if (APawn* Body = Victim->GetPawn())
		{
			Body->SetLifeSpan(10.f);
		}
		Victim->SetLifeSpan(1.f);
		Super::OnSoldierKilled(Victim, Killer, bHead, With);
		return;
	}
	// The gear is kept (PROJECT_NOTES.md section 4: Life mode's death), and today's takes with it; not its
	// state (evacuated, it is looked after at the base).
	KeepGear(Victim);
	if (FKeep* K = Victim ? Kept.Find(KeyOf(Victim)) : nullptr)
	{
		// A Living World parcel carried is lost with the body (the other missions go on).
		LivingOutcome(KeyOf(Victim), K->Living.Lose());
		K->bVitals = false;
		K->bSaveDue = true;
		K->bChangedSinceClaim = true;
	}
	const FString Id = CharacterIdOf(Victim);
	const AWowCharacter* Body = Victim ? Victim->GetPawn<AWowCharacter>() : nullptr;
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (Backend && Body && !Id.IsEmpty())
	{
		// The money: once per death (its own id, kept by the outbox through retries).
		Backend->QueueDeathPenalty(NewId(TEXT("death")), Id, Body->Rules().DeathMoneyPercent, TEXT("life:death"));
	}
	Super::OnSoldierKilled(Victim, Killer, bHead, With);
}

AActor* AWowLifeGameMode::ChoosePlayerStart_Implementation(AController* Player)
{
	// A base start nobody is standing on, at random; else any base start; else any start.
	TArray<APlayerStart*> Free;
	TArray<APlayerStart*> All;
	for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
	{
		if (It->PlayerStartTag != BaseTag)
		{
			continue;
		}
		All.Add(*It);
		bool bTaken = false;
		for (TActorIterator<AWowCharacter> C(GetWorld()); C && !bTaken; ++C)
		{
			bTaken = C->IsAlive() && FVector::Dist(C->GetActorLocation(), It->GetActorLocation()) < 120.0;
		}
		if (!bTaken)
		{
			Free.Add(*It);
		}
	}
	const TArray<APlayerStart*>& From = Free.IsEmpty() ? All : Free;
	return From.IsEmpty() ? Super::ChoosePlayerStart_Implementation(Player) : From[FMath::RandRange(0, From.Num() - 1)];
}


// --- Living World (docs/LIVING_WORLD.md) ------------------------------------------------------

namespace
{
FWowTalkCard ToTalkCard(const Wow::Living::Card& C)
{
	FWowTalkCard Out;
	Out.Id = UTF8_TO_TCHAR(C.Id.c_str());
	Out.Title = UTF8_TO_TCHAR(C.Title.c_str());
	Out.Brief = UTF8_TO_TCHAR(C.Brief.c_str());
	Out.Money = C.Money;
	Out.Xp = FMath::RoundToInt(C.Xp);
	for (const Wow::Living::Step& S : C.Steps)
	{
		Out.StepKinds.Add(UTF8_TO_TCHAR(Wow::Living::KindKey(S.K)));
		Out.StepLines.Add(UTF8_TO_TCHAR(S.Line.c_str()));
	}
	return Out;
}

// "ar" when the line has Arabic letters, else "en": the person answers in the player's language.
FString LanguageOf(const FString& Text)
{
	for (const TCHAR Ch : Text)
	{
		if (Ch >= 0x0600 && Ch <= 0x06FF)
		{
			return TEXT("ar");
		}
	}
	return TEXT("en");
}
} // namespace

AWowPlayerController* AWowLifeGameMode::PlayerOf(const FString& Key) const
{
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
	{
		AWowPlayerController* PC = Cast<AWowPlayerController>(It->Get());
		if (PC && KeyOf(PC) == Key)
		{
			return PC;
		}
	}
	return nullptr;
}

void AWowLifeGameMode::LivingSay(AWowPlayerController* PC, FName Npc, const FString& Text)
{
	if (!PC)
	{
		return;
	}
	auto Refuse = [PC, Npc](const TCHAR* Why) { PC->ClientLivingReply(Npc, FString(), false, Why, FWowTalkCard(), false); };
	AWowCharacter* Body = PC->GetPawn<AWowCharacter>();
	const FString Key = KeyOf(PC);
	FKeep* K = Key.IsEmpty() ? nullptr : Kept.Find(Key);
	const AWowLivingNpc* Person = AWowLivingNpc::Find(GetWorld(), Npc);
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	const UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
	if (!Body || !Body->IsAlive() || !K || !Person || !V || !Backend || !Backend->IsEnabled())
	{
		Refuse(TEXT("living.npc_busy"));
		return;
	}
	if (K->CharacterId.IsEmpty())
	{
		Refuse(TEXT("living.err_guest"));  // the people know characters the backend keeps
		return;
	}
	if (K->bLivingWaiting)
	{
		Refuse(TEXT("living.err_wait"));  // one line at a time
		return;
	}
	const Wow::Balance& B = Body->Rules();
	const double Now = GetWorld()->GetTimeSeconds();
	const double Dist = FVector::Dist(Body->GetActorLocation(), Person->GetActorLocation()) / 100.0;
	if (const char* Why = Wow::Living::CanTalk(Dist, Now - V->LastCombatAt(), Now - K->LivingLineAt, B))
	{
		Refuse(UTF8_TO_TCHAR(Why));
		return;
	}
	const std::string Line = Wow::Living::ClampLine(TCHAR_TO_UTF8(*Text), B.LivingMaxChars);
	if (Line.empty())
	{
		Refuse(TEXT("living.npc_confused"));
		return;
	}
	K->LivingLineAt = Now;
	K->bLivingWaiting = true;
	// What the person may know: where they are, the hour, the weather, the player's mission with them.
	TMap<FString, FString> Facts;
	Facts.Add(TEXT("place"), Person->Home.IsNone() ? FString(TEXT("unknown")) : Person->Home.ToString());
	Facts.Add(TEXT("hour"), FString::FromInt(FMath::FloorToInt(V->GameHour())));
	if (const AWowGameState* GS = GetGameState<AWowGameState>())
	{
		const Wow::Weather::Sky Sky = GS->SkyNow(B);
		Facts.Add(TEXT("weather"), UTF8_TO_TCHAR(Wow::Weather::KindName(Sky.Now)));
	}
	if (K->Living.Active())
	{
		// (The step now: a person sent to talk to this one knows why the player has come.)
		const Wow::Living::Step& Now0 = K->Living.Now();
		Facts.Add(TEXT("players_mission_step"), UTF8_TO_TCHAR(Wow::Living::KindKey(Now0.K)));
		Facts.Add(TEXT("mission_from"), UTF8_TO_TCHAR(K->Living.Current().Npc.c_str()));
		if (!Now0.Line.empty())
		{
			Facts.Add(TEXT("step_story"), UTF8_TO_TCHAR(Now0.Line.c_str()));
		}
	}
	// Sent here by someone (a talk step just done at this person): they know who and why.
	if (K->VisitNpc == Npc)
	{
		Facts.Add(TEXT("player_sent_by"), K->VisitFrom);
		if (!K->VisitWhy.IsEmpty())
		{
			Facts.Add(TEXT("why_sent"), K->VisitWhy);
		}
		K->VisitNpc = NAME_None;
	}
	const FString Said = UTF8_TO_TCHAR(Line.c_str());
	Backend->LivingTalk(K->CharacterId, Npc.ToString(), Said, LanguageOf(Said), Facts,
		FWowLivingTalked::CreateWeakLambda(this, [this, Key, Npc](const FWowLivingReply& R) {
			FKeep* Keep = Kept.Find(Key);
			if (Keep)
			{
				Keep->bLivingWaiting = false;
			}
			AWowPlayerController* To = PlayerOf(Key);
			if (!To)
			{
				return;
			}
			FWowTalkCard Card;
			bool bCard = false;
			if (Keep && R.Card.IsSet())
			{
				Keep->LivingOffer = R.Card;
				Card = ToTalkCard(R.Card.GetValue());
				bCard = true;
			}
			To->ClientLivingReply(Npc, R.Say, R.bCanned, R.Error, Card, bCard);
			// The line spoken (when the people are voiced): fetched, then passed to the player in parts.
			UWowBackendSubsystem* Voices = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
			if (Voices && !R.Voice.IsEmpty() && Keep)
			{
				const int32 Spoken = ++Keep->LivingVoiceLine;
				Voices->LivingVoice(R.Voice, FWowVoiceLoaded::CreateWeakLambda(this, [this, Key, Npc, Spoken](const TOptional<TArray<uint8>>& Audio) {
					FKeep* Hear = Kept.Find(Key);
					// (A newer line said meanwhile: this one is not sent.)
					if (!Audio.IsSet() || Audio->Num() == 0 || Audio->Num() > VoiceMaxBytes || !Hear || Spoken != Hear->LivingVoiceLine)
					{
						return;  // the people only write this time
					}
					const TArray<uint8>& All = Audio.GetValue();
					Hear->VoiceOut.Reset();
					for (int32 From = 0; From < All.Num(); From += VoicePartBytes)
					{
						Hear->VoiceOut.Emplace(All.GetData() + From, FMath::Min(VoicePartBytes, All.Num() - From));
					}
					Hear->VoiceNext = 0;
					Hear->VoiceNpc = Npc;
					Hear->VoiceOutLine = Spoken;
				}));
			}
		}));
}

void AWowLifeGameMode::LivingAnswer(AWowPlayerController* PC, const FString& MissionId, bool bAccept)
{
	const FString Key = KeyOf(PC);
	FKeep* K = Key.IsEmpty() ? nullptr : Kept.Find(Key);
	AWowCharacter* Body = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
	UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!K || !Backend || !K->LivingOffer.IsSet() || MissionId != UTF8_TO_TCHAR(K->LivingOffer->Id.c_str()))
	{
		return;  // not the card this player was offered
	}
	const Wow::Living::Card Card = K->LivingOffer.GetValue();
	K->LivingOffer.Reset();
	if (!bAccept)
	{
		Backend->QueueLivingState(MissionId, K->CharacterId, TEXT("failed"));
		ToastTo(Key, TEXT("living.declined"));
		return;
	}
	if (!Body || !Body->IsAlive() || !V)
	{
		return;
	}
	const Wow::Living::Outcome O = K->Living.Accept(Card, V->ClockHours(), Body->Rules());
	if (O.R != Wow::Living::Result::Accepted)
	{
		// (Busy with another, or not playable: the backend's offer is closed too.)
		Backend->QueueLivingState(MissionId, K->CharacterId, TEXT("failed"));
		ToastTo(Key, UTF8_TO_TCHAR(O.Key.c_str()));
		return;
	}
	K->bChangedSinceClaim = true;
	K->bSaveDue = true;
	Backend->QueueLivingState(MissionId, K->CharacterId, TEXT("accepted"));
	LivingOutcome(Key, O);
}

void AWowLifeGameMode::LivingAbandon(AWowPlayerController* PC)
{
	const FString Key = KeyOf(PC);
	if (FKeep* K = Key.IsEmpty() ? nullptr : Kept.Find(Key))
	{
		LivingOutcome(Key, K->Living.Abandon());
	}
}

void AWowLifeGameMode::LivingOutcome(const FString& Key, const Wow::Living::Outcome& O)
{
	FKeep* K = Kept.Find(Key);
	if (!K || O.R == Wow::Living::Result::None)
	{
		return;
	}
	// A step begins (the first, or the next): one this level cannot play (its place, post or person
	// is not here) gives the mission up at once, nothing paid; a clear's raiders come out at its
	// place (none yet, the server's raiders all out: StepLiving tries again).
	if (O.R == Wow::Living::Result::Accepted || O.R == Wow::Living::Result::StepDone)
	{
		EndClear(Key);
		K->bChangedSinceClaim = true;
		K->bSaveDue = true;
		const Wow::Living::Step& Next = K->Living.Now();
		if (!StepPlayable(Next) || (Next.K == Wow::Living::Kind::Clear && StartClear(Key, Next) < 0))
		{
			LivingOutcome(Key, K->Living.Abandon());
			return;
		}
	}
	if (!O.Key.empty())
	{
		ToastTo(Key, UTF8_TO_TCHAR(O.Key.c_str()), O.Need > 0 ? O.Got : 0);
	}
	if (O.R == Wow::Living::Result::Done || O.R == Wow::Living::Result::Failed)
	{
		// The backend pays a done mission's money and experience, once, by its id.
		if (UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr)
		{
			Backend->QueueLivingState(UTF8_TO_TCHAR(O.Mission.c_str()), K->CharacterId,
				O.R == Wow::Living::Result::Done ? TEXT("done") : TEXT("failed"));
		}
		EndClear(Key);
		K->bChangedSinceClaim = true;
		K->bSaveDue = true;
		// Its money shows once the backend has paid it.
		K->MoneyAt = 0.0;
	}
	PublishLiving(Key);
}

void AWowLifeGameMode::PublishLiving(const FString& Key)
{
	const FKeep* K = Kept.Find(Key);
	AWowCharacter* Body = Cast<AWowCharacter>(BodyOf(Key));
	UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
	if (!K || !V)
	{
		return;
	}
	const Wow::Living::Run& R = K->Living;
	if (!R.Active())
	{
		V->SetLiving(FString(), NAME_None, 0, 0, 0.f, 0, 0);
		return;
	}
	const Wow::Living::Step& S = R.Now();
	// Where to go: a job point, an escort's post (its id), a person (theirs), or nowhere (a hunt).
	const bool bDelivery = S.K == Wow::Living::Kind::Delivery;
	V->SetLiving(UTF8_TO_TCHAR(Wow::Living::KindKey(S.K)), FName(UTF8_TO_TCHAR(R.Target().c_str())), bDelivery ? (R.HasParcel() ? 1 : 0) : R.Got(),
		bDelivery ? 1 : S.Count, static_cast<float>(R.Deadline()), R.StepIndex(), static_cast<int32>(R.Current().Steps.size()));
}

void AWowLifeGameMode::StepLiving()
{
	const double Now = GetWorld()->GetTimeSeconds();
	if (Now < LivingCheckAt)
	{
		return;
	}
	LivingCheckAt = Now + 1.0;
	TArray<FString> Keys;
	Kept.GetKeys(Keys);
	for (const FString& Key : Keys)
	{
		FKeep* K = Kept.Find(Key);
		const AWowCharacter* Body = Cast<AWowCharacter>(BodyOf(Key));
		const UWowVitalsComponent* V = Body ? Body->GetVitals() : nullptr;
		if (!K || !V)
		{
			continue;
		}
		if (K->Living.Active())
		{
			LivingOutcome(Key, K->Living.Check(V->ClockHours()));
		}
		// A clear whose raiders are gone (a restart, a logout; or brought down by someone else) comes
		// back with those still to bring down.
		const FClearLive* Live = Clears.Find(Key);
		const bool bNoRaiders =
			!Live || !Live->Raiders.ContainsByPredicate([](const TWeakObjectPtr<AController>& R) { return R.IsValid() && R->GetPawn() != nullptr; });
		if (K->Living.Active() && K->Living.Now().K == Wow::Living::Kind::Clear && bNoRaiders)
		{
			Wow::Living::Step Left = K->Living.Now();
			Left.Count = FMath::Max(1, Left.Count - K->Living.Got());
			if (StartClear(Key, Left) < 0)
			{
				LivingOutcome(Key, K->Living.Abandon());
			}
		}
		// (The HUD's copy: replicated only when it changes.)
		PublishLiving(Key);
	}
}

bool AWowLifeGameMode::OnJobPointUsed(AWowCharacter* Who, FName Point)
{
	const FString Key = Who ? KeyOf(Who->GetController()) : FString();
	FKeep* K = Key.IsEmpty() ? nullptr : Kept.Find(Key);
	const Wow::Living::Kind Step = K && K->Living.Active() ? K->Living.Now().K : Wow::Living::Kind::None;
	if (Step != Wow::Living::Kind::Delivery && Step != Wow::Living::Kind::Goto)
	{
		return false;
	}
	const Wow::Living::Outcome O = K->Living.Arrive(TCHAR_TO_UTF8(*Point.ToString()));
	if (O.R == Wow::Living::Result::None)
	{
		return false;
	}
	LivingOutcome(Key, O);
	return true;
}

void AWowLifeGameMode::OnPersonUsed(AWowCharacter* Who, FName Npc)
{
	const FString Key = Who ? KeyOf(Who->GetController()) : FString();
	FKeep* K = Key.IsEmpty() ? nullptr : Kept.Find(Key);
	if (!K || !K->Living.Active())
	{
		return;
	}
	// The person sent to: they know who sent the player and why (told with the player's next line).
	const Wow::Living::Step& Now0 = K->Living.Now();
	const std::string Who0 = TCHAR_TO_UTF8(*Npc.ToString());
	if (Now0.K == Wow::Living::Kind::Talk && Now0.Npc == Who0)
	{
		K->VisitNpc = Npc;
		K->VisitFrom = UTF8_TO_TCHAR(K->Living.Current().Npc.c_str());
		K->VisitWhy = UTF8_TO_TCHAR(Now0.Line.c_str());
	}
	LivingOutcome(Key, K->Living.Talked(Who0));
}

bool AWowLifeGameMode::StepPlayable(const Wow::Living::Step& S) const
{
	auto Point = [this](const std::string& Name) {
		for (TActorIterator<AWowJobPoint> It(GetWorld()); It; ++It)
		{
			if (It->Point == FName(UTF8_TO_TCHAR(Name.c_str())))
			{
				return true;
			}
		}
		return false;
	};
	switch (S.K)
	{
	case Wow::Living::Kind::Delivery:
		return Point(S.From) && Point(S.To);
	case Wow::Living::Kind::Goto:
	case Wow::Living::Kind::Clear:
		return Point(S.Place);
	case Wow::Living::Kind::Talk:
		return AWowLivingNpc::Find(GetWorld(), FName(UTF8_TO_TCHAR(S.Npc.c_str()))) != nullptr;
	case Wow::Living::Kind::Escort:
		for (TActorIterator<AWowEscortPost> It(GetWorld()); It; ++It)
		{
			if (It->Escort == FName(UTF8_TO_TCHAR(S.Escort.c_str())))
			{
				return true;
			}
		}
		return false;
	case Wow::Living::Kind::Hunt:
		return true;  // (anywhere the animal lives)
	default:
		return false;
	}
}

void AWowLifeGameMode::OnAnimalKilled(AController* Killer, FName Animal)
{
	const FString Key = KeyOf(Killer);
	FKeep* K = Key.IsEmpty() ? nullptr : Kept.Find(Key);
	if (K && K->Living.Active())
	{
		LivingOutcome(Key, K->Living.Killed(TCHAR_TO_UTF8(*Animal.ToString())));
	}
}

int32 AWowLifeGameMode::StartClear(const FString& Key, const Wow::Living::Step& Card)
{
	// The place: the job point of that name in this level.
	const AWowJobPoint* At = nullptr;
	for (TActorIterator<AWowJobPoint> It(GetWorld()); It; ++It)
	{
		if (It->Point == FName(UTF8_TO_TCHAR(Card.Place.c_str())))
		{
			At = *It;
			break;
		}
	}
	if (!At)
	{
		UE_LOG(LogTemp, Warning, TEXT("Life: a clear at '%s', but no such job point in the level"), UTF8_TO_TCHAR(Card.Place.c_str()));
		return -1;
	}
	EndClear(Key);
	FClearLive Live;
	Live.Place = At->GetActorLocation();
	const int32 Count = FMath::Min(Card.Count, MaxRaiders - RaiderOf.Num() - ClearRaiderOf.Num());
	for (int32 I = 0; I < Count; ++I)
	{
		FActorSpawnParameters Params;
		Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
		AWowBotController* Bot = GetWorld()->SpawnActor<AWowBotController>(BotControllerClass ? *BotControllerClass : AWowBotController::StaticClass(), Params);
		if (!Bot)
		{
			continue;
		}
		if (AWowPlayerState* PS = Bot->GetPlayerState<AWowPlayerState>())
		{
			PS->Team = RaiderTeam;
			PS->SetPlayerName(TEXT("RAIDER"));
		}
		// Around the place, on walkable ground (the navigation mesh), else traced down.
		const double Angle = 2.0 * PI * static_cast<double>(I) / FMath::Max(1, Count);
		FVector Spot = Live.Place + FVector(FMath::Cos(Angle), FMath::Sin(Angle), 0.0) * 1500.0;
		FNavLocation OnNav;
		UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
		FHitResult Ground;
		if (Nav && Nav->ProjectPointToNavigation(Spot, OnNav, FVector(600.0, 600.0, 3000.0)))
		{
			Spot = OnNav.Location;
		}
		else if (GetWorld()->LineTraceSingleByObjectType(Ground, Spot + FVector(0.0, 0.0, 3000.0), Spot - FVector(0.0, 0.0, 3000.0),
					 FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			Spot = Ground.ImpactPoint;
		}
		Spot.Z += 100.0;
		const FRotator Facing(0.0, (Live.Place - Spot).Rotation().Yaw, 0.0);
		Bot->SetControlRotation(Facing);
		APawn* Raider = SpawnDefaultPawnAtTransform(Bot, FTransform(Facing, Spot));
		if (!Raider)
		{
			Bot->Destroy();
			continue;
		}
		Bot->Possess(Raider);
		SetPlayerDefaults(Raider);
		Live.Raiders.Add(Bot);
		ClearRaiderOf.Add(Bot, Key);
	}
	if (Live.Raiders.Num() == 0)
	{
		return 0;  // the server's raiders are all out (escorts' raids): tried again in a second
	}
	Clears.Add(Key, Live);
	return 1;
}

void AWowLifeGameMode::EndClear(const FString& Key)
{
	FClearLive Live;
	if (!Clears.RemoveAndCopyValue(Key, Live))
	{
		return;
	}
	for (const TWeakObjectPtr<AController>& R : Live.Raiders)
	{
		if (AController* Bot = R.Get())
		{
			ClearRaiderOf.Remove(Bot);
			if (APawn* Raider = Bot->GetPawn())
			{
				Raider->Destroy();
			}
			Bot->Destroy();
		}
	}
	// (And any entry whose controller is already gone: a stale address must never match another.)
	for (auto It = ClearRaiderOf.CreateIterator(); It; ++It)
	{
		if (It.Value() == Key)
		{
			It.RemoveCurrent();
		}
	}
}

void AWowLifeGameMode::StepVoices()
{
	for (TPair<FString, FKeep>& Pair : Kept)
	{
		FKeep& K = Pair.Value;
		if (K.VoiceNext >= K.VoiceOut.Num())
		{
			continue;
		}
		AWowPlayerController* Hearer = PlayerOf(Pair.Key);
		if (!Hearer)
		{
			K.VoiceOut.Reset();  // gone: the line with it
			K.VoiceNext = 0;
			continue;
		}
		Hearer->ClientLivingVoice(K.VoiceNpc, K.VoiceOutLine, K.VoiceNext, K.VoiceOut.Num(), K.VoiceOut[K.VoiceNext]);
		if (++K.VoiceNext >= K.VoiceOut.Num())
		{
			K.VoiceOut.Reset();
			K.VoiceNext = 0;
		}
	}
}
