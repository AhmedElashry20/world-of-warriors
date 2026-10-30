#include "AI/WowBotController.h"

#include "Combat/WowSmokeSubsystem.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerStart.h"
#include "Player/WowCharacter.h"
#include "Player/WowInputFrame.h"
#include "Player/WowMovementComponent.h"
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
	}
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
	}
}

void AWowBotController::Hurt(float Amount, float MaxHealth, const FVector& From)
{
	if (Brain)
	{
		Brain->TakeDamage(Amount, MaxHealth, WowConvert::ToRules(From));
	}
}

void AWowBotController::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	AWowCharacter* Me = GetPawn<AWowCharacter>();
	if (!Brain || !Me || !Me->IsAlive())
	{
		return;
	}
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	// What the bot might know about: every living enemy soldier (the senses decide what it does).
	std::vector<Wow::Ai::Contact> Enemies;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowCharacter* Other = *It;
		const AWowPlayerState* Theirs = Other->GetPlayerState<AWowPlayerState>();
		if (Other == Me || !Other->IsAlive() || (Mine && Theirs && Mine->Team == Theirs->Team))
		{
			continue;
		}
		Wow::Ai::Contact C;
		C.Id = Theirs ? Theirs->MatchId : static_cast<int>(Other->GetUniqueID());
		const Wow::Pose P = Other->CurrentPose();
		C.Position = P.Feet;
		C.Stance = P.Stance;
		C.Speed = Other->GetVelocity().Size2D() / 100.0;
		const UWowMovementComponent* Move = Cast<UWowMovementComponent>(Other->GetCharacterMovement());
		C.bSprinting = Move && Move->CanSprintNow();
		C.Tactical = Other->GetVitals() ? Other->GetVitals()->GetTactical() : 5.0;
		Enemies.push_back(C);
	}
	std::vector<Wow::Vec3> Patrol;
	for (const FVector& P : PatrolPoints)
	{
		Patrol.push_back(WowConvert::ToRules(P));
	}
	const UWowVitalsComponent* V = Me->GetVitals();
	const double HealthShare = V && V->GetMaxHealth() > 0.f ? V->GetHealth() / V->GetMaxHealth() : 1.0;
	const FWorldSight Sight(GetWorld(), Me);
	const Wow::Ai::Intent I = Brain->Think(DeltaSeconds, WowConvert::ToRules(Me->GetActorLocation()),
		WowConvert::ToRules(Me->EyeLocation()), WowConvert::YawToRules(GetControlRotation().Yaw), HealthShare, bNight,
		Enemies, Patrol, Sight);

	// Look: turn the view towards the point, at a human's turning speed.
	if (I.bLook)
	{
		const FVector To = WowConvert::ToUnreal(I.LookAt) - Me->EyeLocation();
		const FRotator Want = To.Rotation();
		SetControlRotation(FMath::RInterpConstantTo(GetControlRotation(), Want, DeltaSeconds, 260.f));
	}
	// Move: the navigation mesh finds the way (a new request only when the goal moves).
	if (I.bMove)
	{
		const FVector Goal = WowConvert::ToUnreal(I.MoveTo);
		if (FVector::DistSquared(Goal, LastMoveGoal) > FMath::Square(100.f))
		{
			MoveToLocation(Goal, 80.f);
			LastMoveGoal = Goal;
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
	// (No stick: the path follower moves the body; ApplyInput takes the sprint button as it is.)
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		Frame.ViewTick = static_cast<float>(GS->ViewTick(0.0));
	}
	Me->ApplyInput(Frame, DeltaSeconds);
}
