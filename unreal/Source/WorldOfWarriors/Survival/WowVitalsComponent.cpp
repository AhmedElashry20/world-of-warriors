#include "Survival/WowVitalsComponent.h"

#include "AI/WowBotController.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "GameFramework/Controller.h"
#include "Game/WowGameState.h"
#include "GameFramework/GameStateBase.h"
#include "Player/WowPlayerController.h"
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
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, bWinded, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Hunger, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Thirst, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Fatigue, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, FlaskMl, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Supplies, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, TakenToday, COND_OwnerOnly);
	DOREPLIFETIME(UWowVitalsComponent, bNeedsEnabled);
	DOREPLIFETIME(UWowVitalsComponent, bSleeping);
	DOREPLIFETIME(UWowVitalsComponent, bSwimming);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Money, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, Progress, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, EscortProgress, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, EscortHealth, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, bEscortWaiting, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, JobTo, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingKind, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingTarget, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingGot, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingNeed, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingDeadline, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingStep, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, LivingSteps, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, JobDeadline, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, JobsDone, COND_OwnerOnly);
	DOREPLIFETIME_CONDITION(UWowVitalsComponent, JobDay, COND_OwnerOnly);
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
	bSuppliesDirty = true;
	// Its age by the world calendar (quietly: these birthdays were had while away).
	AgedDay = AWowGameMode::WorldDay(Rules());
	Wow::Progression::CatchUpBirthdays(Sheet, AgedDay, Rules());
	Body.Reset(Sheet, Rules());
	Breath.Reset(Rules());
	Publish();
}

void UWowVitalsComponent::SetArmour(float InVest, float InHelmet)
{
	Armour.Vest = FMath::Clamp(InVest, 0.f, 100.f);
	Armour.Helmet = FMath::Clamp(InHelmet, 0.f, 100.f);
	Publish();
}

double UWowVitalsComponent::JumpFactor() const
{
	const Wow::Balance& B = Rules();
	const int32 Agility = static_cast<int32>(Wow::Attr::Agility);
	// (The same float the owner is sent, on both machines.)
	double A = B.AttributeBase;
	if (GetOwner()->HasAuthority())
	{
		if (!bHasSheet)
		{
			return 1.0;
		}
		A = static_cast<float>(Sheet.Attr(Wow::Attr::Agility));
	}
	else if (Progress.Attributes.IsValidIndex(Agility))
	{
		A = Progress.Attributes[Agility];
	}
	else
	{
		return 1.0;
	}
	Wow::Character C;
	C.Attr(Wow::Attr::Agility) = A;
	return FMath::Clamp(Wow::Vitals::JumpFactor(C, B), 0.7, 1.4);
}

double UWowVitalsComponent::AimFactor() const
{
	const Wow::Balance& B = Rules();
	if (GetOwner()->HasAuthority())
	{
		// From the same float numbers the owner is sent (Publish), so both land on the same step.
		return bHasSheet ? Wow::Vitals::AimFactor(static_cast<float>(Sheet.Skill(Wow::Skill::Marksmanship)),
			static_cast<float>(Sheet.Attr(Wow::Attr::Reflexes)), static_cast<float>(Sheet.Fatigue), B) * Wow::Wounds::AimFactor(Sheet, B)
			* (bNeedsEnabled ? 1.0 : Breath.AimFactor(B)) : 1.0;
	}
	const int32 Marks = static_cast<int32>(Wow::Skill::Marksmanship);
	const int32 Quick = static_cast<int32>(Wow::Attr::Reflexes);
	if (!Progress.Skills.IsValidIndex(Marks) || !Progress.Attributes.IsValidIndex(Quick))
	{
		return 1.0;
	}
	Wow::Character Arm;
	Arm.bArmWound = Progress.bArmWound;
	Wow::Movement::FightBreath Mine;
	Mine.Stamina = Stamina;
	return Wow::Vitals::AimFactor(Progress.Skills[Marks], Progress.Attributes[Quick], Fatigue, B) * Wow::Wounds::AimFactor(Arm, B)
		* (bNeedsEnabled ? 1.0 : Mine.AimFactor(B));
}

