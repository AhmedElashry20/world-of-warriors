#include "AI/WowBotController.h"

#include "AI/WowOpenGround.h"

#include "AI/WowSquads.h"
#include "Combat/WowMedView.h"
#include "Combat/WowPickup.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Combat/WowThrowable.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerStart.h"
#include "NavigationPath.h"
#include "Navigation/PathFollowingComponent.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"
#include "Player/WowInputFrame.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowDrop.h"
#include "Rules/WowLife.h"
#include "Rules/WowMatch.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowDoors.h"
#include "World/WowPlane.h"
#include "World/WowStreetHarm.h"

#include <algorithm>

namespace
{
	// The static world for the brain: its line of sight, and the ground it can walk on.
	class FWorldSight final : public Wow::Ai::IAiWorld
	{
	public:
		FWorldSight(UWorld* InWorld, const APawn* InSelf) : World(InWorld), Self(InSelf) {}

		virtual bool Clear(const Wow::Vec3& From, const Wow::Vec3& To) const override
		{
			const FVector A = WowConvert::ToUnreal(From);
			const FVector B = WowConvert::ToUnreal(To);
			// Smoke hides as a wall does.
			UWowSmokeSubsystem* Smoke = World->GetSubsystem<UWowSmokeSubsystem>();
			if (Smoke && Smoke->Blocks(A, B))
			{
				return false;
			}
			FCollisionQueryParams Params(SCENE_QUERY_STAT(WowBotSight), false, Self);
			return !World->LineTraceTestByObjectType(A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
		}

		virtual bool Stand(const Wow::Vec3& Near, double Within, Wow::Vec3& Out) const override
		{
			UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
			const ANavigationData* Ground = Nav ? Nav->GetNavDataForProps(Self->GetNavAgentPropertiesRef(), Self->GetNavAgentLocation()) : nullptr;
			FNavLocation On;
			if (!Ground || !Nav->ProjectPointToNavigation(WowConvert::ToUnreal(Near), On, FVector(Within * 100.0, Within * 100.0, 300.0), Ground))
			{
				return false;
			}
			const FVector Feet = Self->GetNavAgentLocation();
			if (Within <= 1.5)
			{
				// A few steps: nothing in the way of them.
				FVector Hit;
				if (UNavigationSystemV1::NavigationRaycast(World, Feet, On.Location, Hit))
				{
					return false;
				}
			}
			else
			{
				// Not inside a shut house or on a roof nothing leads to.
				FPathFindingQuery Query(Self->GetController(), *Ground, Feet, On.Location);
				Query.SetAllowPartialPaths(false);
				if (!Nav->TestPathSync(Query))
				{
					return false;
				}
			}
			Out = WowConvert::ToRules(On.Location);
			return true;
		}

	private:
		UWorld* World;
		const APawn* Self;
	};

