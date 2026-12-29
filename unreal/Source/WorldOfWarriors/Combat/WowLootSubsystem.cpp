#include "Combat/WowLootSubsystem.h"

#include "Combat/WowWeaponComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Player/WowCharacter.h"
#include "Survival/WowVitalsComponent.h"

namespace
{
	Wow::Loot::Item ToRules(const FWowLootItem& In, const UWowWeaponComponent& W)
	{
		Wow::Loot::Item Out;
		Out.What = static_cast<Wow::Loot::Kind>(In.Kind);
		Out.Index = In.Weapon.IsNone() ? -1 : W.IndexOf(In.Weapon);
		Out.Ammo = In.Ammo;
		Out.Reserve = In.Reserve;
		Out.Condition = In.Condition;
		Out.Count = In.Count;
		Out.Level = In.Level;
		return Out;
	}

	FWowLootItem FromRules(const Wow::Loot::Item& In, const UWowWeaponComponent& W)
	{
		FWowLootItem Out;
		Out.Kind = static_cast<int32>(In.What);
		Out.Weapon = W.GetRowNames().IsValidIndex(In.Index) ? W.GetRowNames()[In.Index] : NAME_None;
		Out.Ammo = In.Ammo;
		Out.Reserve = In.Reserve;
		Out.Condition = static_cast<float>(In.Condition);
		Out.Count = In.Count;
		Out.Level = In.Level;
		return Out;
	}

	// Feet to feet, flat, and not a floor apart.
	bool InReach(const FVector& Feet, const FVector& At)
	{
		return FVector::Dist2D(Feet, At) < Wow::Loot::Reach * 100.0 && FMath::Abs(Feet.Z - At.Z) < 150.0;
	}
}

TStatId UWowLootSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowLootSubsystem, STATGROUP_Tickables);
}

AWowPickup* UWowLootSubsystem::Spawn(const FWowLootItem& Item, const FVector& Where, AActor* LeftBy)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_Client)
	{
		return nullptr;
	}
	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	UClass* Class = PickupClass ? *PickupClass : AWowPickup::StaticClass();
	AWowPickup* P = World->SpawnActor<AWowPickup>(Class, Where, FRotator(0.f, FMath::FRandRange(0.f, 360.f), 0.f), Params);
	if (P)
	{
		P->SetItem(Item);
		P->LeftBy = LeftBy;
		Items.Add(P);
	}
	return P;
}

bool UWowLootSubsystem::PickUp(AWowCharacter* Soldier, bool bUse)
{
	UWowWeaponComponent* W = Soldier ? Soldier->GetWeapon() : nullptr;
	UWowVitalsComponent* V = Soldier ? Soldier->GetVitals() : nullptr;
	Wow::Loadout* L = W ? W->GetLoadout() : nullptr;
	if (!L || !V || !Soldier->IsAlive())
	{
		return false;
	}
	const FVector Feet = Soldier->GetActorLocation() - FVector(0, 0, Soldier->GetSimpleCollisionHalfHeight());
	// What can still be carried before the body is overloaded (walking over takes nothing heavier).
	const Wow::Balance& Rules = Soldier->Rules();
	const double Room = Wow::Vitals::CarryCapacity(V->GetSheet(), Rules) - Wow::Vitals::LoadKg(V->GetSheet());
	// The nearest in reach (USE), or each one underfoot worth taking (walking over).
	AWowPickup* Best = nullptr;
	double BestD = 1e30;
	for (const TWeakObjectPtr<AWowPickup>& Weak : Items)
	{
		AWowPickup* P = Weak.Get();
		if (!P || !InReach(Feet, P->GetActorLocation()))
		{
			continue;
		}
		if (!bUse && (P->LeftBy.Get() == Soldier || !Wow::Loot::WantsAuto(*L, V->GetArmour(), ToRules(P->GetItem(), *W), Room)))
		{
			continue;
		}
		const double D = FVector::DistSquared(Feet, P->GetActorLocation());
		if (D < BestD)
		{
			BestD = D;
			Best = P;
		}
	}
	if (!Best)
	{
		return false;
	}
	const Wow::Loot::TakeResult R = Wow::Loot::Take(*L, V->GetArmour(), ToRules(Best->GetItem(), *W), bUse);
	if (!R.bTaken)
	{
		return false;
	}
	const FVector At = Best->GetActorLocation();
	Items.Remove(Best);
	Best->Destroy();
	// What it leaves: just ahead of the soldier, not to be walked straight back over.
	for (const Wow::Loot::Item& Left : R.Left)
	{
		Spawn(FromRules(Left, *W), At + Soldier->GetActorForwardVector() * 40.0, Soldier);
	}
	W->Changed();
	V->Changed();
	return true;
}