double UWowVitalsComponent::KickFactor() const
{
	Wow::Character Arm;
	Arm.bArmWound = GetOwner()->HasAuthority() ? Sheet.bArmWound : Progress.bArmWound;
	return Wow::Wounds::KickFactor(Arm, Rules());
}

bool UWowVitalsComponent::CanSprint() const
{
	return !bWinded && !(GetOwner()->HasAuthority() ? Sheet.bLegWound : Progress.bLegWound);
}

double UWowVitalsComponent::JumpCost() const
{
	return bNeedsEnabled ? Rules().JumpStaminaCost : Rules().FightJumpCost;
}

bool UWowVitalsComponent::PayJump()
{
	return bNeedsEnabled ? SpendStrike(Rules().JumpStaminaCost, 0.0) : Breath.Jump(Rules());
}

float UWowVitalsComponent::SpeedFactor() const
{
	return bHasSheet ? static_cast<float>(Wow::Vitals::SpeedFactor(Sheet, Rules())
		* (Wow::Vitals::IsOverloaded(Sheet, Rules()) ? 1.0 - Rules().OverloadSpeedPenalty : 1.0)) : 1.f;
}

bool UWowVitalsComponent::ApplyDamage(float Amount, bool bHead, bool bFromWeapon, AController* Instigator, FName With, bool bArmoured, bool bReact)
{
	LastDamageThrough = 0.0;
	const TOptional<FVector> There = HurtFrom;
	HurtFrom.Reset();
	if (!GetOwner()->HasAuthority() || Amount <= 0.f || Sheet.Health <= 0.0)
	{
		return false;
	}
	// Hurt in your sleep: awake at once, and the night does not count.
	if (bSleeping)
	{
		bSleeping = false;
		Toast(TEXT("toast.woken"));
	}
	if (const AWowGameMode* Referee = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		const APawn* Hit = Cast<APawn>(GetOwner());
		Amount *= Referee->DamageShare(Instigator, Hit ? Hit->GetController() : nullptr);
	}
	const double Through = bArmoured ? Armour.Absorb(Amount, bHead, bFromWeapon) : static_cast<double>(Amount);
	LastDamageThrough = Through;
	if (bFromWeapon)
	{
		MarkCombat();
	}
	AWowCharacter* Me = Cast<AWowCharacter>(GetOwner());
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	if (Down.bDown)
	{
		// Already on the ground: what is left of it bleeds and is shot from another store.
		Sheet.Health = Down.Hurt(Through) ? FMath::Max(1.0, Down.Hp) : 0.0;
	}
	else
	{
		Sheet.Health = FMath::Max(0.0, Sheet.Health - Through);
		// A squad's soldier falls first, and may be raised (Wow::Downed).
		if (Sheet.Health <= 0.0 && Me && Mode && Down.Falls(Mode->MateStands(Me)))
		{
			Down.Knock();
			KnockedBy = Instigator;
			KnockedWith = With;
			Wow::Wounds::Bandage(Sheet);
			Sheet.Health = Down.Hp;
			Me->SetKnocked(true);
			Mode->OnSoldierKnocked(Me);
		}
	}
	Publish();
	// Told to the hurt player: the blow on his head, and on the screen where it came from (the one
	// message for it, whatever did it; a death has a view of its own).
	if (Me && Sheet.Health > 0.0)
	{
		const APawn* By = bFromWeapon && Instigator && Instigator != Me->GetController() ? Instigator->GetPawn() : nullptr;
		if (There.IsSet() || By)
		{
			Me->ClientHurt(There.IsSet() ? There.GetValue() : By->GetPawnViewLocation(), static_cast<float>(Through), bHead);
		}
	}
	// A bot that is hit knows where it came from, and its morale falls (an attack, not the water,
	// the circle or hunger).
	if (const AWowCharacter* Mine = bReact && (bFromWeapon || Instigator) ? Cast<AWowCharacter>(GetOwner()) : nullptr)
	{
		if (AWowBotController* Bot = Cast<AWowBotController>(Mine->GetController()))
		{
			const APawn* From = Instigator ? Instigator->GetPawn() : nullptr;
			Bot->NoteAttacker(Instigator);
			Bot->Hurt(static_cast<float>(Through), MaxHealth, From ? From->GetActorLocation() : Mine->GetActorLocation());
		}
	}
	if (Sheet.Health > 0.0)
	{
		return false;
	}
	// A death loses the parcel (before the gear is kept for the next body).
	const Wow::Jobs::Outcome Lost = Job.Lose(Sheet);
	if (Lost.R != Wow::Jobs::Result::None)
	{
		ToastJob(Lost);
		JobChanged();
	}
	TellDeath(Instigator, With, bHead);
	if (Mode)
	{
		Mode->OnSoldierKilled(Me ? Me->GetController() : nullptr, Instigator, bHead, With);
		if (Me && !Me->GetController())
		{
			Mode->OnBodyKilled(Me, Instigator);
		}
	}
	if (Me)
	{
		Me->Die();
	}
	return true;
}