	// The middle of a soldier's chest and his eyes over his feet, by stance.
	double ChestOf(int32 Stance) { return Stance == 0 ? 1.3 : (Stance == 1 ? 0.8 : (Stance == 2 ? 0.22 : 0.4)); }
	double EyesOf(int32 Stance) { return Stance == 0 ? 1.55 : (Stance == 1 ? 1.02 : (Stance == 2 ? 0.35 : 0.7)); }
}

AWowBotController::AWowBotController()
{
	bWantsPlayerState = true;
	PrimaryActorTick.bCanEverTick = true;
	// The brain aims (pitch included); the controller must not reset the view to the body's.
	bSetControlRotationFromPawnOrientation = false;
}

void AWowBotController::OnPossess(APawn* InPawn)
{
	Super::OnPossess(InPawn);
	if (!Brain)
	{
		Brain = MakeUnique<Wow::Ai::Brain>(static_cast<uint64>(GetUniqueID()));
		Thrower = MakeUnique<Wow::Ai::Thrower>(static_cast<uint64>(GetUniqueID()));
	}
	Throw = Wow::Ai::ThrowPlan();
	HoldLeft = 0.0;
	bReleasing = false;
	bPistol = false;
	bLandAt = false;
	bOffRoof = false;
	Errand = nullptr;
	NotThat.Reset();
	bAtErrand = false;
	JamRun = 0;
	JamFor = 0.0;
	LastMoveGoal = FVector(FLT_MAX);
	Brain->Fresh();
	Brain->Skill = Skill;
	PlanRounds();
	// (Its path pushes its body as a player's stick does: the same weight to start and to stop.)
	if (UNavMovementComponent* Legs = InPawn ? Cast<UNavMovementComponent>(InPawn->GetMovementComponent()) : nullptr)
	{
		Legs->GetNavMovementProperties()->bUseAccelerationForPaths = true;
	}
	if (PatrolPoints.IsEmpty())
	{
		for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
		{
			PatrolPoints.Add(It->GetActorLocation());
		}
	}
}

void AWowBotController::PlanRounds()
{
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	const int32 Side = Mine ? Mine->Team : -1;
	if (Side != 0 && Side != 1)
	{
		return;
	}
	FVector Ends[2];
	if (!WowGround::Ends(GetWorld(), Ends))
	{
		return;
	}
	// Its place in the row of its side's bots: the lanes are shared out evenly.
	int32 Mates = 0;
	int32 Before = 0;
	for (TActorIterator<AWowBotController> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		if (PS && PS->Team == Side)
		{
			++Mates;
			Before += FMath::Abs(PS->MatchId) < FMath::Abs(Mine->MatchId) ? 1 : 0;
		}
	}
	const double Lane = Mates > 1 ? -1.0 + 2.0 * Before / (Mates - 1) : 0.0;
	Brain->Round.Begin(WowConvert::ToRules(Ends[Side]), WowConvert::ToRules(Ends[1 - Side]), Lane);
}

void AWowBotController::HearShot(const FVector& From, const AController* By)
{
	if (Brain && GetPawn())
	{
		const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
		const AWowPlayerState* Theirs = By ? By->GetPlayerState<AWowPlayerState>() : nullptr;
		const bool bMate = Mine && Theirs && Mine->Team >= 0 && Mine->Team == Theirs->Team;
		Brain->HearShot(WowConvert::ToRules(From), WowConvert::ToRules(GetPawn()->GetActorLocation()), bMate);
		UWowSquads* Squads = GetWorld()->GetSubsystem<UWowSquads>();
		if (!bMate && Squads && FVector::Dist(From, GetPawn()->GetActorLocation()) < Wow::Ai::Senses::Hearing * 100.0)
		{
			Squads->Seen(this, From, false);
		}
	}
}

Wow::Vec2 AWowBotController::LandAt(const Wow::Vec2& Want)
{
	// On the ground, with a way on from it: a roof is a place to be shot at and no way down.
	if (!bLandAt || (Want - LandWant).Length() > 5.0)
	{
		bLandAt = true;
		LandWant = LandSpot = Want;
		FVector Ground;
		double Floor = 0.0;
		if (const TActorIterator<APlayerStart> Start(GetWorld()); Start)
		{
			Floor = Start->GetActorLocation().Z;
		}
		if (WowGround::Open(GetWorld(), WowConvert::GroundToUnreal(Want, Floor), 12000.0, 600.0, Ground, true))
		{
			LandSpot = WowConvert::GroundToRules(Ground);
		}
	}
	return LandSpot;
}

bool AWowBotController::Fetch(double DeltaSeconds, const AWowGameMode& Mode, FVector& Out)
{
	const AWowCharacter* Me = GetPawn<AWowCharacter>();
	const FVector Feet = Me->FeetLocation();
	bAtErrand = false;
	if (const AWowPickup* It = Errand.Get())
	{
		const FVector At = It->GetActorLocation();
		const bool bNear = FVector::Dist2D(Feet, At) < 270.0 && FMath::Abs(Feet.Z - At.Z) < 150.0;
		ErrandLeft -= DeltaSeconds;
		ErrandNear += bNear ? DeltaSeconds : 0.0;
		if (ErrandLeft > 0.0 && ErrandNear < 3.0)
		{
			bAtErrand = bNear;
			Out = bNear ? At : ErrandAt;
			return true;
		}
		// (On a shelf he does not reach, behind a counter, on a way that is none.)
		NotThat.Add(It);
		Errand = nullptr;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	if (Now < FetchAt)
	{
		return false;
	}
	FetchAt = Now + FMath::FRandRange(0.7, 1.1);
	TArray<const AWowPickup*, TInlineAllocator<32>> Mates;
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	for (TActorIterator<AWowBotController> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* Theirs = *It != this && It->GetErrand() ? It->GetPlayerState<AWowPlayerState>() : nullptr;
		if (Theirs && Mine && Theirs->Team == Mine->Team)
		{
			Mates.Add(It->GetErrand());
		}
	}
	const AWowPickup* Want = Mode.BotFetches(this, [&](const AWowPickup& P) { return !NotThat.Contains(&P) && !Mates.Contains(&P); });
	const UNavigationSystemV1* Nav = Want ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld()) : nullptr;
	const ANavigationData* Data = Nav ? Nav->GetDefaultNavDataInstance() : nullptr;
	if (!Data)
	{
		return false;
	}
	FNavLocation From, To;
	const bool bGround = Nav->ProjectPointToNavigation(Feet, From, FVector(150.0, 150.0, 200.0));
	if (!bGround)
	{
		return false;  // (not his doing: FindWayOut)
	}
	FPathFindingResult Way;
	if (Nav->ProjectPointToNavigation(Want->GetActorLocation(), To, FVector(200.0, 200.0, 140.0)))
	{
		Way = const_cast<UNavigationSystemV1*>(Nav)->FindPathSync(FPathFindingQuery(this, *Data, From.Location, To.Location));
	}
	if (!Way.IsSuccessful() || !Way.Path.IsValid() || Way.Path->IsPartial())
	{
		NotThat.Add(Want);
		FetchAt = Now + 0.15;
		return false;
	}
	Errand = Want;
	ErrandAt = To.Location;
	ErrandNear = 0.0;
	ErrandLeft = 10.0 + Way.Path->GetLength() / 250.0;
	Out = ErrandAt;
	return true;
}

FString AWowBotController::Tell() const
{
	const AWowCharacter* Me = GetPawn<AWowCharacter>();
	const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
	if (!Me || !Nav)
	{
		return FString();
	}
	const FVector Feet = Me->FeetLocation();
	FNavLocation On;
	const bool bOn = Nav->ProjectPointToNavigation(Feet, On, FVector(45.0, 45.0, 60.0));
	FVector Goal = Feet;
	if (const AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		Mode->BotGoal(this, Goal);
	}
	return FString::Printf(TEXT("move mode %d/%d, %s the mesh, stray %d (%d tries), goal %.0f m off and %.0f up, path %d, speed %.0f"), static_cast<int32>(Me->GetCharacterMovement()->MovementMode),
		static_cast<int32>(Me->GetCharacterMovement()->CustomMovementMode), bOn ? TEXT("on") : TEXT("off"), bStray ? 1 : 0, StrayTries, FVector::Dist2D(Goal, Feet) / 100.0, (Goal.Z - Feet.Z) / 100.0,
		static_cast<int32>(GetMoveStatus()), Me->GetVelocity().Size());
}

const AWowCharacter* AWowBotController::ToHelp(const AWowCharacter* Me) const
{
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	const AWowCharacter* Down = nullptr;
	double Best = 4000.0;
	TArray<const AWowCharacter*> Mates;
	for (TActorIterator<AWowCharacter> It(GetWorld()); Mine && It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		if (*It == Me || !It->IsAlive() || !PS || PS->Team != Mine->Team)
		{
			continue;
		}
		Mates.Add(*It);
		const double D = FVector::Dist(It->GetActorLocation(), Me->GetActorLocation());
		if (It->IsKnocked() && D < Best)
		{
			Best = D;
			Down = *It;
		}
	}
	// (One goes, the nearest; the others keep watch.)
	for (const AWowCharacter* M : Mates)
	{
		if (Down && !M->IsKnocked() && !M->IsPlayerControlled() && FVector::Dist(M->GetActorLocation(), Down->GetActorLocation()) < Best)
		{
			return nullptr;
		}
	}
	return Down;
}

// Where no way leads from: on a crate or a car he got onto, or shut in (a shop he crawled into under its
// half drawn shutter). Straight to the nearest ground that is joined to the streets then, low or over it.
void AWowBotController::FindWayOut()
{
	AWowCharacter* Me = GetPawn<AWowCharacter>();
	const double Now = GetWorld()->GetTimeSeconds();
	if (Now < MeshAt)
	{
		return;
	}
	const bool bWas = bStray;
	MeshAt = Now + (bWas ? 0.5 : 1.5);
	bStray = false;
	bStrayLow = false;
	const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(GetWorld());
	const ANavigationData* Ground = Nav ? Nav->GetNavDataForProps(GetNavAgentPropertiesRef(), Me->GetNavAgentLocation()) : nullptr;
	const TActorIterator<APlayerStart> Start(GetWorld());
	FNavLocation Street;
	if (!Ground || !Start || !Nav->ProjectPointToNavigation(Start->GetActorLocation(), Street, FVector(200.0, 200.0, 400.0), Ground) || Me->TraverseKind() != Wow::Movement::Traverse::None || Me->GetVelocity().Size2D() > (bWas ? 500.0 : 60.0) || Wow::Drop::InAir(Me->DropPhase()))
	{
		bStray = bWas && Me->TraverseKind() != Wow::Movement::Traverse::None;
		return;
	}
	const FVector Feet = Me->FeetLocation();
	auto Joined = [&](const FVector& At, const FVector& Within, FVector& Out)
	{
		FNavLocation On;
		if (!Nav->ProjectPointToNavigation(At, On, Within, Ground))
		{
			return false;
		}
		Out = On.Location;
		FPathFindingQuery Query(this, *Ground, On.Location, Street.Location);
		Query.SetAllowPartialPaths(false);
		return Nav->TestPathSync(Query);
	};
	FVector On;
	if (Joined(Feet, FVector(45.0, 45.0, 60.0), On))
	{
		StrayTries = 0;
		bOffRoof = false;
		return;
	}
	// The nearest there is: clear for a man on his feet, or bent, or over what is in the way.
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowBotWayOut), false, Me);
	const FCollisionObjectQueryParams Solid(FCollisionObjectQueryParams::AllStaticObjects);
	double Best = -1.0;
	const double Turn = FMath::FRand() * UE_TWO_PI;
	for (const double R : {130.0, 220.0, 320.0, 450.0, 620.0})
	{
		for (int32 K = 0; K < 16; ++K)
		{
			const double A = Turn + K * UE_TWO_PI / 16.0;
			FVector To;
			if (!Joined(Feet + FVector(FMath::Cos(A), FMath::Sin(A), 0.0) * R, FVector(50.0, 50.0, 400.0), To))
			{
				continue;
			}
			const FVector Up(0.0, 0.0, 1.0);
			auto Open = [&](double Low, double High)
			{
				FHitResult Hit;
				const FCollisionShape Body = FCollisionShape::MakeCapsule(28.f, static_cast<float>((High - Low) * 0.5));
				return !GetWorld()->SweepSingleByObjectType(Hit, Feet + Up * (Low + High) * 0.5, FVector(To.X, To.Y, Feet.Z) + Up * (Low + High) * 0.5, FQuat::Identity, Solid, Body, Params);
			};
			const bool bUpright = Open(45.0, 175.0);
			const bool bBent = !bUpright && Open(45.0, 115.0);
			const bool bOver = !bUpright && !bBent && Open(125.0, 185.0);
			// (What was tried and did not do gives way to the rest.)
			const double Score = (bUpright ? 4.0 : (bBent ? 3.0 : (bOver ? 2.0 : 0.5))) - R * 0.002 + FMath::FRand() * StrayTries * 0.4;
			if (Score > Best)
			{
				Best = Score;
				StrayTo = To;
				bStrayLow = bBent;
				bStray = true;
			}
		}
		if (Best > 1.5 && StrayTries < 4)
		{
			break;
		}
	}
	// None: he is on a roof, or the like. The nearest street lower down, over the edge (the canopy opens again).
	if (!bStray && Me->HasCanopy())
	{
		// (Looked for about the streets' own height: a tower's roof is farther over them than any such look reaches down.)
		const FVector Under(Feet.X, Feet.Y, FMath::Min(Feet.Z, Street.Location.Z + 3000.0));
		for (const double R : {900.0, 1300.0, 1900.0, 2800.0, 4200.0, 6000.0, 8500.0})
		{
			for (int32 K = 0; K < 16 && !bStray; ++K)
			{
				const double A = Turn + K * UE_TWO_PI / 16.0;
				FVector To;
				if (Joined(Under + FVector(FMath::Cos(A), FMath::Sin(A), 0.0) * R, FVector(150.0, 150.0, 6000.0), To) && To.Z < Feet.Z - 250.0)
				{
					StrayTo = To;
					bStray = true;
				}
			}
			if (bStray)
			{
				break;
			}
		}
	}
	if (bStray)
	{
		++StrayTries;
		MeshAt = Now + 0.8;
		HopLeft = bStrayLow || StrayTries % 2 == 0 ? 0.0 : 0.4;
	}
}

