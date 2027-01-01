#include "Combat/WowLootSubsystem.h"

#include "Combat/WowMedView.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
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
	bool bLeans = false;
	const FTransform Lies = Settle(Where, Item, bFilling, bLeans);
	AWowPickup* P = World->SpawnActor<AWowPickup>(Class, Lies, Params);
	if (P)
	{
		P->Lean(bLeans);
		P->SetItem(Item);
		P->LeftBy = LeftBy;
		Items.Add(P);
	}
	return P;
}

bool UWowLootSubsystem::PickUp(AWowCharacter* Soldier, bool bUse, const AWowPickup* Only)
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
		if (!P || (Only && P != Only) || !InReach(Feet, P->GetActorLocation()))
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
	if (bUse)
	{
		Best = Before(Soldier);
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
	if (UWowMedView* Med = Soldier->GetMed())
	{
		Med->Took(At, bUse);
	}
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
	TGuardValue<bool> Filling(bFilling, true);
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

const AWowPickup* UWowLootSubsystem::Wanted(const AWowCharacter* Soldier, bool bGun, double Reach, TFunctionRef<bool(const AWowPickup&)> May) const
{
	const UWowWeaponComponent* W = Soldier ? Soldier->GetWeapon() : nullptr;
	const UWowVitalsComponent* V = Soldier ? Soldier->GetVitals() : nullptr;
	const Wow::Loadout* L = W ? W->GetLoadout() : nullptr;
	if (!L || !V)
	{
		return nullptr;
	}
	const FVector Feet = Soldier->FeetLocation();
	const double Room = Wow::Vitals::CarryCapacity(V->GetSheet(), Soldier->Rules()) - Wow::Vitals::LoadKg(V->GetSheet());
	const AWowPickup* Best = nullptr;
	double BestD = Reach;
	for (const TWeakObjectPtr<AWowPickup>& Weak : Items)
	{
		const AWowPickup* P = Weak.Get();
		// (What he laid down himself is not picked up by walking over it.)
		if (!P || P->LeftBy.Get() == Soldier || (P->GetItem().Kind == static_cast<int32>(Wow::Loot::Kind::Gun)) != bGun)
		{
			continue;
		}
		const FVector At = P->GetActorLocation();
		const double D = FVector::Dist2D(Feet, At) + 5.0 * FMath::Max(0.0, FMath::Abs(At.Z - Feet.Z) - 120.0);
		if (D < BestD && Wow::Loot::WantsAuto(*L, V->GetArmour(), ToRules(P->GetItem(), *W), Room) && May(*P))
		{
			BestD = D;
			Best = P;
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

AWowPickup* UWowLootSubsystem::Before(const AWowCharacter* Soldier) const
{
	if (!Soldier || !Soldier->IsAlive())
	{
		return nullptr;
	}
	const FVector Feet = Soldier->GetActorLocation() - FVector(0, 0, Soldier->GetSimpleCollisionHalfHeight());
	const FVector Eye = Soldier->EyeLocation();
	const FVector Look = Soldier->GetController() ? Soldier->GetControlRotation().Vector() : Soldier->GetBaseAimRotation().Vector();
	AWowPickup* Best = nullptr;
	double BestD = 1e30;
	for (const TWeakObjectPtr<AWowPickup>& Weak : All)
	{
		AWowPickup* P = Weak.Get();
		if (!P || !InReach(Feet, P->GetActorLocation()))
		{
			continue;
		}
		// (As far as it is, and as far off as it is from where he looks: a metre for a quarter turn.)
		const double Off = 1.0 - FVector::DotProduct(Look, (P->GetActorLocation() + FVector(0, 0, 8.0) - Eye).GetSafeNormal());
		const double D = FVector::Dist(Feet, P->GetActorLocation()) + Off * 100.0;
		if (D < BestD)
		{
			BestD = D;
			Best = P;
		}
	}
	return Best;
}

FTransform UWowLootSubsystem::Settle(const FVector& At, const FWowLootItem& Item, bool bFind, bool& bLeans) const
{
	// (The same places for the same round: everything here follows from the place itself.)
	FRandomStream Dice(static_cast<int32>(GetTypeHash(At.GridSnap(1.0))));
	const UWorld* World = GetWorld();
	const FVector Size = AWowPickup::SizeOf(Item);
	const bool bGun = Item.Kind == static_cast<int32>(Wow::Loot::Kind::Gun);
	const FCollisionObjectQueryParams Solid(ECC_WorldStatic);
	const FCollisionQueryParams Fine(SCENE_QUERY_STAT(WowLootLies), true);
	const auto Ray = [&](const FVector& From, const FVector& To, FHitResult& Hit) { return World->LineTraceSingleByObjectType(Hit, From, To, Solid, Fine) && !Hit.bStartPenetrating; };
	const auto Turned = [](const FVector& Up, double Yaw) { return FRotationMatrix::MakeFromZX(Up, FRotator(0.0, Yaw, 0.0).Vector()).ToQuat(); };
	const double AnyYaw = Dice.FRandRange(0.f, 360.f);
	FHitResult Ground;
	if (!Ray(At + FVector(0, 0, 70.0), At - FVector(0, 0, 400.0), Ground))
	{
		return FTransform(FRotator(0.0, AnyYaw, 0.0), At);
	}
	const FVector Floor = Ground.ImpactPoint;
	FTransform Out(Turned(Ground.ImpactNormal.Z > 0.6 ? Ground.ImpactNormal : FVector::UpVector, AnyYaw), Floor);
	if (!bFind)
	{
		return Out;
	}

	// A table, a counter, a ledge at a hand's height near by, level and with room for it.
	const auto Level = [&](const FVector& Spot, const FVector& Along, double& OutZ)
	{
		const FVector Across(-Along.Y, Along.X, 0.0);
		double Low = TNumericLimits<double>::Max(), High = -Low;
		for (const FVector2D& C : {FVector2D(0, 0), FVector2D(1, 1), FVector2D(1, -1), FVector2D(-1, 1), FVector2D(-1, -1)})
		{
			const FVector P = Spot + Along * (C.X * Size.X * 0.9) + Across * (C.Y * Size.Y * 0.9);
			FHitResult Top;
			if (!Ray(FVector(P.X, P.Y, Floor.Z + 150.0), FVector(P.X, P.Y, Floor.Z + 25.0), Top) || Top.ImpactNormal.Z < 0.97)
			{
				return false;
			}
			Low = FMath::Min(Low, Top.ImpactPoint.Z);
			High = FMath::Max(High, Top.ImpactPoint.Z);
		}
		OutZ = High;
		return High - Low < 1.5;
	};
	for (int32 I = 0; I < 10; ++I)
	{
		const double Yaw = AnyYaw + 36.0 * I, Off = 45.0 + 11.0 * (I % 6);
		const FVector Spot = Floor + FRotator(0.0, Yaw, 0.0).Vector() * Off;
		FHitResult Wall;
		double Z = 0.0;
		if (Ray(Floor + FVector(0, 0, 135.0), FVector(Spot.X, Spot.Y, Floor.Z + 135.0), Wall))
		{
			continue;
		}
		for (const double Turn : {0.0, 90.0})
		{
			const FVector Along = FRotator(0.0, Yaw + Turn, 0.0).Vector();
			if (Level(Spot, Along, Z))
			{
				return FTransform(Turned(FVector::UpVector, Yaw + Turn + Dice.FRandRange(-8.f, 8.f)), FVector(Spot.X, Spot.Y, Z));
			}
		}
	}

	// Else out of the way of feet: by the nearest wall, along it; some guns stood against it.
	FHitResult Best;
	double Nearest = 260.0;
	for (int32 I = 0; I < 12; ++I)
	{
		const FVector Dir = FRotator(0.0, 30.0 * I, 0.0).Vector(), From = Floor + FVector(0, 0, 22.0);
		FHitResult Wall;
		if (Ray(From, From + Dir * Nearest, Wall) && FMath::Abs(Wall.ImpactNormal.Z) < 0.15)
		{
			Best = Wall;
			Nearest = Wall.Distance;
		}
	}
	if (Best.bBlockingHit)
	{
		const FVector N = Best.ImpactNormal.GetSafeNormal2D();
		const bool bLean = bGun && Dice.FRand() < 0.4f;
		const double Room = bLean ? 24.0 : Size.Y + Dice.FRandRange(5.f, 22.f);
		const FVector Spot = Best.ImpactPoint + N * Room;
		FHitResult Under, High;
		if (Ray(FVector(Spot.X, Spot.Y, Floor.Z + 40.0), FVector(Spot.X, Spot.Y, Floor.Z - 40.0), Under) && Under.ImpactNormal.Z > 0.85)
		{
			const double Into = (-N).Rotation().Yaw;
			// (The wall must go up as far as the muzzle does.)
			if (bLean && Ray(FVector(Spot.X, Spot.Y, Under.ImpactPoint.Z + 78.0), FVector(Spot.X, Spot.Y, Under.ImpactPoint.Z + 78.0) - N * 40.0, High) && FMath::Abs(High.Distance - Room) < 5.0)
			{
				bLeans = true;
				return FTransform(FRotator(0.0, Into + Dice.FRandRange(-6.f, 6.f), 0.0), Under.ImpactPoint);
			}
			const double Along = Into + (Dice.FRand() < 0.5f ? 90.0 : -90.0) + Dice.FRandRange(-22.f, 22.f);
			return FTransform(Turned(Under.ImpactNormal, Along), Under.ImpactPoint);
		}
	}
	return Out;
}

void UWowLootSubsystem::ShowNear()
{
	// The player at this machine sees which thing his hand would go to.
	const double Now = GetWorld()->GetTimeSeconds();
	if (Now - NearAt < 0.1)
	{
		return;
	}
	NearAt = Now;
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	const AWowCharacter* S = PC && PC->IsLocalController() ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
	AWowPickup* P = S && !S->HandsBusy() ? Before(S) : nullptr;
	if (P != Near.Get())
	{
		if (Near.IsValid())
		{
			Near->SetNear(false);
		}
		if (P)
		{
			P->SetNear(true);
		}
		Near = P;
	}
}

void UWowLootSubsystem::Tick(float DeltaTime)
{
	UWorld* World = GetWorld();
	if (World && World->GetNetMode() != NM_DedicatedServer)
	{
		ShowNear();
	}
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