void UWowVitalsComponent::TellDeath(AController* Instigator, FName With, bool bHead) const
{
	// Its player is shown how it happened (AWowPlayerController::ClientDied).
	const APawn* Mine = Cast<APawn>(GetOwner());
	if (AWowPlayerController* PC = Mine ? Cast<AWowPlayerController>(Mine->GetController()) : nullptr)
	{
		PC->ClientDied(Instigator ? Cast<AWowCharacter>(Instigator->GetPawn()) : nullptr, With, bHead);
	}
}

bool UWowVitalsComponent::IsHelped() const
{
	const AWowCharacter* Me = Cast<AWowCharacter>(GetOwner());
	const AWowPlayerState* Mine = Me ? Me->GetPlayerState<AWowPlayerState>() : nullptr;
	for (TActorIterator<AWowCharacter> It(GetWorld()); Mine && It; ++It)
	{
		const AWowPlayerState* PS = *It == Me || !It->IsAlive() || It->IsKnocked() ? nullptr : It->GetPlayerState<AWowPlayerState>();
		if (PS && PS->Team == Mine->Team && It->GetWeapon() && It->GetWeapon()->IsUseHeld()
			&& FVector::Dist(It->FeetLocation(), Me->FeetLocation()) <= Wow::Downed::ReviveReach * 100.0)
		{
			return true;
		}
	}
	return false;
}

void UWowVitalsComponent::StepDown(float DeltaTime)
{
	AWowCharacter* Me = Cast<AWowCharacter>(GetOwner());
	if (!Me || !Down.bDown)
	{
		return;
	}
	const int Now = Down.Step(IsHelped(), DeltaTime);
	Me->SetReviveShare(static_cast<float>(Down.Share()));
	if (Now > 0)
	{
		Me->SetKnocked(false);
		Sheet.Health = Wow::Downed::RevivedHp;
	}
	else if (Now < 0)
	{
		GiveUp();
	}
	else
	{
		Sheet.Health = FMath::Max(1.0, Down.Hp);
	}
}

void UWowVitalsComponent::GiveUp()
{
	if (Down.bDown && Sheet.Health > 0.0)
	{
		Down.Hp = 0.0;
		ApplyDamage(1.f, false, false, KnockedBy.Get(), KnockedWith.IsNone() ? FName(TEXT("bleeding")) : KnockedWith, false, false);
	}
}

