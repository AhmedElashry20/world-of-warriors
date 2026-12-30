#include "Combat/WowThrowable.h"
#include "Rules/WowWounds.h"

#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"

#include "AI/WowBotController.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowGunSet.h"
#include "Player/WowHands.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowArms.h"
#include "Survival/WowAnimal.h"
#include "World/WowTownsfolk.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowStreetHarm.h"

namespace
{
	// The static world as the rules' grenade sees it.
	class FGrenadeWorld final : public Wow::IRayWorld
	{
	public:
		FGrenadeWorld(UWorld* InWorld, const AActor* InSelf) : World(InWorld), Self(InSelf) {}

		virtual Wow::RayHit Ray(const Wow::Vec3& From, const Wow::Vec3& To) const override
		{
			FHitResult Hit;
			FCollisionQueryParams Params(SCENE_QUERY_STAT(WowGrenade), false, Self);
			if (!World->LineTraceSingleByObjectType(Hit, WowConvert::ToUnreal(From), WowConvert::ToUnreal(To),
					FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
			{
				return {};
			}
			return {true, WowConvert::ToRules(Hit.ImpactPoint), WowConvert::DirToRules(Hit.ImpactNormal)};
		}

	private:
		UWorld* World;
		const AActor* Self;
	};

	bool ClearLine(UWorld* World, const FVector& A, const FVector& B, const AActor* Ignore)
	{
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowBlastLine), false, Ignore);
		return !World->LineTraceTestByObjectType(A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
	}
}

AWowThrowable::AWowThrowable()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	SetReplicateMovement(true);
	Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Body"));
	Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	// The rules' grenade is a 5 cm ball; the art is set on a Blueprint child.
	RootComponent = Body;
}

void AWowThrowable::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowThrowable, Kind);
}

void AWowThrowable::OnRep_Kind()
{
	const UWowGunSet* Set = GetNetMode() == NM_DedicatedServer || Body->GetStaticMesh() ? nullptr : UWowArmsComponent::GunSet();
	const FWowGunLook* Look = Set ? Set->Guns.Find(Kind == Wow::Throwables::Smoke ? FName("smoke") : Kind == Wow::Throwables::Flash ? FName("flash") : FName("frag")) : nullptr;
	if (Look && Look->Whole)
	{
		Body->SetStaticMesh(Look->Whole);
	}
}

void AWowThrowable::Launch(int32 InKind, const FVector& Velocity, double FuseLeft, AController* InThrower)
{
	Kind = InKind;
	OnRep_Kind();
	SetActorRotation(FRotator(20.0, Velocity.Rotation().Yaw, 35.0));
	Thrower = InThrower;
	Sim.Position = WowConvert::ToRules(GetActorLocation());
	Sim.Velocity = WowConvert::DirToRules(Velocity / 100.0);
	Sim.FuseLeft = FuseLeft;
	Sim.Gravity = FMath::Abs(GetWorld()->GetGravityZ()) / 100.0;
	bFlying = true;
	// (It flies from the moment the button is let go; the hand on this screen is still swinging.)
	if (InThrower && InThrower->IsLocalPlayerController() && FuseLeft > Wow::Arms::LetsGo)
	{
		SeenFrom = GetWorld()->GetTimeSeconds() + Wow::Arms::LetsGo;
		Body->SetVisibility(false);
	}
	// Held for the whole fuse: it goes off in the hand.
	if (FuseLeft <= 0.0)
	{
		Burst();
	}
}

void AWowThrowable::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!HasAuthority() || !bFlying)
	{
		return;
	}
	if (SeenFrom > 0.0 && GetWorld()->GetTimeSeconds() >= SeenFrom)
	{
		SeenFrom = 0.0;
		Body->SetVisibility(true);
	}
	const FGrenadeWorld World(GetWorld(), this);
	const bool bGone = Sim.Step(DeltaSeconds, World);
	SetActorLocation(WowConvert::ToUnreal(Sim.Position));
	// It tumbles as it goes, the faster it flies (seen only: the rules' grenade is a ball).
	const double Speed = Sim.Velocity.Length();
	AddActorWorldRotation(FQuat(FVector::CrossProduct(FVector::UpVector, WowConvert::DirToUnreal(Sim.Velocity)).GetSafeNormal(UE_SMALL_NUMBER, FVector::RightVector),
		FMath::Min(Speed, 9.0) * 1.1 * DeltaSeconds));
	if (bGone)
	{
		Burst();
	}
}

void AWowThrowable::Burst()
{
	bFlying = false;
	const FVector Where = GetActorLocation();
	switch (Kind)
	{
	case Wow::Throwables::Smoke:
		if (UWowSmokeSubsystem* Smoke = GetWorld()->GetSubsystem<UWowSmokeSubsystem>())
		{
			Smoke->AddCloud(Where);
		}
		break;
	case Wow::Throwables::Flash:
		Stun(Where);
		break;
	default:
		Harm(GetWorld(), Where, Thrower.Get(), FName(TEXT("grenade")), this);
		// (The parked cars after the people: one it sets off is a blast of its own.)
		if (UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>())
		{
			Streets->Blasted(Where, Thrower.Get());
		}
		break;
	}
	MulticastBurst(Where);
	Heard(GetWorld(), Where);
	SetActorHiddenInGame(true);
	SetLifeSpan(Kind == Wow::Throwables::Smoke ? static_cast<float>(Wow::Throwables::SmokeTime) : 2.f);
}