void AWowBotController::Walk(const Wow::Ai::Intent& I, float DeltaSeconds)
{
	AWowCharacter* Me = GetPawn<AWowCharacter>();
	const FVector Here = Me->GetActorLocation();
	const double Now = GetWorld()->GetTimeSeconds();
	const FVector Goal = WowConvert::ToUnreal(I.MoveTo);
	HopLeft = FMath::Max(0.0, HopLeft - DeltaSeconds);
	AsideLeft = FMath::Max(0.0, AsideLeft - DeltaSeconds);
	if (I.bMove && !Me->HandsBusy())
	{
		// (A shut door on his way: he opens it, as a player does, with a hand free for it.)
		if (AWowDoors* Doors = AWowDoors::Of(GetWorld()))
		{
			const FVector Going = Me->GetVelocity().Size2D() > 30.0 ? Me->GetVelocity() : Me->GetLastMovementInputVector();
			Doors->WalkInto(Me->FeetLocation(), Going);
		}
	}
	if (bStray && I.bMove)
	{
		StopMovement();
		LastMoveGoal = FVector(FLT_MAX);
		Me->AddMovementInput((StrayTo - Here).GetSafeNormal2D(), 1.f);
		return;
	}
	if (!I.bMove || I.bStep)
	{
		if (LastMoveGoal.X != FLT_MAX)
		{
			StopMovement();
			LastMoveGoal = FVector(FLT_MAX);
		}
		if (I.bMove)
		{
			Me->AddMovementInput((Goal - Here).GetSafeNormal2D(), 1.f);
		}
		JamFor = 0.0;
		JamRun = 0;
		JamAt = Here;
		return;
	}
	// A new way when the goal has moved, by more the further off it is; or when the last one ended
	// short of it.
	const bool bIdle = GetMoveStatus() == EPathFollowingStatus::Idle;
	const double Replan = FMath::Clamp(FVector::Dist(Goal, Here) * 0.2, ReplanLeast, ReplanMost);
	if (FVector::DistSquared(Goal, LastMoveGoal) > FMath::Square(Replan) || (bIdle && Now - AskedAt > 0.4))
	{
		AskedAt = Now;
		LastMoveGoal = Goal;
		if (MoveToLocation(Goal, 25.f, false, true, true) == EPathFollowingRequestResult::Failed)
		{
			Brain->GiveUpWay();
			LastMoveGoal = FVector(FLT_MAX);
			return;
		}
	}
	// Getting nowhere: first over it (a step, a low wall), then to one side of it, then not there.
	const double Gone = FVector::Dist2D(Here, JamAt);
	if (Gone > JamMove || Me->TraverseKind() != Wow::Movement::Traverse::None)
	{
		JamRun = Gone > JamFree ? 0 : JamRun;
		JamAt = Here;
		JamFor = 0.0;
	}
	else if ((JamFor += DeltaSeconds) > JamAfter)
	{
		JamFor = 0.0;
		++JamRun;
		HopLeft = 0.5;
		LastMoveGoal = FVector(FLT_MAX);
		if (JamRun >= 2)
		{
			AsideLeft = FMath::FRandRange(0.7f, 1.3f);
			AsideWay = FMath::RandBool() ? 1.0 : -1.0;
		}
		if (JamRun >= 3)
		{
			JamRun = 0;
			Brain->GiveUpWay();
		}
	}
	if (AsideLeft > 0.0)
	{
		Me->AddMovementInput(FVector::CrossProduct(FVector::UpVector, (Goal - Here).GetSafeNormal2D()) * AsideWay, 1.5f);
	}
	// Not into each other's backs.
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const FVector Off = Here - It->GetActorLocation();
		if (*It != Me && It->IsAlive() && Off.SizeSquared() < FMath::Square(150.0) && Mine && It->GetPlayerState<AWowPlayerState>()
			&& It->GetPlayerState<AWowPlayerState>()->Team == Mine->Team)
		{
			Me->AddMovementInput(Off.GetSafeNormal2D(), 0.6f);
		}
	}
}