void UWowVitalsComponent::MarkCombat()
{
	CombatAt = GetWorld() ? GetWorld()->GetTimeSeconds() : 0.0;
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
	if (Down.bDown)
	{
		StepDown(DeltaTime);
		if (Sheet.Health > 0.0)
		{
			Publish();
		}
		return;
	}
	const Wow::Balance& B = Rules();
	const AWowCharacter* C = Cast<AWowCharacter>(GetOwner());
	const UWowMovementComponent* Move = C ? Cast<UWowMovementComponent>(C->GetCharacterMovement()) : nullptr;
	// Sprinting: asked for, allowed and really going (against the gait's own speed: sand or a
	// headwind slow a sprint below a run's pace on a road, and it still costs a sprint's stamina).
	const bool bSprinting = Move && Move->CanSprintNow() && Move->IsMovingOnGround() && C->GetVelocity().Size2D() > 0.5 * Move->GetMaxSpeed();
	const bool bResting = C && C->GetVelocity().Size2D() < 10.0;
	bSwimming = Move && Move->IsSwimming();
	// Asleep in a tent: the night passes for this body when the lie-down is over. Water wakes it.
	if (bSleeping && bSwimming)
	{
		bSleeping = false;
		Toast(TEXT("toast.woken"));
	}
	if (bSleeping)
	{
		SleepLeft -= DeltaTime;
		// The needs go on while it lies there (at the sleep rate); the rest of the night at the end.
		const double Hours = Wow::Life::GameHours(DeltaTime, B);
		if (bNeedsEnabled)
		{
			Wow::Needs::Tick(Sheet, Hours, 1.0, GameHour(), true, B);
		}
		SleptHours += Hours;
		if (SleepLeft <= 0.0)
		{
			bSleeping = false;
			Wow::Needs::Sleep(Sheet, FMath::Max(0.0, SleepHours - SleptHours), B);
			Body.Reset(Sheet, B);
			Toast(TEXT("toast.slept"), NAME_None, FMath::RoundToInt(SleepHours));
		}
	}
	// A new day of the world's calendar: a birthday, now and then (the body ages: PROJECT_NOTES.md
	// section 4, a shift in play style, never a punishment).
	const int32 Today = AWowGameMode::WorldDay(B);
	if (Today != AgedDay)
	{
		AgedDay = Today;
		const std::vector<int> Had = Wow::Progression::CatchUpBirthdays(Sheet, Today, B);
		if (!Had.empty())
		{
			Toast(TEXT("toast.birthday"), NAME_None, Had.back());
			Publish();
		}
	}
	// The going (sand, a slope, a headwind: Wow::GoingFor, as the movement has it): hard going
	// costs a sprint more stamina, tires a walking body and slows stamina's return.
	const Wow::Going Go = Move && !bSleeping && C->GetVelocity().Size2D() > 30.0 ? Move->CurrentGoing() : Wow::Going();
	const double Effort = FMath::IsFinite(Go.Effort) ? FMath::Max(1.0, Go.Effort) : 1.0;
	// Stamina: sprinting drains it (less with Fitness), resting recovers it faster; thirst slows it.
	if (!bNeedsEnabled)
	{
		// A match is fought on one breath (no hunger, no training behind it).
		const Wow::Loadout* Kit = C && C->GetWeapon() ? C->GetWeapon()->GetLoadout() : nullptr;
		Breath.Step(bSprinting, Effort, Kit && Kit->Boost > 0.0, DeltaTime, B);
	}
	else if (bSprinting)
	{
		Body.Drain(Sheet, B.SprintStaminaPerSec * Wow::Vitals::SprintCostFactor(Sheet) * Effort * DeltaTime, B);
	}
	if (Effort > 1.0)
	{
		Body.Strain(Sheet, Effort, DeltaTime, B);
	}
	Body.Tick(Sheet, DeltaTime, bResting || bSleeping, B, Wow::Needs::RegenFactor(Sheet, B) / Effort);
	// Bleeding: health lost until a bandage or a kit (it can kill).
	// A bleed-out is the one who opened the wound's (recently), with their weapon.
	const double Lost = Wow::Wounds::Bleed(Sheet, DeltaTime, B);
	if (Lost > 0.0)
	{
		const bool bCredit = WoundedBy.IsValid() && GetWorld()->GetTimeSeconds() - WoundedAt <= WoundCredit;
		if (ApplyDamage(static_cast<float>(Lost), false, false, bCredit ? WoundedBy.Get() : nullptr,
				bCredit && !WoundedWith.IsNone() ? WoundedWith : FName(TEXT("bleeding")), false, false))
		{
			return;
		}
	}
	// Training as the body goes: metres sprinted, hard going marched (Wow::Training::Meters).
	if (Move && Move->IsMovingOnGround() && !bSleeping && !bSwimming)
	{
		for (const std::string& Due : Meters.Step(C->GetVelocity().Size2D() / 100.0 * DeltaTime, bSprinting, Effort, B))
		{
			Train(UTF8_TO_TCHAR(Due.c_str()));
		}
	}
	// In deep water: stamina goes, the body tires, and with none left it drowns.
	if (bSwimming && !bSleeping)
	{
		const bool bMoving = C->GetVelocity().Size2D() > 30.0;
		const double Drown = Wow::Life::SwimStep(Sheet, Body, bMoving, DeltaTime, B);
		if (Drown > 0.0)
		{
			const double Now = GetWorld()->GetTimeSeconds();
			if (Now - DrownWarnAt > 4.0)
			{
				DrownWarnAt = Now;
				Toast(TEXT("toast.drowning"));
			}
			if (ApplyDamage(static_cast<float>(Drown), false, false, nullptr, FName(TEXT("drowning"))))
			{
				return;
			}
		}
	}
	if (bNeedsEnabled)
	{
		const double Activity = bSwimming ? B.SwimNeedsMultiplier : (bSprinting ? B.SprintNeedsMultiplier : 1.0);
		// (Asleep, they were ticked above at the sleep rate.)
		if (!bSleeping)
		{
			// Dust and a sandstorm dry a body out, the cool of rain less (Wow::Weather::ThirstIn).
			const double Dry = Wow::Weather::ThirstIn(AWowGameState::SkyIn(GetWorld(), B), B);
			Wow::Needs::Tick(Sheet, Wow::Life::GameHours(DeltaTime, B), Activity, GameHour(), false, B, Dry);
		}
		// A job's deadline.
		if (Job.Active())
		{
			const Wow::Jobs::Outcome Late = Job.Check(Sheet, ClockHours());
			if (Late.R != Wow::Jobs::Result::None)
			{
				ToastJob(Late);
				JobChanged();
			}
		}
		// A new day: the palms and the crate give again.
		const int32 Day = GameDay();
		if (Day != TakenDay)
		{
			TakenDay = Day;
			TakenToday.Reset();
		}
		Wow::Needs::TickHealth(Sheet, DeltaTime, B);
	}
	Publish();
}