void AWowThrowable::Heard(UWorld* World, const FVector& Where)
{
	for (TActorIterator<AWowBotController> It(World); It; ++It)
	{
		It->HearShot(Where);
	}
	AWowAnimal::HeardShot(World, Where);
	AWowTownsfolk::HeardShot(World, Where);
}

void AWowThrowable::Harm(UWorld* World, const FVector& Where, AController* By, FName With, const AActor* Through)
{
	AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
	bool bHurt = false;
	bool bKilled = false;
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		AWowCharacter* C = *It;
		if (!C->IsAlive())
		{
			continue;
		}
		const FVector Chest = C->GetActorLocation();
		const double Damage = Wow::GrenadeSim::DamageAt(FVector::Dist(Where, Chest) / 100.0);
		// The thrower is hurt by his own grenade; teammates only with friendly fire on.
		const bool bAllowed = !Mode || C->GetController() == By || Mode->CanDamage(By, C->GetController());
		if (Damage > 0.0 && bAllowed && ClearLine(World, Where + FVector(0, 0, 10), Chest, Through))
		{
			if (UWowVitalsComponent* V = C->GetVitals())
			{
				// Fragments from below the hips strike the legs (bare), else the body (the vest's).
				const Wow::Pose Stood = C->CurrentPose();
				const double Hips = Stood.Stance == Wow::Movement::Crouch ? 0.5 : (Stood.Stance == Wow::Movement::Stand ? 0.9 : 0.0);
				const Wow::Wounds::Zone Hit = WowConvert::ToRules(Where).Y < Stood.Feet.Y + Hips ? Wow::Wounds::Zone::Leg : Wow::Wounds::Zone::Torso;
				V->CameFrom(Where);
				const bool bDied = V->ApplyDamage(static_cast<float>(Damage), false, true, By, With, Hit == Wow::Wounds::Zone::Torso);
				const FVector Blown = (Chest - Where).GetSafeNormal();
				C->MulticastHit(Chest - Blown * 25.0, -Blown, Blown, static_cast<uint8>(Hit), static_cast<float>(V->LastThrough()), bDied);
				// They open wounds (what got through).
				if (!bDied)
				{
					V->Wound(Hit, V->LastThrough(), By, With);
				}
				// The thrower hears a marker for others hit (not for himself).
				if (C->GetController() != By)
				{
					bHurt = true;
					bKilled |= bDied;
				}
			}
		}
	}
	// The game animals in the blast (the same fall-off, behind cover safe).
	for (TActorIterator<AWowAnimal> It(World); It; ++It)
	{
		AWowAnimal* A = *It;
		if (!A->IsAlive())
		{
			continue;
		}
		const FVector Centre = A->GetActorLocation();
		const double Damage = Wow::GrenadeSim::DamageAt(FVector::Dist(Where, Centre) / 100.0);
		if (Damage > 0.0 && ClearLine(World, Where + FVector(0, 0, 10), Centre, Through))
		{
			bHurt = true;
			bKilled |= A->Hurt(static_cast<float>(Damage), Where, By);
		}
	}
	if (bHurt)
	{
		if (AWowPlayerController* PC = Cast<AWowPlayerController>(By))
		{
			PC->ClientHitConfirm(false, bKilled);
		}
	}
}

void AWowThrowable::Stun(const FVector& Where)
{
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		AWowCharacter* C = *It;
		if (!C->IsAlive() || !C->GetController())
		{
			continue;
		}
		const FVector Eye = C->EyeLocation();
		const FVector Forward = C->GetController()->GetControlRotation().Vector();
		const double Strength = Wow::Throwables::FlashStrength(WowConvert::ToRules(Eye), WowConvert::DirToRules(Forward), WowConvert::ToRules(Where));
		if (Strength <= 0.0 || !ClearLine(GetWorld(), Where + FVector(0, 0, 10), Eye, this))
		{
			continue;
		}
		const double Seconds = Wow::Throwables::FlashMax * Strength;
		if (AWowBotController* Bot = Cast<AWowBotController>(C->GetController()))
		{
			if (Bot->GetBrain())
			{
				Bot->GetBrain()->Blind(Seconds);
			}
		}
		else if (AWowPlayerController* PC = Cast<AWowPlayerController>(C->GetController()))
		{
			PC->ClientFlash(static_cast<float>(Strength), static_cast<float>(Seconds));
		}
	}
}

void AWowThrowable::MulticastBurst_Implementation(FVector Where)
{
	if (!HasAuthority() && Kind == Wow::Throwables::Smoke)
	{
		// Clients keep the clouds too (their own view is hidden by them; the AI's is on the server).
		if (UWowSmokeSubsystem* Smoke = GetWorld()->GetSubsystem<UWowSmokeSubsystem>())
		{
			Smoke->AddCloud(Where);
		}
	}
	OnBurst.Broadcast(Kind, Where);
	if (GetNetMode() != NM_DedicatedServer)
	{
		if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
		{
			Sounds->Burst(Kind, Where);
		}
		if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
		{
			Fx->Burst(Kind, Where);
		}
		if (Kind == Wow::Throwables::Frag)
		{
			if (UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>())
			{
				Streets->Spill(Where);
			}
			AWowCharacter::FeelBlast(GetWorld(), Where);
			UWowHands::Blast(GetWorld(), Where);
		}
	}
}
