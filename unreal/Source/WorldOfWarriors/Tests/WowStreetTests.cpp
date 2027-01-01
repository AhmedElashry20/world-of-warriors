// The street's things under fire, by the player's own weapon and feet: he fires at a parked car a shot at a time
// until it goes up (the tenth that strikes it, no sooner), a grenade is let go among the stalls, and he walks
// through what it spilt: never held up, and never on it. Then the shops' goods: a grenade before a row of crates, which
// tumble and come to rest on the ground with what was in them; and a pot shot off its place, a sack knocked over.
// Tools/street_test.sh runs it, on a map with no bots.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Combat/WowThrowable.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowStreetHarm.h"

class FWowStreetCommand : public IAutomationLatentCommand
{
public:
	explicit FWowStreetCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		UWowStreetHarm* Streets = World ? World->GetSubsystem<UWowStreetHarm>() : nullptr;
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 240.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out in step %d"), Step));
			return true;
		}
		if (!Me || !Me->IsAlive() || !GS || GS->bHeld || !Streets)
		{
			return false;
		}
		UWowWeaponComponent* Gun = Me->FindComponentByClass<UWowWeaponComponent>();
		const double Time = World->GetTimeSeconds();
		switch (Step)
		{
		case 0:
		{
			Standing = Streets->CarsStanding();
			if (!Test->TestTrue(FString::Printf(TEXT("There are parked cars (%d)"), Standing), Standing > 0) || !StandBefore(World, Me, Streets))
			{
				return true;
			}
			// (Counted by the weapon, not by the car. At five metres none goes wide of it.)
			Shots = 0;
			Whole = Me->GetVitals()->GetHealth();
			Gun->OnResolved.AddWeakLambda(Me, [this](uint32, AWowCharacter*, double, double) { ++Shots; });
			Wait = Time + 1.5;      // (his sights come up)
			++Step;
			return false;
		}
		case 1:
		{
			// A shot at a time, his eye kept on the car's side.
			PC->SetControlRotation((Car + FVector(0.0, 0.0, 70.0) - Me->EyeLocation()).Rotation());
			if (Time < Wait)
			{
				return false;
			}
			if (Streets->CarsBurnt() > 0)
			{
				Key(PC, EKeys::LeftMouseButton, false);
				Gun->OnResolved.RemoveAll(Me);
				Test->TestEqual(TEXT("The shots fired at the car when it went up"), Shots, 10);
				Test->AddInfo(FString::Printf(TEXT("CAR %d shots; %.0f health left %.1f m away; told to the others: %d"), Shots, Me->GetVitals()->GetHealth(),
					FVector::Dist(Car, Me->GetActorLocation()) / 100.0, GS->BurntCars.Num()));
				Test->TestTrue(TEXT("Whoever joins later is told of it"), GS->BurntCars.Num() == Streets->CarsBurnt());
				Test->TestTrue(TEXT("It hurts who stands by it as a grenade does"), Me->GetVitals()->GetHealth() < Whole);
				// What is left of it still stands in the way.
				FHitResult Hit;
				const FVector Side = (Me->EyeLocation() - Car).GetSafeNormal2D() * 400.0;
				Test->TestTrue(TEXT("Its shell still stops a bullet"), World->LineTraceSingleByObjectType(Hit, Car + Side + FVector(0.0, 0.0, 55.0), Car + FVector(0.0, 0.0, 55.0),
					FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), FCollisionQueryParams(NAME_None, false, Me)));
				Me->GetVitals()->HealTo(100.f);
				Wait = Time + 1.0;
				++Step;
				return false;
			}
			if (Shots > 14)
			{
				Test->AddError(FString::Printf(TEXT("%d shots and it still stands"), Shots));
				return true;
			}
			bDown = !bDown;
			Key(PC, EKeys::LeftMouseButton, bDown);
			Wait = Time + (bDown ? 0.05 : 0.45);
			return false;
		}
		case 2:
		{
			if (Time < Wait)
			{
				return false;
			}
			// The fuel that burns on the road: two seconds in it, and then two beside it.
			if (Heat < 3)
			{
				FVector Flame;
				if (!Test->TestTrue(TEXT("Fuel burns on the road by it"), Streets->NearestFire(Me->GetActorLocation(), Flame)))
				{
					return true;
				}
				const double Health = Me->GetVitals()->GetHealth();
				if (Heat == 0)
				{
					Me->GetVitals()->HealTo(100.f);
					Me->SetActorLocation(Flame + FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight() + 4.0), false, nullptr, ETeleportType::TeleportPhysics);
				}
				else if (Heat == 1)
				{
					const double Lost = Whole - Health;
					Test->AddInfo(FString::Printf(TEXT("FIRE %.0f health lost in two seconds"), Lost));
					Test->TestTrue(TEXT("It burns who stands in it, as the rules say"), FMath::Abs(Lost - 2.0 * Wow::Flames::PerSecond) <= Wow::Flames::PerSecond * Wow::Flames::Every + 1.0);
					Me->SetActorLocation(Car + (Flame - Car).GetSafeNormal2D() * 700.0 + FVector(0.0, 0.0, 120.0), false, nullptr, ETeleportType::TeleportPhysics);
				}
				else
				{
					Test->TestTrue(TEXT("And nobody a few steps off"), Health >= Whole - 0.5);
					Me->GetVitals()->HealTo(100.f);
				}
				Whole = Me->GetVitals()->GetHealth();
				Wait = Time + (Heat < 2 ? 2.05 : 0.0);
				++Heat;
				return false;
			}
			if (Streets->NumStalls() == 0)
			{
				Test->AddInfo(TEXT("No stalls in this place (the districts of today have none): the cars alone were tried"));
				return true;
			}
			if (!Test->TestTrue(TEXT("There is a stall with something on it"), Streets->NearestStall(Me->GetActorLocation(), Stall)))
			{
				return true;
			}
			// (He is out of its reach.)
			Me->TeleportTo(Stall + FVector(0.0, 0.0, 3000.0), FRotator::ZeroRotator, false, true);
			AWowThrowable* Frag = World->SpawnActor<AWowThrowable>(Stall + FVector(0.0, 0.0, 120.0) + FVector(1.0, 0.3, 0.0).GetSafeNormal() * 150.0, FRotator::ZeroRotator);
			Frag->Launch(Wow::Throwables::Frag, FVector::ZeroVector, 0.6, PC);
			Wait = Time + 4.5;
			++Step;
			return false;
		}
		case 3:
		{
			if (Time < Wait)
			{
				return false;
			}
			const TArray<FVector> Lies = Streets->PiecesAt();
			int32 Ground = 0;
			for (const FVector& P : Lies)
			{
				FHitResult Down;
				Ground += World->LineTraceSingleByObjectType(Down, P, P - FVector(0.0, 0.0, 30.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)) && P.Z < Stall.Z + 35.0 ? 1 : 0;
			}
			Test->AddInfo(FString::Printf(TEXT("SPILT %d pieces, %d of them on the ground"), Lies.Num(), Ground));
			Test->TestTrue(TEXT("The grenade spills the stall over the ground"), Lies.Num() > 15 && Ground > Lies.Num() / 2);
			if (!WalkThrough(World, Me, Lies))
			{
				Test->AddError(TEXT("No open way through what lies there"));
				return true;
			}
			PC->SetControlRotation(Way.Rotation());
			Wait = Time + 0.6;
			++Step;
			return false;
		}
		case 4:
		{
			if (Time < Wait)
			{
				return false;
			}
			From = Me->GetActorLocation();
			Key(PC, EKeys::W, true);
			Wait = Time + 1.6;
			Under = 0;
			Nearest = 1.0e9f;
			++Step;
			return false;
		}
		case 5:
		{
			const FVector Feet = Me->GetActorLocation() - FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight());
			const float Close = Streets->NearestPiece(Feet);
			Nearest = FMath::Min(Nearest, Close);
			Under += Close < 14.f ? 1 : 0;
			Speeds = FMath::Max(Speeds, Me->GetVelocity().Size2D());
			if (Time < Wait)
			{
				return false;
			}
			Key(PC, EKeys::W, false);
			const double Went = FVector::Dist2D(From, Me->GetActorLocation());
			Test->AddInfo(FString::Printf(TEXT("WALKED %.2f m through %d pieces lying in his way (%.1f m/s); the nearest to his feet's middle %.0f cm, %d frames under them"), Went / 100.0, InWay, Speeds / 100.0, Nearest, Under));
			Test->TestTrue(TEXT("Nothing of it holds him up"), Went > 1.6 * Speeds * 0.75 && Went > 300.0);
			Test->TestTrue(TEXT("He never treads on one"), Under == 0);
			++Step;
			return false;
		}
		case 6:
		{
			if (!Streets->NearestGoods(Me->GetActorLocation(), TEXT("sold_crate"), Stall))
			{
				Test->AddInfo(TEXT("GOODS none on this map"));
				return true;
			}
			Me->TeleportTo(Stall + FVector(0.0, 0.0, 3000.0), FRotator::ZeroRotator, false, true);
			Lay = Streets->LooseLying();
			AWowThrowable* Frag = World->SpawnActor<AWowThrowable>(Stall + FVector(0.0, 0.0, 120.0) + FVector(1.0, 0.3, 0.0).GetSafeNormal() * 150.0, FRotator::ZeroRotator);
			Frag->Launch(Wow::Throwables::Frag, FVector::ZeroVector, 0.6, PC);
			Wait = Time + 9.0;
			++Step;
			return false;
		}
		case 7:
		{
			if (Time < Wait)
			{
				return false;
			}
			int32 Out = 0, Still = 0, Heaped = 0, Ground = 0;
			Streets->TossedNow(Out, Still, Heaped);
			for (const FVector& P : Streets->TossedAt())
			{
				FHitResult Down;
				Ground += World->LineTraceSingleByObjectType(Down, P + FVector(0.0, 0.0, 5.0), P - FVector(0.0, 0.0, 45.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)) ? 1 : 0;
			}
			Test->AddInfo(FString::Printf(TEXT("GOODS %d thrown, %d of them still after 8 s, %d on something; %d pieces more lie about"), Out, Still, Ground, Streets->LooseLying() - Lay));
			Test->TestTrue(TEXT("The grenade throws the shop's crates about"), Out > 0 && Streets->LooseLying() > Lay);
			Test->TestTrue(TEXT("They come to rest"), Still >= FMath::CeilToInt32(Out * 0.9f));
			Test->TestTrue(TEXT("On the ground, not in it nor in the air"), Ground >= FMath::CeilToInt32(Out * 0.9f));
			// One bullet through a pot; so many through a sack as knock it over.
			FVector Pot, Sack;
			if (Streets->NearestGoods(Me->GetActorLocation(), TEXT("sold_pot"), Pot))
			{
				Streets->Grazed(Pot + FVector(250.0, 0.0, 12.0), Pot + FVector(-250.0, 0.0, 12.0));
				int32 Now1 = 0;
				Streets->TossedNow(Now1, Still, Heaped);
				Test->TestTrue(TEXT("A bullet knocks a pot off its place"), Now1 > Out);
				Out = Now1;
			}
			if (Streets->NearestGoods(Me->GetActorLocation(), TEXT("sold_sack"), Sack))
			{
				for (int32 I = 0; I < 6; ++I)
				{
					Streets->Grazed(Sack + FVector(250.0, 0.0, 30.0), Sack + FVector(-250.0, 0.0, 30.0));
				}
				int32 Now1 = 0;
				Streets->TossedNow(Now1, Still, Heaped);
				Test->TestEqual(TEXT("Six bullets leave a sack standing"), Now1, Out);
				Streets->Grazed(Sack + FVector(250.0, 0.0, 30.0), Sack + FVector(-250.0, 0.0, 30.0));
				Streets->TossedNow(Now1, Still, Heaped);
				Test->TestTrue(TEXT("The seventh knocks it over"), Now1 > Out);
			}
			return true;
		}
		default:
			return true;
		}
	}