void UWowVitalsComponent::Publish()
{
	const Wow::Balance& B = Rules();
	Health = static_cast<float>(Sheet.Health);
	MaxHealth = static_cast<float>(Wow::Vitals::MaxHealth(Sheet, B));
	Stamina = static_cast<float>(bNeedsEnabled ? Body.Stamina : Breath.Stamina);
	MaxStamina = static_cast<float>(bNeedsEnabled ? Wow::Vitals::MaxStamina(Sheet, B) : B.FightStamina);
	bWinded = !bNeedsEnabled && Breath.bWinded;
	Hunger = static_cast<float>(Sheet.Hunger);
	Thirst = static_cast<float>(Sheet.Thirst);
	Fatigue = static_cast<float>(Sheet.Fatigue);
	Vest = static_cast<float>(Armour.Vest);
	Helmet = static_cast<float>(Armour.Helmet);
	bInjured = Wow::Vitals::IsInjured(Sheet, B);
	FlaskMl = static_cast<float>(Sheet.FlaskMl);
	// The gear carried: the weapons' (the weapon component's) and the armour worn.
	Sheet.GearKg = WeaponsKg + Armour.WeightKg();
	// The character sheet, written in place (no allocation a tick; replication sends what changed).
	Progress.Level = Sheet.Level;
	Progress.Xp = static_cast<float>(Sheet.Xp);
	Progress.XpNext = static_cast<float>(Wow::Progression::XpForLevel(Sheet.Level, B));
	Progress.FreePoints = Sheet.FreePoints;
	Progress.Age = Sheet.LastBirthdayAge;
	Progress.Proficiency = static_cast<float>(Sheet.CombatProficiency());
	// (Tenths of a kilo: the rounds fired do not resend it with every shot.)
	Progress.LoadKg = FMath::RoundToFloat(static_cast<float>(Wow::Vitals::LoadKg(Sheet)) * 10.f) / 10.f;
	Progress.CarryKg = static_cast<float>(Wow::Vitals::CarryCapacity(Sheet, B));
	Progress.bOverloaded = Wow::Vitals::IsOverloaded(Sheet, B);
	Progress.bBleeding = Sheet.BleedRate > 0.0;
	Progress.bLegWound = Sheet.bLegWound;
	Progress.bArmWound = Sheet.bArmWound;
	Progress.Money = Money;
	Progress.Attributes.SetNum(static_cast<int32>(Sheet.Attrs.size()));
	for (int32 I = 0; I < Progress.Attributes.Num(); ++I)
	{
		Progress.Attributes[I] = static_cast<float>(Sheet.Attrs[static_cast<size_t>(I)]);
	}
	Progress.Skills.SetNum(static_cast<int32>(Sheet.Skl.size()));
	for (int32 I = 0; I < Progress.Skills.Num(); ++I)
	{
		Progress.Skills[I] = static_cast<float>(Sheet.Skl[static_cast<size_t>(I)]);
	}
	// Supplies and today's takes change rarely: rebuilt only when they differ (no replication churn).
	// The supplies change only when something is eaten, taken or cooked (each says so).
	if (bSuppliesDirty)
	{
		bSuppliesDirty = false;
		Supplies.Reset();
		for (const auto& S : Sheet.Supplies)
		{
			if (S.second > 0)
			{
				FWowSupply Item;
				Item.Item = FName(UTF8_TO_TCHAR(S.first.c_str()));
				Item.Count = S.second;
				Supplies.Add(Item);
			}
		}
	}
}