void UWowLootSubsystem::DropAll(AWowCharacter* Soldier)
{
	UWowWeaponComponent* W = Soldier ? Soldier->GetWeapon() : nullptr;
	UWowVitalsComponent* V = Soldier ? Soldier->GetVitals() : nullptr;
	if (!W || !V || !W->GetLoadout())
	{
		return;
	}
	const FVector Feet = Soldier->GetActorLocation() - FVector(0, 0, Soldier->GetSimpleCollisionHalfHeight());
	const std::vector<Wow::Loot::Item> Drop = Wow::Loot::DeathDrop(*W->GetLoadout(), V->GetArmour());
	// In a small ring round where they fell.
	for (size_t I = 0; I < Drop.size(); ++I)
	{
		const double A = Wow::Math::Tau * static_cast<double>(I) / static_cast<double>(FMath::Max<size_t>(Drop.size(), 1));
		Spawn(FromRules(Drop[I], *W), Feet + FVector(FMath::Cos(A), FMath::Sin(A), 0.0) * 60.0 + FVector(0, 0, 5.0));
	}
}

void UWowLootSubsystem::FillSpots(const TArray<FVector>& Spots, uint64 Seed, const TArray<FName>& Guns, AWowCharacter* CatalogFrom, int32 Most)
{
	UWowWeaponComponent* W = CatalogFrom ? CatalogFrom->GetWeapon() : nullptr;
	if (!W || !W->GetLoadout())
	{
		return;
	}
	std::vector<int> Choices;
	for (const FName& G : Guns)
	{
		const int32 Index = W->IndexOf(G);
		if (Index >= 0 && Index != 1)
		{
			Choices.push_back(Index);
		}
	}
	std::vector<Wow::WeaponData> Catalog;
	for (const Wow::WeaponSim& Sim : W->GetLoadout()->Weapons)
	{
		Catalog.push_back(Sim.Data);
	}
	Wow::Math::Random R(Seed);
	int32 Placed = 0;
	for (const FVector& At : Spots)
	{
		if (Placed >= Most)
		{
			break;
		}
		Spawn(FromRules(Wow::Loot::Roll(R, Choices, Catalog), *W), At);
		++Placed;
	}
}

const AWowPickup* UWowLootSubsystem::NearestGun(const FVector& From, double Reach) const
{
	const AWowPickup* Best = nullptr;
	double BestD = FMath::Square(Reach);
	for (const TWeakObjectPtr<AWowPickup>& Weak : Items)
	{
		const AWowPickup* P = Weak.Get();
		const double D = P && P->GetItem().Kind == static_cast<int32>(Wow::Loot::Kind::Gun) ? FVector::DistSquared(From, P->GetActorLocation()) : BestD;
		if (D < BestD)
		{
			BestD = D;
			Best = P;
		}
	}
	return Best;
}

const AWowPickup* UWowLootSubsystem::AtFeet(const UWorld* World, const FVector& Feet)
{
	const AWowPickup* Best = nullptr;
	double BestD = 1e30;
	for (TActorIterator<AWowPickup> It(const_cast<UWorld*>(World)); It; ++It)
	{
		const double D = InReach(Feet, It->GetActorLocation()) ? FVector::DistSquared(Feet, It->GetActorLocation()) : 1e30;
		if (D < BestD)
		{
			BestD = D;
			Best = *It;
		}
	}
	return Best;
}

void UWowLootSubsystem::Clear()
{
	for (const TWeakObjectPtr<AWowPickup>& Weak : Items)
	{
		if (AWowPickup* P = Weak.Get())
		{
			P->Destroy();
		}
	}
	Items.Reset();
}

void UWowLootSubsystem::Tick(float DeltaTime)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_Client || Items.IsEmpty())
	{
		return;
	}
	Items.RemoveAll([](const TWeakObjectPtr<AWowPickup>& P) { return !P.IsValid(); });
	// Walking over things (PUBG's auto pick-up).
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		PickUp(*It, false);
	}
}