private:
	static void Key(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}

	static bool Floor(const UWorld* World, const FVector& At, FVector& Out)
	{
		FHitResult Hit;
		if (!World->LineTraceSingleByObjectType(Hit, At + FVector(0.0, 0.0, 150.0), At - FVector(0.0, 0.0, 200.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			return false;
		}
		Out = Hit.ImpactPoint;
		return true;
	}

	static bool IsIt(const FHitResult& Hit, const FVector& At)
	{
		const UInstancedStaticMeshComponent* Of = Cast<UInstancedStaticMeshComponent>(Hit.GetComponent());
		FTransform Stands;
		return Of && Of->GetInstanceTransform(Hit.Item, Stands, true) && Stands.GetLocation().Equals(At, 2.0);
	}

	// Five metres from a car with nothing between.
	bool StandBefore(const UWorld* World, AWowCharacter* Me, UWowStreetHarm* Streets)
	{
		FVector Around = Me->GetActorLocation();
		for (int32 Try = 0; Try < 40; ++Try)
		{
			if (!Streets->NearestCar(Around + FVector(Try * 700.0 * ((Try % 2) * 2 - 1), (Try % 3) * 900.0, 0.0), Car))
			{
				break;
			}
			for (int32 K = 0; K < 16; ++K)
			{
				const FVector Side = FRotator(0.0, K * 22.5, 0.0).Vector();
				FVector Foot;
				if (!Floor(World, Car + Side * 520.0, Foot) || FMath::Abs(Foot.Z - Car.Z) > 30.0)
				{
					continue;
				}
				const FVector Eye = Foot + FVector(0.0, 0.0, 165.0);
				FHitResult Hit;
				const FVector Middle = Foot + FVector(0.0, 0.0, 100.0);
				if (World->OverlapBlockingTestByChannel(Middle, FQuat::Identity, ECC_Pawn, FCollisionShape::MakeCapsule(45.f, 88.f)) ||
					!World->LineTraceSingleByObjectType(Hit, Eye, Car + FVector(0.0, 0.0, 70.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), FCollisionQueryParams(NAME_None, true)) ||
					FVector::Dist2D(Hit.ImpactPoint, Car) > 260.0)
				{
					continue;
				}
				// (Nor anything lower, that he could be behind when it goes up.)
				if (!World->LineTraceSingleByObjectType(Hit, Middle, Car + FVector(0.0, 0.0, 80.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)) || !IsIt(Hit, Car))
				{
					continue;
				}
				return Me->TeleportTo(Middle, (Car - Eye).Rotation(), false, true);
			}
		}
		Test->AddError(TEXT("No car with open ground before it"));
		return false;
	}

	// The straight open way that has the most of them lying in it.
	bool WalkThrough(const UWorld* World, AWowCharacter* Me, const TArray<FVector>& Lies)
	{
		InWay = 0;
		FVector Start = FVector::ZeroVector;
		for (const FVector& P : Lies)
		{
			for (int32 K = 0; K < 12; ++K)
			{
				const FVector Along = FRotator(0.0, K * 30.0, 0.0).Vector();
				FVector A, B;
				if (!Floor(World, P - Along * 200.0, A) || !Floor(World, P + Along * 620.0, B) || FMath::Abs(A.Z - B.Z) > 25.0)
				{
					continue;
				}
				FHitResult Hit;
				const FVector Up(0.0, 0.0, 105.0);
				if (World->SweepSingleByChannel(Hit, A + Up, B + Up, FQuat::Identity, ECC_Pawn, FCollisionShape::MakeCapsule(42.f, 88.f), FCollisionQueryParams(NAME_None, false, Me)))
				{
					continue;
				}
				int32 N = 0;
				for (const FVector& Q : Lies)
				{
					N += FMath::PointDistToSegment(Q, FVector(A.X, A.Y, Q.Z), FVector(B.X, B.Y, Q.Z)) < 22.0 ? 1 : 0;
				}
				if (N > InWay)
				{
					InWay = N;
					Start = A;
					Way = Along;
				}
			}
		}
		return InWay > 0 && Me->TeleportTo(Start + FVector(0.0, 0.0, 95.0), Way.Rotation(), false, true);
	}

	FAutomationTestBase* Test = nullptr;
	int32 Step = 0;
	int32 Heat = 0;
	double Began = -1.0;
	double Wait = 0.0;
	int32 Lay = 0;
	FVector Car = FVector::ZeroVector;
	FVector Stall = FVector::ZeroVector;
	FVector From = FVector::ZeroVector;
	FVector Way = FVector::ForwardVector;
	int32 Standing = 0;
	int32 Shots = 0;
	float Whole = 100.f;
	int32 InWay = 0;
	int32 Under = 0;
	float Nearest = 1.0e9f;
	double Speeds = 0.0;
	bool bDown = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowStreetTest, "WorldOfWarriors.Street.Fire",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowStreetTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowStreetCommand(this));
	return true;
}

#endif