namespace
{
	double CalendarNow(const UWorld* World)
	{
		const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		return GS ? GS->GetServerWorldTimeSeconds() + GS->CalendarSeconds : 0.0;
	}
}

int32 UWowVitalsComponent::GameDay() const
{
	return Wow::Life::DayAt(CalendarNow(GetWorld()), Rules());
}

double UWowVitalsComponent::GameHour() const
{
	return Wow::Life::HourAt(CalendarNow(GetWorld()), Rules());
}

Wow::Character UWowVitalsComponent::KnownSheet() const
{
	Wow::Character C;
	C.Hunger = Hunger;
	C.Thirst = Thirst;
	C.Fatigue = Fatigue;
	C.FlaskMl = FlaskMl;
	for (const FWowSupply& S : Supplies)
	{
		C.Supplies[TCHAR_TO_UTF8(*S.Item.ToString())] = S.Count;
	}
	return C;
}

void UWowVitalsComponent::Train(const FString& Activity, double Intensity)
{
	const APawn* Pawn = Cast<APawn>(GetOwner());
	AController* C = Pawn ? Pawn->GetController() : nullptr;
	// Players only (a bot's skills are its difficulty, and it keeps nothing); not while the
	// character's record is still on its way (what this body learned would not be its).
	const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!GetOwner()->HasAuthority() || !bHasSheet || Sheet.Health <= 0.0 || !Cast<APlayerController>(C)
		|| (PS && !PS->CharacterId.IsEmpty() && !PS->Record.IsSet()))
	{
		return;
	}
	const Wow::Balance& B = Rules();
	const int32 Day = AWowGameMode::WorldDay(B);
	const Wow::Progression::TrainResult R = Wow::Progression::Train(Sheet, TCHAR_TO_UTF8(*Activity), Intensity, Day, B);
	if (R.Gains.empty())
	{
		return;
	}
	Publish();
	if (AWowGameMode* Mode = GetWorld() ? GetWorld()->GetAuthGameMode<AWowGameMode>() : nullptr)
	{
		Mode->OnTrained(C, Activity, Intensity, Day, R, Sheet);
	}
}

void UWowVitalsComponent::Wound(Wow::Wounds::Zone Zone, double Damage, AController* By, FName With)
{
	if (!GetOwner()->HasAuthority() || !bHasSheet || Sheet.Health <= 0.0)
	{
		return;
	}
	Wow::Wounds::OnHit(Sheet, Zone, Damage, Rules());
	// A hit that wounds (even at the most a body bleeds) makes its shooter the one credited.
	if (Sheet.BleedRate > 0.0 && Zone != Wow::Wounds::Zone::Head && Damage >= Rules().BleedFrom)
	{
		WoundedBy = By;
		WoundedWith = With;
		WoundedAt = GetWorld()->GetTimeSeconds();
	}
	Publish();
}