void AWowBotController::StandBy(const FVector& Facing, float DeltaSeconds)
{
	AWowCharacter* Me = GetPawn<AWowCharacter>();
	if (LastMoveGoal.X != FLT_MAX)
	{
		StopMovement();
		LastMoveGoal = FVector(FLT_MAX);
	}
	HoldLeft = 0.0;
	bReleasing = false;
	const AWowPlayerState* PS = GetPlayerState<AWowPlayerState>();
	const int32 Id = PS ? FMath::Abs(PS->MatchId) : 0;
	// The way out, a look to the side now and then, the muzzle down; every other man on a knee.
	const double Now = GetWorld()->GetTimeSeconds();
	const FRotator Want(-16.0, (Facing - Me->GetActorLocation()).Rotation().Yaw + 24.0 * FMath::Sin(Now * 0.45 + Id * 1.9), 0.0);
	SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), Want, DeltaSeconds, 70.f));
	FWowInputFrame Frame;
	Frame.Seq = ++Seq;
	Frame.Yaw = static_cast<float>(GetControlRotation().Yaw);
	Frame.Pitch = static_cast<float>(FRotator::NormalizeAxis(GetControlRotation().Pitch));
	Frame.Buttons = Id % 2 == 0 ? Wow::Input::Crouch : 0u;
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		Frame.ViewTick = static_cast<float>(GS->ViewTick());
	}
	Me->ApplyInput(Frame, DeltaSeconds);
}

void AWowBotController::Hurt(float Amount, float MaxHealth, const FVector& From)
{
	if (Brain)
	{
		Brain->TakeDamage(Amount, MaxHealth, WowConvert::ToRules(From));
	}
}

void AWowBotController::HearReport(const FVector& At)
{
	const AWowCharacter* Me = GetPawn<AWowCharacter>();
	if (Brain && Me && Me->IsAlive())
	{
		Brain->HearReport(WowConvert::ToRules(At), WowConvert::ToRules(Me->GetActorLocation()));
	}
}

void AWowBotController::TellFriendDown(UWorld* World, const AController* Victim, const FVector& Where)
{
	const AWowPlayerState* Fallen = Victim ? Victim->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!World || !Fallen)
	{
		return;
	}
	for (TActorIterator<AWowBotController> It(World); It; ++It)
	{
		const AWowPlayerState* Theirs = It->GetPlayerState<AWowPlayerState>();
		const AWowCharacter* Body = It->GetPawn<AWowCharacter>();
		if (*It != Victim && Theirs && Theirs->Team == Fallen->Team && Body && Body->IsAlive() && It->Brain)
		{
			It->Brain->FriendDown(WowConvert::ToRules(Where), WowConvert::ToRules(Body->GetActorLocation()));
		}
	}
}

void AWowBotController::NoteAttacker(AController* By)
{
	if (By && By != this)
	{
		Attacker = By;
		AttackedAt = GetWorld()->GetTimeSeconds();
	}
}

bool AWowBotController::HurtBy(const AController* C, double Seconds) const
{
	return C && Attacker.Get() == C && GetWorld()->GetTimeSeconds() - AttackedAt <= Seconds;
}

