#include "AI/WowBotController.h"

#include "AI/WowSquads.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerStart.h"
#include "Player/WowCharacter.h"
#include "Player/WowInputFrame.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowDrop.h"
#include "Rules/WowLife.h"
#include "Rules/WowMatch.h"
#include "Survival/WowVitalsComponent.h"

namespace
{
	// The static world for the brain's line of sight.
	class FWorldSight final : public Wow::Ai::IAiWorld
	{
	public:
		FWorldSight(UWorld* InWorld, const AActor* InSelf) : World(InWorld), Self(InSelf) {}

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

	private:
		UWorld* World;
		const AActor* Self;
	};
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
	Brain->Skill = Skill;
	Brain->Morale = 1.0;
	if (PatrolPoints.IsEmpty())
	{
		for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
		{
			PatrolPoints.Add(It->GetActorLocation());
		}
	}
}

void AWowBotController::HearShot(const FVector& From)
{
	if (Brain && GetPawn())
	{
		Brain->HearShot(WowConvert::ToRules(From), WowConvert::ToRules(GetPawn()->GetActorLocation()));
		UWowSquads* Squads = GetWorld()->GetSubsystem<UWowSquads>();
		if (Squads && FVector::Dist(From, GetPawn()->GetActorLocation()) < Wow::Ai::Senses::Hearing * 100.0)
		{
			Squads->Seen(this, From, false);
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
		Frame.ViewTick = static_cast<float>(GS->ViewTick(0.0));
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
		if (const AWowGameMode* Judge = GetWorld()->GetAuthGameMode<AWowGameMode>())
		{
			if (!Judge->BotMayTarget(this, Other))
			{
				continue;
			}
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
		Enemies.push_back(C);
	}
	// Nothing going on: the mode's objective (a flag, the hardpoint), else its own patrol.
	std::vector<Wow::Vec3> Patrol;
	const AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	FVector Goal;
	Brain->bObjective = Mode && Mode->BotGoal(this, Goal);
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
	const Wow::Ai::State Was = Brain->Mode;
	Wow::Ai::Intent I = Brain->Think(DeltaSeconds, WowConvert::ToRules(Me->GetActorLocation()),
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
			const Wow::Vec2 Spot = Wow::Objective::SpotIn(WowConvert::GroundToRules(GS->ZoneCentre), Spread, Mine ? Mine->MatchId : 0);
			const FVector To = WowConvert::GroundToUnreal(Spot, Me->GetActorLocation().Z) - Me->GetActorLocation();
			Me->AddMovementInput(To.GetSafeNormal2D(), FMath::Clamp(static_cast<float>(To.Size2D() / 2000.0), 0.f, 1.f));
		}
		return;
	}
	// A grenade: where the target went behind cover (the brain decides, a player's throw does it).
	UWowWeaponComponent* Gun = Me->GetWeapon();
	// A smoke before the squad crosses the open (his leader's order, thrown once).
	if (HoldLeft <= 0.0 && !bReleasing && Gun && Told && Squads->TakeSmoke(this))
	{
		const FVector Hand = Me->EyeLocation() - FVector(0.0, 0.0, 15.0);
		const Wow::Ai::ThrowPlan P = Wow::Ai::Thrower::Aim(WowConvert::ToRules(Hand), Told->SmokeAt, Sight, 1.0);
		if (P.bThrow)
		{
			Throw = P;
			bThrowSmoke = true;
			HoldLeft = 0.4;
		}
	}
	if (HoldLeft <= 0.0 && !bReleasing && Thrower && Gun)
	{
		const FVector Hand = Me->EyeLocation() - FVector(0.0, 0.0, 15.0);
		const Wow::Ai::ThrowPlan P = Thrower->Decide(DeltaSeconds, *Brain, WowConvert::ToRules(Hand), Gun->GrenadesLeft(), Friends, Sight);
		if (P.bThrow)
		{
			Throw = P;
			bThrowSmoke = false;
			// On the button for the cook, and at least as long as turning to the throw takes (so it
			// leaves along the aim). The plan leaves 0.8 s of fuse spare; a turn takes at most 0.25 s.
			const FRotator Want(static_cast<float>(FMath::RadiansToDegrees(P.Pitch)), static_cast<float>(WowConvert::YawToUnreal(P.Yaw)), 0.f);
			const FRotator Turn = (Want - GetControlRotation()).GetNormalized();
			const double TurnTime = FMath::Max(FMath::Abs(Turn.Yaw), FMath::Abs(Turn.Pitch)) / ThrowTurnRate;
			HoldLeft = FMath::Max(P.Cook, TurnTime + 0.05);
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
	}
	// Look: turn the view towards the point, at a human's turning speed.
	else if (I.bLook)
	{
		// A trained shot allows for the drop and the wind at the target's distance (Wow::Ballistics::
		// AimFor), as well as its skill lets it judge them.
		FVector Look = WowConvert::ToUnreal(I.LookAt);
		const UWowWeaponComponent* Weapon = Me->GetWeapon();
		const Wow::Loadout* Held = Weapon ? Weapon->GetLoadout() : nullptr;
		if (I.bAim && Held)
		{
			const Wow::WeaponData& Data = Held->Current().Data;
			const Wow::Vec3 Eye = WowConvert::ToRules(Me->EyeLocation());
			const Wow::Vec3 Spot = Wow::Ballistics::AimFor(Eye, I.LookAt, AWowGameState::WindIn(GetWorld(), Me->Rules()), Data.DriftK,
				Data.MuzzleSpeed, Data.ZeroRange);
			Look = WowConvert::ToUnreal(I.LookAt + (Spot - I.LookAt) * FMath::Clamp(static_cast<double>(Skill), 0.5, 1.0));
		}
		const FVector To = Look - Me->EyeLocation();
		const FRotator Want = To.Rotation();
		SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), Want, DeltaSeconds, 260.f));
	}
	// Move: the navigation mesh finds the way (a new request only when the goal moves).
	if (I.bMove && !bThrowing)
	{
		const FVector MoveGoal = WowConvert::ToUnreal(I.MoveTo);
		// A goal that walks (keeping with the player, the mode's objective) is followed loosely: a new
		// way once it has gone ReplanFollow on (the test bed's FOLLOW_REPLAN), not every step it takes.
		const bool bLoose = I.Mode == Wow::Ai::State::Patrol && Brain->bObjective;
		const double Replan = bLoose ? ReplanFollow : 100.0;
		const bool bThere = Me->GetActorLocation().Equals(LastMoveGoal, 150.0);
		if (FVector::DistSquared(MoveGoal, LastMoveGoal) > FMath::Square(Replan) || (bLoose && bThere && FVector::DistSquared(MoveGoal, LastMoveGoal) > FMath::Square(100.0)))
		{
			MoveToLocation(MoveGoal, 80.f);
			LastMoveGoal = MoveGoal;
		}
	}
	else if (LastMoveGoal.X != FLT_MAX)
	{
		StopMovement();
		LastMoveGoal = FVector(FLT_MAX);
	}
	// The buttons, as a player's.
	FWowInputFrame Frame;
	Frame.Seq = ++Seq;
	const FRotator View = GetControlRotation();
	Frame.Yaw = static_cast<float>(View.Yaw);
	Frame.Pitch = static_cast<float>(View.Pitch);
	Frame.Buttons = (I.bFire ? Wow::Input::Fire : 0u) | (I.bAim ? Wow::Input::Aim : 0u) | (I.bReload ? Wow::Input::Reload : 0u)
		| (I.bCrouch ? Wow::Input::Crouch : 0u) | (I.bSprint && !I.bFire ? Wow::Input::Sprint : 0u);
	// Bleeding or a limb hurt, and not in a fight: it treats itself (a player's button; the
	// loadout picks the bandage or the kit). Sprinting would stop it.
	// (Only when a bandage or a kit would be used, or one is in use; never fighting or falling back.)
	const UWowWeaponComponent* Kitbag = Me->GetWeapon();
	const Wow::Loadout* Meds = Kitbag ? Kitbag->GetLoadout() : nullptr;
	if (Meds && I.Mode != Wow::Ai::State::Combat && I.Mode != Wow::Ai::State::Retreat && !I.bFire
		&& (Meds->HealLeft > 0.0 || !Meds->HealChoice().empty()))
	{
		Frame.Buttons = (Frame.Buttons & ~(Wow::Input::Sprint | Wow::Input::Fire | Wow::Input::Aim)) | Wow::Input::Heal;
	}
	if (bThrowing)
	{
		// Held while cooking; the releasing frame lets go (still aimed), and the grenade flies.
		Frame.Buttons = (bHolding ? Wow::Input::Grenade | (bThrowSmoke ? Wow::Input::Smoke : 0u) : 0u) | (I.bCrouch ? Wow::Input::Crouch : 0u);
	}
	// (No stick: the path follower moves the body; ApplyInput takes the sprint button as it is.)
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		Frame.ViewTick = static_cast<float>(GS->ViewTick(0.0));
	}
	Me->ApplyInput(Frame, DeltaSeconds);
}