void UWowVitalsComponent::Fell(double ImpactSpeed)
{
	if (!GetOwner()->HasAuthority() || !bHasSheet || Sheet.Health <= 0.0)
	{
		return;
	}
	const bool bWasHurt = Sheet.bLegWound;
	const double Damage = Wow::Wounds::Fall(Sheet, ImpactSpeed, Rules());
	if (Damage > 0.0 && ApplyDamage(static_cast<float>(Damage), false, false, nullptr, FName(TEXT("fall")), false, false))
	{
		return;  // (a death needs no word on the leg)
	}
	if (AWowCharacter* Me = Damage > 0.0 ? Cast<AWowCharacter>(GetOwner()) : nullptr)
	{
		Me->ClientHurt(Me->GetActorLocation(), static_cast<float>(Damage), false);
	}
	if (Sheet.bLegWound && !bWasHurt)
	{
		Toast(TEXT("toast.leg_broken"));
	}
	Publish();
}

void UWowVitalsComponent::Treated(bool bKit)
{
	if (!GetOwner()->HasAuthority() || !bHasSheet)
	{
		return;
	}
	if (bKit)
	{
		Wow::Wounds::Mend(Sheet);
	}
	else
	{
		Wow::Wounds::Bandage(Sheet);
	}
	WoundedBy.Reset();
	WoundedWith = NAME_None;
	Publish();
}

void UWowVitalsComponent::TrainAimedHit()
{
	const double Now = GetWorld() ? GetWorld()->GetTimeSeconds() : 0.0;
	if (Now - AimedHitAt < AimedHitEvery)
	{
		return;
	}
	AimedHitAt = Now;
	Train(TEXT("aimed_hit"));
}

void UWowVitalsComponent::ApplyProgress(const Wow::Character& From)
{
	// What this body learned and the record does not have yet (still on its way) stays.
	const Wow::Character Here = Sheet;
	Sheet.Attrs = From.Attrs;
	Sheet.Skl = From.Skl;
	Sheet.Level = From.Level;
	Sheet.Xp = From.Xp;
	Sheet.FreePoints = From.FreePoints;
	Sheet.Practices = From.Practices;
	Sheet.StartDay = From.StartDay;
	Wow::Training::Merge(Sheet, Here, Rules());
	AgedDay = AWowGameMode::WorldDay(Rules());
	Wow::Progression::CatchUpBirthdays(Sheet, AgedDay, Rules());
	Sheet.Health = FMath::Min(Sheet.Health, Wow::Vitals::MaxHealth(Sheet, Rules()));
	Publish();
}

void UWowVitalsComponent::SetDaily(const Wow::Life::Daily& D, const TArray<FName>& Today, int32 Day)
{
	Taken = D;
	TakenToday = Today;
	TakenDay = Day;
	Publish();
}

void UWowVitalsComponent::StartSleep(const Wow::Life::SleepPlan& Plan)
{
	if (!GetOwner()->HasAuthority() || !Plan.bOk || bSleeping || Sheet.Health <= 0.0)
	{
		return;
	}
	bSleeping = true;
	SleepLeft = Plan.RealSeconds;
	SleepHours = Plan.Hours;
	SleptHours = 0.0;
}

void UWowVitalsComponent::NoteTaken(FName Source)
{
	TakenToday.AddUnique(Source);
	Publish();
}

bool UWowVitalsComponent::MayAsk()
{
	const double Now = GetWorld()->GetTimeSeconds();
	if (LastAsked >= 0.0 && Now - LastAsked < AskEvery)
	{
		return false;
	}
	LastAsked = Now;
	return bHasSheet && Sheet.Health > 0.0 && bNeedsEnabled && !bSuppliesLocked && !bSleeping;
}