void AWowBotController::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	AWowCharacter* Me = GetPawn<AWowCharacter>();
	if (!Brain || !Me || !Me->IsAlive())
	{
		return;
	}
	// Aboard the plane: up the ramp to its seat, on its feet as the ramp opens, out at its own point.
	if (AWowPlane* Plane = Me->DropPhase() == Wow::Drop::Phase::Plane ? AWowPlane::In(GetWorld()) : nullptr)
	{
		bool bLeap = false;
		bool bHurry = false;
		const FVector Way = Plane->BotWish(Me, bLeap, bHurry);
		Me->AddMovementInput(Way);
		Cast<UWowMovementComponent>(Me->GetCharacterMovement())->bWantsToSprint = bHurry;
		if (bLeap)
		{
			Cast<UWowMovementComponent>(Me->GetCharacterMovement())->RunOut();
		}
		const FRotator Look(0.0, Way.IsNearlyZero() ? Plane->BotFaces(Me) : Way.Rotation().Yaw, 0.0);
		SetControlRotation(FMath::RInterpTo(GetControlRotation(), Look, DeltaSeconds, 5.f));
		return;
	}
	if (const AWowGameMode* Referee = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		FVector Facing;
		if (Referee->StandsBy(this, Facing))
		{
			StandBy(Facing, DeltaSeconds);
			return;
		}
	}
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	// What the bot might know about: every living enemy soldier (the senses decide what it does).
	std::vector<Wow::Ai::Contact> Enemies;
	std::vector<Wow::Vec3> Friends;
	TMap<int32, const AWowCharacter*> Seen;  // the contacts' bodies by their id
	Wow::Ai::Contact Watched;  // whom it, a sentry, has yet to make out
	bool bWatched = false;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowCharacter* Other = *It;
		const AWowPlayerState* Theirs = Other->GetPlayerState<AWowPlayerState>();
		if (Other == Me || !Other->IsAlive() || Other->DropPhase() == Wow::Drop::Phase::Plane)
		{
			continue;
		}
		if (Mine && Theirs && Mine->Team == Theirs->Team)
		{
			Friends.push_back(WowConvert::ToRules(Other->GetActorLocation()) - Wow::Vec3{0.0, 0.9, 0.0});
			continue;
		}
		const AWowGameMode* Judge = GetWorld()->GetAuthGameMode<AWowGameMode>();
		if (Judge && !Judge->BotMayTarget(this, Other))
		{
			continue;
		}
		Wow::Ai::Contact C;
		C.Id = Theirs ? Theirs->MatchId : static_cast<int>(Other->GetUniqueID());
		Seen.Add(C.Id, Other);
		const Wow::Pose P = Other->CurrentPose();
		C.Position = P.Feet;
		C.Stance = P.Stance;
		C.ChestHeight = P.Stance == Wow::Movement::Stand ? 1.3 : (P.Stance == Wow::Movement::Crouch ? 0.8 : 0.22);
		C.Speed = Other->GetVelocity().Size2D() / 100.0;
		const UWowMovementComponent* Move = Cast<UWowMovementComponent>(Other->GetCharacterMovement());
		C.bSprinting = Move && Move->CanSprintNow();
		C.Tactical = Other->GetVitals() ? Other->GetVitals()->GetTactical() : 5.0;
		C.ChestHeight = ChestOf(P.Stance);
		C.EyeHeight = EyesOf(P.Stance);
		C.bFiring = Other->GetWeapon() && GetWorld()->GetTimeSeconds() - Other->GetWeapon()->GetShotAt() < 0.5;
		C.bBot = !Other->IsPlayerControlled();
		C.bHelpless = Other->IsKnocked();
		// (Somebody just back is left a moment.)
		C.bSpawnProtected = Other->GetGameTimeSinceCreation() < 2.5f;
		if (Judge && Judge->BotIsWary(this, Other))
		{
			Watched = C;
			bWatched = true;
			continue;
		}
		Enemies.push_back(C);
	}
	// Nothing going on: the mode's objective (a flag, the hardpoint), else its own patrol.
	std::vector<Wow::Vec3> Patrol;
	const AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	FVector Goal;
	Brain->bObjective = Mode && ((Brain->Mode == Wow::Ai::State::Patrol && Fetch(DeltaSeconds, *Mode, Goal)) || Mode->BotGoal(this, Goal));
	FVector Kept = FVector::ZeroVector;
	Brain->bGuard = Mode && Mode->BotGuards(this, Kept);
	Brain->GuardAt = WowConvert::ToRules(Kept);
	if (Brain->bObjective)
	{
		Patrol.push_back(WowConvert::ToRules(Goal));
	}
	else
	{
		for (const FVector& P : PatrolPoints)
		{
			Patrol.push_back(WowConvert::ToRules(P));
		}
	}
	const UWowVitalsComponent* V = Me->GetVitals();
	const double HealthShare = V && V->GetMaxHealth() > 0.f ? V->GetHealth() / V->GetMaxHealth() : 1.0;
	const FWorldSight Sight(GetWorld(), Me);
	// Dust, a sandstorm and rain shorten its sight as they do a player's (the same clock-made sky);
	// the rain's noise covers footsteps.
	const Wow::Weather::Sky Sky = AWowGameState::SkyIn(GetWorld(), Me->Rules());
	Brain->SightScale = Wow::Weather::SightIn(Sky, Me->Rules());
	Brain->HearScale = Wow::Weather::HearingIn(Sky, Me->Rules());
	// Where there is an hour (Life mode's world, a match with a time of its own): at night it sees less.
	if (const AWowGameState* Clock = GetWorld()->GetGameState<AWowGameState>())
	{
		if (const double Hour = Clock->HourNow(Me->Rules()); Hour >= 0.0)
		{
			bNight = Wow::Needs::IsNight(Hour, Me->Rules());
		}
	}
	if (bWatched)
	{
		Notice.Tick(DeltaSeconds, WowConvert::ToRules(Me->EyeLocation()), WowConvert::YawToRules(GetControlRotation().Yaw), Watched, bNight, Sight,
			Brain->SightScale, Brain->HearScale);
		if (Notice.IsFull())
		{
			Enemies.push_back(Watched);
		}
	}
	else
	{
		Notice = Wow::Ai::Notice();
	}
	Brain->bWary = Notice.IsWary();
	Brain->WaryAt = Notice.Where();
	// What it knows of itself.
	const UWowWeaponComponent* Kitbag = Me->GetWeapon();
	const Wow::Loadout* Kit = Kitbag ? Kitbag->GetLoadout() : nullptr;
	Brain->Body = Wow::Ai::Self();
	Brain->Body.Health = V ? V->GetHealth() : 100.0;
	Brain->Body.Speed = Me->GetVelocity().Size2D() / 100.0;
	if (Kit)
	{
		const Wow::WeaponSim& Held = Kit->Current();
		Brain->Body.Ammo = Held.Ammo;
		Brain->Body.Magazine = Held.Data.Magazine;
		Brain->Body.bReloading = Held.IsReloading();
		Brain->Body.bBleeding = Kit->bBleeding;
		Brain->Body.bLimbHurt = Kit->bLimbHurt;
		Brain->Body.bHasCure = !Kit->HealChoice().empty();
		Brain->Body.bTreating = Kit->HealLeft > 0.0;
		Brain->Body.Pills = Kit->Pills;
		Brain->Body.Boost = Kit->Boost;
		Brain->Body.bBusy = Kit->IsBusy();
	}
	// Live grenades about: seen, or heard to drop close by.
	Brain->Dangers.clear();
	for (TActorIterator<AWowThrowable> It(GetWorld()); It; ++It)
	{
		const double Off = FVector::Dist(It->GetActorLocation(), Me->GetActorLocation());
		if (It->GetKind() == Wow::Throwables::Frag && Off < Wow::Ai::Brain::GrenadeFlee * 100.0
			&& (Off < 400.0 || Sight.Clear(WowConvert::ToRules(Me->EyeLocation()), WowConvert::ToRules(It->GetActorLocation() + FVector(0.0, 0.0, 12.0)))))
		{
			Brain->Dangers.push_back(WowConvert::ToRules(It->GetActorLocation()));
		}
	}
	// A fire he stands still in (through one on his way he runs on, as anybody does).
	FVector Flame;
	if (const UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>(); Streets && Me->GetVelocity().Size2D() < 200.0 && Streets->InFire(Me->FeetLocation(), &Flame))
	{
		Brain->Dangers.push_back(WowConvert::ToRules(Flame));
	}
	const Wow::Ai::State Was = Brain->Mode;
	Wow::Ai::Intent I = Brain->Think(DeltaSeconds, WowConvert::ToRules(Me->FeetLocation()),
		WowConvert::ToRules(Me->EyeLocation()), WowConvert::YawToRules(GetControlRotation().Yaw), HealthShare, bNight,
		Enemies, Patrol, Sight);

	// Nothing of his own going on: as his squad's leader says.
	UWowSquads* Squads = GetWorld()->GetSubsystem<UWowSquads>();
	const Wow::Squad::Order* Told = Squads ? Squads->OrderFor(this) : nullptr;
	if (Told)
	{
		Wow::Squad::Carry(*Told, WowConvert::ToRules(Me->GetActorLocation() - FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight())), I);
	}
	if (Squads && I.Mode == Wow::Ai::State::Retreat && Was != I.Mode)
	{
		Squads->Tell(this, Wow::Squad::Say::FallBack, Me->GetActorLocation());
	}
	// The last steps to what he came for: right over it, on his feet.
	if (bAtErrand && Errand.IsValid() && I.Mode == Wow::Ai::State::Patrol && I.Target == 0 && !I.bHeal && !I.bPills)
	{
		I.bMove = I.bStep = I.bAlong = true;
		I.bCrouch = I.bProne = I.bSprint = false;
		I.MoveTo = WowConvert::ToRules(Errand->GetActorLocation());
	}
	// In a fight and seeing its target: the teammates near enough hear where (every few seconds).
	const double Now = GetWorld()->GetTimeSeconds();
	if (I.Mode == Wow::Ai::State::Combat && I.Target != 0 && Brain->UnseenFor() < 0.5 && Now - ReportedAt >= ReportEvery)
	{
		ReportedAt = Now;
		const FVector At = WowConvert::ToUnreal(Brain->LastKnown);
		if (Squads)
		{
			Squads->Seen(this, At, true);
		}
		const AWowCharacter* Foe = Seen.FindRef(I.Target);
		const AWowGameMode* Judge = GetWorld()->GetAuthGameMode<AWowGameMode>();
		for (TActorIterator<AWowBotController> It(GetWorld()); It; ++It)
		{
			const AWowPlayerState* Theirs = It->GetPlayerState<AWowPlayerState>();
			// Only to those who may fight that enemy (Life mode: another caravan's raiders keep to theirs).
			if (*It != this && Mine && Theirs && Mine->Team == Theirs->Team && Foe && (!Judge || Judge->BotMayTarget(*It, Foe)))
			{
				It->HearReport(At);
			}
		}
	}

	// The drop: the game mode puts it out of the plane at its point; falling, it steers for a
	// place in the circle (its own, so the bots spread out), and nothing else.
	if (Wow::Drop::InAir(Me->DropPhase()))
	{
		if (LastMoveGoal.X != FLT_MAX)
		{
			StopMovement();
			LastMoveGoal = FVector(FLT_MAX);
		}
		HoldLeft = 0.0;
		bReleasing = false;
		const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
		if (GS && GS->ZoneRadius > 0.f && Me->DropPhase() != Wow::Drop::Phase::Plane)
		{
			const double Spread = FMath::Min(GS->ZoneRadius * 0.6, 8000.0) / 100.0;
			Wow::Vec2 Want;
			if (!Mode || !Mode->BotLands(this, Want))
			{
				Want = Wow::Objective::SpotIn(WowConvert::GroundToRules(GS->ZoneCentre), Spread, Mine ? Mine->MatchId : 0);
			}
			const Wow::Vec2 Spot = LandAt(Want);
			const FVector To = (bOffRoof ? FVector(StrayTo.X, StrayTo.Y, Me->GetActorLocation().Z) : WowConvert::GroundToUnreal(Spot, Me->GetActorLocation().Z)) - Me->GetActorLocation();
			// (Pushed ahead the fall dives: each bot as far as is its way, so they come down apart.)
			const float Most = Me->DropPhase() == Wow::Drop::Phase::FreeFall ? 0.3f + 0.14f * (FMath::Abs(Mine ? Mine->MatchId : 0) % 6) : 1.f;
			Me->AddMovementInput(To.GetSafeNormal2D(), FMath::Clamp(static_cast<float>(To.Size2D() / 2000.0), 0.f, Most));
			// It faces the way it goes, a little down.
			SetControlRotation(FMath::RInterpTo(GetControlRotation(), FRotator(-15.0, To.Rotation().Yaw, 0.0), DeltaSeconds, 2.5f));
		}
		return;
	}
	bool bUse = false;
	// Knocked down: it crawls to the nearest of its own. A teammate down, and nobody about: to him, and
	// Use held beside him until he is up.
	if (Me->IsKnocked())
	{
		const Wow::Vec3 Here = WowConvert::ToRules(Me->GetActorLocation());
		const auto Near = std::min_element(Friends.begin(), Friends.end(), [&Here](const Wow::Vec3& A, const Wow::Vec3& B) { return (A - Here).Length() < (B - Here).Length(); });
		I = Wow::Ai::Intent();
		I.bProne = true;
		I.bMove = Near != Friends.end() && (*Near - Here).Length() > 1.5 && Me->ReviveShare() <= 0.f;
		I.MoveTo = I.bMove ? *Near : Here;
		I.bAlong = I.bMove;
	}
	else if (const AWowCharacter* Down = Brain->QuietFor() > 2.5 ? ToHelp(Me) : nullptr)
	{
		const double Off = FVector::Dist(Down->FeetLocation(), Me->FeetLocation());
		// (At his side, where the hands reach him; or as near as he gets.)
		const FVector Side = UWowMedView::SideOf(Down, Me->FeetLocation());
		const bool bNear = Off < Wow::Downed::ReviveReach * 90.0;
		StuckFor = bNear && Me->GetVelocity().Size2D() < 8.0 ? StuckFor + DeltaSeconds : 0.f;
		bUse = bNear && (bHelps || StuckFor > 0.8f || FVector::Dist2D(Side, Me->FeetLocation()) < 34.0);
		I = Wow::Ai::Intent();
		I.bMove = !bUse;
		I.MoveTo = WowConvert::ToRules(Side);
		I.bAlong = !bUse;
		I.bLook = bUse;
		I.LookAt = WowConvert::ToRules(UWowMedView::WoundOf(Down));
		I.bSprint = Off > 800.0;
		I.bCrouch = bUse;
	}
	bHelps = bUse;
	if (I.Target == 0 && !I.bHeal && !I.bPills && !bUse)
	{
		FindWayOut();
	}
	else
	{
		bStray = false;
	}
	// A grenade: where the target went behind cover (the brain decides, a player's throw does it).
	UWowWeaponComponent* Gun = Me->GetWeapon();
	// A smoke before the squad crosses the open (his leader's order, thrown once).
	if (HoldLeft <= 0.0 && !bReleasing && Gun && Kit && !Kit->IsBusy() && Told && Squads->TakeSmoke(this))
	{
		const FVector Hand = Me->EyeLocation() - FVector(0.0, 0.0, 15.0);
		const Wow::Ai::ThrowPlan P = Wow::Ai::Thrower::Aim(WowConvert::ToRules(Hand), Told->SmokeAt, Sight, 1.0);
		if (P.bThrow)
		{
			Throw = P;
			Throw.Kind = Wow::Ai::ThrowKind::Smoke;
			HoldLeft = 0.4;
		}
	}
	if (HoldLeft <= 0.0 && !bReleasing && Thrower && Gun && Kit && !Kit->IsBusy() && Me->TraverseKind() == Wow::Movement::Traverse::None)
	{
		const FVector Hand = Me->EyeLocation() - FVector(0.0, 0.0, 15.0);
		const Wow::Ai::ThrowPlan P = Thrower->Decide(DeltaSeconds, *Brain, WowConvert::ToRules(Hand), Gun->GrenadesLeft(), Friends, Sight, Kit->FlashCount, Kit->SmokeCount);
		if (P.bThrow)
		{
			Throw = P;
			// On the button for the cook, and at least as long as turning to the throw takes (so it
			// leaves along the aim). The plan leaves 0.8 s of fuse spare; a turn takes at most 0.25 s.
			const FRotator Want(static_cast<float>(FMath::RadiansToDegrees(P.Pitch)), static_cast<float>(WowConvert::YawToUnreal(P.Yaw)), 0.f);
			const FRotator Turn = (Want - GetControlRotation()).GetNormalized();
			const double TurnTime = FMath::Max(FMath::Abs(Turn.Yaw), FMath::Abs(Turn.Pitch)) / ThrowTurnRate;
			HoldLeft = FMath::Max(P.Cook, TurnTime + 0.05);
			if (P.Kind == Wow::Ai::ThrowKind::Flash)
			{
				Brain->Flashed(Wow::GrenadeSim::Fuse);
			}
			else if (P.Kind == Wow::Ai::ThrowKind::Smoke)
			{
				Brain->Smoked(P.At);
			}
		}
	}
	const bool bHolding = HoldLeft > 0.0;
	const bool bThrowing = bHolding || bReleasing;
	if (bThrowing)
	{
		// Still, facing the throw (a quick turn: the arm is already up).
		const FRotator Want(static_cast<float>(FMath::RadiansToDegrees(Throw.Pitch)), static_cast<float>(WowConvert::YawToUnreal(Throw.Yaw)), 0.f);
		SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), Want, DeltaSeconds, static_cast<float>(ThrowTurnRate)));
		if (bHolding)
		{
			HoldLeft -= DeltaSeconds;
			bReleasing = HoldLeft <= 0.0;
		}
		else
		{
			bReleasing = false;
		}
		I.bMove = false;
	}
	// Out of where no way leads from, unless he has somebody in front of him.
	else if (bStray)
	{
		I.bMove = true;
		I.bStep = false;
		I.bSprint = false;
		I.bProne = false;
		I.bCrouch = bStrayLow;
		SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), FRotator(0.0, (StrayTo - Me->GetActorLocation()).Rotation().Yaw, 0.0), DeltaSeconds, static_cast<float>(TurnRate)));
	}
	// Look: turn the view towards the point, at a human's turning speed.
	else if (I.bLook)
	{
		// A trained shot allows for the drop and the wind at the target's distance (Wow::Ballistics::
		// AimFor), as well as its skill lets it judge them.
		FVector Look = WowConvert::ToUnreal(I.LookAt);
		if (I.bAim && Kit)
		{
			const Wow::WeaponData& Data = Kit->Current().Data;
			const Wow::Vec3 Eye = WowConvert::ToRules(Me->EyeLocation());
			const Wow::Vec3 Spot = Wow::Ballistics::AimFor(Eye, I.LookAt, AWowGameState::WindIn(GetWorld(), Me->Rules()), Data.DriftK,
				Data.MuzzleSpeed, Data.ZeroRange);
			Look = WowConvert::ToUnreal(I.LookAt + (Spot - I.LookAt) * FMath::Clamp(static_cast<double>(Skill), 0.5, 1.0));
		}
		FRotator Want = (Look - Me->EyeLocation()).Rotation();
		// Never dead on (Wow::Ai::Hands).
		Want.Yaw -= FMath::RadiansToDegrees(I.AimYaw);
		Want.Pitch += FMath::RadiansToDegrees(I.AimPitch);
		SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), Want, DeltaSeconds, static_cast<float>(I.Target != 0 ? TurnRate : TurnRate * 0.6)));
	}
	// Or the way it goes, glancing to the sides.
	else if (I.bAlong)
	{
		const FVector Going = Me->GetVelocity();
		const FVector Way = GetMoveStatus() == EPathFollowingStatus::Moving ? GetPathFollowingComponent()->GetCurrentDirection() : Going;
		if (Way.SizeSquared2D() > 0.01)
		{
			const FRotator Want(0.0, Way.Rotation().Yaw - FMath::RadiansToDegrees(I.Glance), 0.0);
			SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), Want, DeltaSeconds, static_cast<float>(I.bSprint ? TurnRate : TurnRate * 0.7)));
		}
	}
	Walk(I, DeltaSeconds);
	// Empty, and somebody near: the pistol, until it is quiet again.
	if (Kit)
	{
		const double Off = FVector::Dist(WowConvert::ToUnreal(Brain->LastKnown), Me->GetActorLocation());
		bPistol = bPistol ? Brain->QuietFor() < 2.0 : (I.Mode == Wow::Ai::State::Combat && !Kit->PrimaryEmpty() && Kit->Current().Ammo == 0 && Brain->QuietFor() < 0.2
			&& (Off < 1300.0 || Kit->Current().Reserve == 0));
	}
	// Falling from a height: the canopy, and on to where he was going.
	const UWowMovementComponent* Legs = Cast<UWowMovementComponent>(Me->GetCharacterMovement());
	const bool bOpens = Legs && Legs->CanOpenAgain();
	if (bOpens)
	{
		StrayTo = bStray ? StrayTo : Me->GetActorLocation() + FVector(Me->GetVelocity().X, Me->GetVelocity().Y, 0.0) * 4.0;
		bOffRoof = true;
		I.bCrouch = I.bProne = false;
	}
	// The buttons, as a player's.
	FWowInputFrame Frame;
	Frame.Seq = ++Seq;
	const FRotator View = GetControlRotation();
	// (The recoil pulled back down, most of it, as a mouse does.)
	const FVector2D Kick = Gun ? Gun->RecoilDegrees() : FVector2D::ZeroVector;
	Frame.Yaw = static_cast<float>(View.Yaw + Kick.Y * Wow::Ai::Hands::RecoilControl);
	Frame.Pitch = static_cast<float>(FRotator::NormalizeAxis(View.Pitch) - Kick.X * Wow::Ai::Hands::RecoilControl);
	auto Press = [](bool bOn, uint32 Button) { return bOn ? Button : 0u; };
	Frame.Buttons = Press(I.bFire, Wow::Input::Fire) | Press(I.bAim, Wow::Input::Aim) | Press(I.bReload && !bPistol, Wow::Input::Reload)
		| Press(I.bCrouch, Wow::Input::Crouch) | Press(I.bProne, Wow::Input::Prone) | Press(I.bSprint && !I.bFire && !I.bCrouch, Wow::Input::Sprint)
		| Press(I.Lean < 0, Wow::Input::LeanLeft) | Press(I.Lean > 0, Wow::Input::LeanRight) | Press(HopLeft > 0.0 || bOpens, Wow::Input::Jump)
		| Press(bPistol, Wow::Input::Secondary) | Press(bUse, Wow::Input::Use);
	// Treating itself (a player's button; the loadout picks the bandage or the kit).
	if (I.bHeal || I.bPills)
	{
		Frame.Buttons = (I.bHeal ? Wow::Input::Heal : Wow::Input::Boost) | Wow::Input::Crouch;
	}
	if (bThrowing)
	{
		// Held while cooking; the releasing frame lets go (still aimed), and the grenade flies.
		const uint32 Which = Throw.Kind == Wow::Ai::ThrowKind::Smoke ? Wow::Input::Smoke : (Throw.Kind == Wow::Ai::ThrowKind::Flash ? Wow::Input::Flash : 0u);
		Frame.Buttons = (bHolding ? Wow::Input::Grenade | Which : 0u) | (I.bCrouch ? Wow::Input::Crouch : 0u);
	}
	// (No stick: the path follower moves the body; ApplyInput takes the sprint button as it is.)
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		Frame.ViewTick = GetWorld()->GetTimeSeconds() * AWowCharacter::PoseRate;
	}
	Me->ApplyInput(Frame, DeltaSeconds);
}
