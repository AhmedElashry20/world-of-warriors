#include "Survival/WowVitalsComponent.h"

#include "Player/WowPlayerController.h"

#include "AI/WowBotController.h"
#include "Engine/World.h"
#include "Game/WowGameMode.h"
#include "GameFramework/Controller.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"

UWowVitalsComponent::UWowVitalsComponent()
{
	PrimaryComponentTick.bCanEverTick = true;
	SetIsReplicatedByDefault(true);
}

void UWowVitalsComponent::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(UWowVitalsComponent, Health);
	DOREPLIFETIME(UWowVitalsComponent, MaxHealth);
	DOREPLIFETIME(UWowVitalsComponent, Vest);
	DOREPLIFETIME(UWowVitalsComponent, Helmet);
	DOREPLIFETIME(UWowVitalsComponent, bInjured);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Stamina, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, MaxStamina, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Hunger, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Thirst, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Fatigue, COND_OwnerOnly);
}

const Wow::Balance& UWowVitalsComponent::Rules() const
{
	static const Wow::Balance Defaults;
	const AWowCharacter* C = Cast<AWowCharacter>(GetOwner());
	return C ? C->Rules() : Defaults;
}

void UWowVitalsComponent::BeginPlay()
{
	Super::BeginPlay();
	if (GetOwner()->HasAuthority() && !bHasSheet)
	{
		SetCharacter(Wow::NewCharacter(Wow::DefaultAttributes(Rules()), Rules()));
	}
}

void UWowVitalsComponent::SetCharacter(const Wow::Character& InSheet)
{
	Sheet = InSheet;
	bHasSheet = true;
	Body.Reset(Sheet, Rules());
	Publish();
}

void UWowVitalsComponent::SetArmour(float InVest, float InHelmet)
{
	Armour.Vest = FMath::Clamp(InVest, 0.f, 100.f);
	Armour.Helmet = FMath::Clamp(InHelmet, 0.f, 100.f);
	Publish();
}

float UWowVitalsComponent::SpeedFactor() const
{
	return bHasSheet ? static_cast<float>(Wow::Vitals::SpeedFactor(Sheet, Rules())
		* (Wow::Vitals::IsOverloaded(Sheet, Rules()) ? 1.0 - Rules().OverloadSpeedPenalty : 1.0)) : 1.f;
}

bool UWowVitalsComponent::ApplyDamage(float Amount, bool bHead, bool bFromWeapon, AController* Instigator, FName With)
{
	if (!GetOwner()->HasAuthority() || Amount <= 0.f || Sheet.Health <= 0.0)
	{
		return false;
	}
	const double Through = Armour.Absorb(Amount, bHead, bFromWeapon);
	Sheet.Health = FMath::Max(0.0, Sheet.Health - Through);
	Publish();
	// A bot that is hit knows where it came from, and its morale falls.
	if (const AWowCharacter* Mine = Cast<AWowCharacter>(GetOwner()))
	{
		if (AWowBotController* Bot = Cast<AWowBotController>(Mine->GetController()))
		{
			const APawn* From = Instigator ? Instigator->GetPawn() : nullptr;
			Bot->Hurt(static_cast<float>(Through), MaxHealth, From ? From->GetActorLocation() : Mine->GetActorLocation());
		}
	}
	// The shooter hears the hit (a weapon's, on someone else): a body, a head, a kill.
	if (bFromWeapon)
	{
		AWowPlayerController* Shooter = Cast<AWowPlayerController>(Instigator);
		const AWowCharacter* Victim = Cast<AWowCharacter>(GetOwner());
		if (Shooter && Victim && Victim->GetController() != Instigator)
		{
			Shooter->ClientHitConfirm(bHead, Sheet.Health <= 0.0);
		}
	}
	if (Sheet.Health > 0.0)
	{
		return false;
	}
	AWowCharacter* Me = Cast<AWowCharacter>(GetOwner());
	if (AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		Mode->OnSoldierKilled(Me ? Me->GetController() : nullptr, Instigator, bHead, With);
	}
	if (Me)
	{
		Me->Die();
	}
	return true;
}

void UWowVitalsComponent::HealTo(float To)
{
	if (GetOwner()->HasAuthority() && Sheet.Health > 0.0)
	{
		Sheet.Health = FMath::Clamp<double>(To, Sheet.Health, Wow::Vitals::MaxHealth(Sheet, Rules()));
		Publish();
	}
}

void UWowVitalsComponent::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction)
{
	Super::TickComponent(DeltaTime, TickType, ThisTickFunction);
	if (!GetOwner()->HasAuthority() || !bHasSheet || Sheet.Health <= 0.0)
	{
		return;
	}
	const Wow::Balance& B = Rules();
	const AWowCharacter* C = Cast<AWowCharacter>(GetOwner());
	const UWowMovementComponent* Move = C ? Cast<UWowMovementComponent>(C->GetCharacterMovement()) : nullptr;
	const bool bSprinting = Move && Move->CanSprintNow() && C->GetVelocity().Size2D() > B.RunSpeed * 100.0;
	const bool bResting = C && C->GetVelocity().Size2D() < 10.0;
	// Stamina: sprinting drains it (less with Fitness), resting recovers it faster; thirst slows it.
	if (bSprinting)
	{
		Body.Drain(Sheet, B.SprintStaminaPerSec * Wow::Vitals::SprintCostFactor(Sheet) * DeltaTime, B);
	}
	Body.Tick(Sheet, DeltaTime, bResting, B, Wow::Needs::RegenFactor(Sheet, B));
	if (bNeedsEnabled)
	{
		const double Hours = DeltaTime * GameSecondsPerRealSecond / 3600.0;
		const double Hour = FMath::Fmod(GetWorld()->GetTimeSeconds() * GameSecondsPerRealSecond / 3600.0 + 8.0, 24.0);
		Wow::Needs::Tick(Sheet, Hours, bSprinting ? B.SprintNeedsMultiplier : 1.0, Hour, false, B);
		Wow::Needs::TickHealth(Sheet, DeltaTime, B);
	}
	Publish();
}

void UWowVitalsComponent::Publish()
{
	const Wow::Balance& B = Rules();
	Health = static_cast<float>(Sheet.Health);
	MaxHealth = static_cast<float>(Wow::Vitals::MaxHealth(Sheet, B));
	Stamina = static_cast<float>(Body.Stamina);
	MaxStamina = static_cast<float>(Wow::Vitals::MaxStamina(Sheet, B));
	Hunger = static_cast<float>(Sheet.Hunger);
	Thirst = static_cast<float>(Sheet.Thirst);
	Fatigue = static_cast<float>(Sheet.Fatigue);
	Vest = static_cast<float>(Armour.Vest);
	Helmet = static_cast<float>(Armour.Helmet);
	bInjured = Wow::Vitals::IsInjured(Sheet, B);
}