bool UWowVitalsComponent::SpendStrike(double StaminaCost, double FatigueCost)
{
	if (!GetOwner()->HasAuthority() || !bHasSheet || Sheet.Health <= 0.0 || !Body.Spend(Sheet, FMath::Max(0.0, StaminaCost), Rules()))
	{
		return false;
	}
	Sheet.Fatigue = FMath::Min(100.0, Sheet.Fatigue + FMath::Max(0.0, FatigueCost));
	Publish();
	return true;
}

void UWowVitalsComponent::SetJob(const Wow::Jobs::Run& Run)
{
	Job = Run;
	Sheet.JobKg = Job.Active() ? Job.Weight() : 0.0;
	JobChanged();
}

void UWowVitalsComponent::JobChanged()
{
	JobTo = Job.Active() ? FName(UTF8_TO_TCHAR(Job.To().c_str())) : NAME_None;
	JobDeadline = static_cast<float>(Job.Deadline());
	const int32 Day = GameDay();
	JobDay = Day;
	JobsDone = Job.DoneOn(Day);
	Publish();
}

void UWowVitalsComponent::ToastJob(const Wow::Jobs::Outcome& Out) const
{
	if (Out.Key.empty())
	{
		return;
	}
	const FName Place = Out.Place.empty() ? NAME_None : FName(*(TEXT("place.") + FString(UTF8_TO_TCHAR(Out.Place.c_str()))));
	const int32 Number = Out.R == Wow::Jobs::Result::Taken ? FMath::RoundToInt(Out.Hours) : static_cast<int32>(Out.Pay);
	Toast(UTF8_TO_TCHAR(Out.Key.c_str()), Place, Number);
}

void UWowVitalsComponent::Toast(const FString& Key, FName Item, int32 Number) const
{
	const APawn* P = Cast<APawn>(GetOwner());
	if (AWowPlayerController* PC = P ? Cast<AWowPlayerController>(P->GetController()) : nullptr)
	{
		PC->ClientToast(Key, Item, Number);
	}
}

void UWowVitalsComponent::ServerSpendPoint_Implementation(uint8 Attribute)
{
	// Its own pace (eating or drinking just before does not swallow the click); a living, awake body.
	const double Now = GetWorld()->GetTimeSeconds();
	if (!bHasSheet || Sheet.Health <= 0.0 || bSleeping || Attribute >= static_cast<uint8>(Wow::Attr::Count) || Now - SpentAt < 0.15)
	{
		return;
	}
	SpentAt = Now;
	const APawn* Pawn = Cast<APawn>(GetOwner());
	AController* C = Pawn ? Pawn->GetController() : nullptr;
	// Not while the character's record is on its way (the points would not be its).
	const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
	if (PS && !PS->CharacterId.IsEmpty() && !PS->Record.IsSet())
	{
		return;
	}
	const Wow::Attr Key = static_cast<Wow::Attr>(Attribute);
	if (!Wow::Progression::SpendPoint(Sheet, Key, Rules()))
	{
		return;
	}
	// Endurance raises the maximum health, Stamina the stamina: the body's numbers follow.
	Publish();
	if (AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		Mode->OnPointSpent(C, Key, Sheet);
	}
}

void UWowVitalsComponent::ServerEatBest_Implementation()
{
	if (!MayAsk())
	{
		return;
	}
	const std::string Id = Wow::Life::BestFood(Sheet);
	if (Id.empty())
	{
		Toast(TEXT("supplies.empty"));
		return;
	}
	const Wow::Needs::EatResult R = Wow::Needs::Eat(Sheet, Id, Rules());
	if (!R.bOk)
	{
		Toast(UTF8_TO_TCHAR(R.Error.c_str()));
		return;
	}
	Toast(R.bSick ? TEXT("toast.ate_sick") : TEXT("toast.ate"), FName(UTF8_TO_TCHAR(Id.c_str())));
	Changed();
}

void UWowVitalsComponent::ServerDrinkFlask_Implementation()
{
	if (!MayAsk())
	{
		return;
	}
	const double Ml = Wow::Needs::DrinkFlask(Sheet, Rules());
	if (Ml <= 0.0)
	{
		Toast(TEXT("needs.err_flask_empty"));
		return;
	}
	Toast(TEXT("toast.drank"), NAME_None, static_cast<int32>(Ml));
	Publish();
}
