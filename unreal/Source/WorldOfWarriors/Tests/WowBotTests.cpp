// Watches the bots play a match among themselves (the player's own soldier is put out of the way) and
// says how it went: kills a minute, what each spent its time at, who stood about, the mode's goal.
// Tools/bots_test.sh runs it, without drawing and as fast as the machine can:
//   sh unreal/Tools/bots_test.sh <map> "<?game=...?time=...>" <seconds>
// ROOF="x,y,z" (Unreal's cm) before it: one of them is set down there once he has landed, and it is told when he is in the street again.
// FIRE=6 before it: so many times one of them is stood in the fire of a car that has gone up, and it is told how long he stays in it.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowStreetHarm.h"

class FWowWatchCommand : public IAutomationLatentCommand
{
public:
	explicit FWowWatchCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FParse::Value(FCommandLine::Get(), TEXT("WowWatch="), Length);
		FParse::Value(FCommandLine::Get(), TEXT("WowLeast="), Least);
		FParse::Value(FCommandLine::Get(), TEXT("WowFires="), Fires);
		FString At;
		TArray<FString> Parts;
		if (FParse::Value(FCommandLine::Get(), TEXT("WowRoof="), At, false) && At.ParseIntoArray(Parts, TEXT(",")) == 3)
		{
			Roof = FVector(FCString::Atod(*Parts[0]), FCString::Atod(*Parts[1]), FCString::Atod(*Parts[2]));
		}
	}

	virtual bool Update() override
	{
		const double Real = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Real : Began;
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		if (!GS || GS->Phase != EWowMatchPhase::Playing)
		{
			if (From >= 0.0)
			{
				return Say(World);  // the match is over
			}
			if (Real - Began > 200.0)
			{
				Test->AddError(TEXT("No match began"));
				return true;
			}
			return false;
		}
		const double Now = World->GetTimeSeconds();
		if (From < 0.0)
		{
			From = Last = Now;
			FApp::SetUseFixedTimeStep(true);
			FApp::SetFixedDeltaTime(1.0 / 30.0);
		}
		const double Dt = Now - Last;
		Last = Now;
		if (APlayerController* PC = World->GetFirstPlayerController())
		{
			if (APawn* Mine = PC->GetPawn(); Mine && Mine->GetActorLocation().Z < 50000.0)
			{
				Mine->SetActorLocation(Mine->GetActorLocation() + FVector(0.0, 0.0, 100000.0), false, nullptr, ETeleportType::TeleportPhysics);
				Cast<ACharacter>(Mine)->GetCharacterMovement()->DisableMovement();
			}
		}
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			const AWowCharacter* Body = It->GetPawn<AWowCharacter>();
			FOne& O = All.FindOrAdd(*It);
			if (!Body || !Body->IsAlive() || !It->GetBrain())
			{
				O.bNew = true;
				O.Still = 0.0;
				continue;
			}
			const FVector At = Body->GetActorLocation();
			if (O.bNew)
			{
				O.At = O.Stood = At;
				O.bNew = false;
			}
			O.Walked += FVector::Dist2D(At, O.At) / 100.0;
			O.At = At;
			if (FVector::Dist2D(At, O.Stood) > 200.0)
			{
				O.Stood = At;
				O.Still = 0.0;
			}
			O.Still += Dt;
			if (O.Still > O.Longest)
			{
				O.Longest = O.Still;
				O.Where = At;
				O.Doing = static_cast<int32>(It->GetBrain()->Mode);
				O.Off = Wow::Ai::Flat(It->GetBrain()->LastKnown, WowConvert::ToRules(At));
				O.Health = It->GetBrain()->Body.Health;
				O.bCover = It->GetBrain()->InCover();
				O.bPlace = It->GetBrain()->bObjective;
				const Wow::Loadout* Kit = Body->GetWeapon() ? Body->GetWeapon()->GetLoadout() : nullptr;
				O.More = FString::Printf(TEXT("%s%s%s"), Kit && Kit->PrimaryEmpty() ? TEXT(", no long gun") : TEXT(""), It->GetErrand() ? TEXT(", gone for a thing") : TEXT(""),
					Body->IsKnocked() ? TEXT(", down") : TEXT(""));
				if (O.Still > 30.0)
				{
					O.More += TEXT(" [") + It->Tell() + TEXT("]");
				}
			}
			if (!Wow::Drop::InAir(Body->DropPhase()))
			{
				O.Down = O.Down < 0.0 ? Now : O.Down;
				const Wow::Loadout* Held = Body->GetWeapon() ? Body->GetWeapon()->GetLoadout() : nullptr;
				O.Armed = O.Armed < 0.0 && Held && !Held->PrimaryEmpty() ? Now : O.Armed;
			}
			Spent[FMath::Clamp(static_cast<int32>(It->GetBrain()->Mode), 0, 4)] += Dt;
			Covered += It->GetBrain()->InCover() ? Dt : 0.0;
			Alive += Dt;
			for (int32 T = 0; T < 5; ++T)
			{
				Fast[T] += Body->GetVelocity().Size2D() > 480.0 && static_cast<int32>(It->GetBrain()->Mode) == T ? Dt : 0.0;
			}
			if (Body->GetWeapon() && Body->GetWeapon()->GetShotAt() > O.ShotAt)
			{
				O.ShotAt = Body->GetWeapon()->GetShotAt();
				++Fired;
				Afar += FVector::Dist(WowConvert::ToUnreal(It->GetBrain()->LastKnown), At) / 100.0;
			}
			if (!Watched.Contains(Body))
			{
				Watched.Add(Body);
				const_cast<AWowCharacter*>(Body)->OnWowHit.AddLambda([this](const FWowHit& H) { ++Struck; Took += H.Amount; });
			}
			Prone += Body->Stance() == 2 ? Dt : 0.0;
			Crouched += Body->Stance() == 1 ? Dt : 0.0;
		}
		if (!Roof.IsZero())
		{
			StepRoof(World, Now);
		}
		if (Fires > 0)
		{
			StepFire(World, Now);
		}
		// The first contact: when any two enemies fought.
		if (FirstKill < 0.0 && Kills(World) > 0)
		{
			FirstKill = Now - From;
		}
		if (Now - From >= Length || Real - Began > 1500.0)
		{
			return Say(World);
		}
		return false;
	}

private:
	// One after another is stood still in the fuel that burns by a car, which is far from all of them when it goes up.
	void StepFire(UWorld* World, double Now)
	{
		UWowStreetHarm* Streets = World->GetSubsystem<UWowStreetHarm>();
		if (!Streets || Now - From < 25.0)
		{
			return;
		}
		AWowCharacter* Body = Burning.Get();
		if (FireAt >= 0.0)
		{
			const bool bUp = Body && Body->IsAlive() && !Body->IsKnocked();
			const bool bIn = bUp && Streets->InFire(Body->FeetLocation());
			OutSince = bIn || !bUp ? -1.0 : OutSince < 0.0 ? Now : OutSince;
			// (Out of it, and for two seconds: who turns round and goes back in is not out.)
			if (Body && Now >= TrailAt)
			{
				TrailAt = Now + 0.25;
				Trail += FString::Printf(TEXT(" %s%.0f@%.1fm,%.1fm/s"), bIn ? TEXT("*") : TEXT(""), Body->GetVitals()->GetHealth(), FVector::Dist2D(Body->GetActorLocation(), FireFrom) / 100.0, Body->GetVelocity().Size2D() / 100.0);
				if (const AWowBotController* Mind = Body->GetController<AWowBotController>(); Mind && bIn && Now - FireAt > 1.0)
				{
					Trail += TEXT(" [") + Mind->Tell() + FString::Printf(TEXT(", %d dangers]"), static_cast<int32>(const_cast<AWowBotController*>(Mind)->GetBrain()->Dangers.size()));
				}
			}
			if (bUp && Now - FireAt < 15.0 && (OutSince < 0.0 || Now - OutSince < 2.0))
			{
				return;
			}
			const FString Said = FString::Printf(TEXT("FIRE %s after %.1f s, %.0f health lost"), bUp ? (OutSince >= 0.0 ? TEXT("out of it") : TEXT("still in it")) : TEXT("down"),
				(OutSince >= 0.0 ? OutSince : Now) - FireAt, Body ? HealthWas - Body->GetVitals()->GetHealth() : HealthWas);
			const TArray<FWowFallen>& Dead = World->GetGameState<AWowGameState>()->Fallen();
			Test->AddInfo(Said + (bUp || Dead.IsEmpty() ? FString() : TEXT(", by ") + Dead.Last().With.ToString() + TEXT(" of ") + Dead.Last().Killer) + TEXT(";") + Trail);
			// (Shot by somebody meanwhile, he tells nothing of the fire.)
			const bool bShot = !bUp && !Dead.IsEmpty() && Dead.Last().With != TEXT("fire");
			if (!bShot && (!bUp || OutSince < 0.0 || OutSince - FireAt > 3.0))
			{
				Test->AddError(TEXT("He did not leave the fire: ") + Said);
			}
			FireAt = -1.0;
			--Fires;
			return;
		}
		FVector Flame;
		if (!Streets->NearestFire(Streets->CarsBurnt() > 0 ? LitAt : FVector::ZeroVector, Flame) || Now - LitWhen > 12.0)
		{
			for (TActorIterator<AWowBotController> It(World); It && Now - LitWhen > 12.0; ++It)
			{
				const AWowCharacter* Near = It->GetPawn<AWowCharacter>();
				FVector Car;
				if (Near && Near->IsAlive() && Streets->NearestCar(Near->GetActorLocation() + FVector(4000.0, 0.0, 0.0), Car) && FVector::Dist2D(Car, Near->GetActorLocation()) > 2000.0)
				{
					Streets->Blasted(Car, nullptr);
					LitAt = Car;
					LitWhen = Now;
				}
			}
			return;
		}
		if (Now - LitWhen < 2.0)
		{
			return;
		}
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			AWowCharacter* One = It->GetPawn<AWowCharacter>();
			if (One && One->IsAlive() && !One->IsKnocked() && !Wow::Drop::InAir(One->DropPhase()) && !Stood.Contains(One) && One->GetVitals()->GetHealth() > 60.f)
			{
				One->GetCharacterMovement()->StopMovementImmediately();
				// (Beside the car, not in its side: where there is room for him.)
				if (!One->TeleportTo(Flame + FVector(0.0, 0.0, One->GetSimpleCollisionHalfHeight() + 4.0), One->GetActorRotation()) || !Streets->InFire(One->FeetLocation()))
				{
					LitWhen = -99.0;      // (no room in this one: another car)
					return;
				}
				Stood.Add(One);
				Burning = One;
				HealthWas = One->GetVitals()->GetHealth();
				FireAt = Now;
				FireFrom = Flame;
				OutSince = -1.0;
				TrailAt = Now;
				Trail.Reset();
				return;
			}
		}
	}

	void StepRoof(UWorld* World, double Now)
	{
		if (!Climber.IsValid() && RoofAt < 0.0)
		{
			for (TActorIterator<AWowBotController> It(World); It && Now - From > 20.0; ++It)
			{
				AWowCharacter* Body = It->GetPawn<AWowCharacter>();
				if (Body && Body->IsAlive() && !Wow::Drop::InAir(Body->DropPhase()) && Body->HasCanopy())
				{
					Body->SetActorLocation(Roof, false, nullptr, ETeleportType::TeleportPhysics);
					Climber = Body;
					RoofAt = Now;
					break;
				}
			}
			return;
		}
		const AWowCharacter* Body = Climber.Get();
		if (RoofAt < 0.0 || bRoofSaid)
		{
			return;
		}
		const bool bUp = Body && Body->IsAlive();
		if (!bUp || Now - RoofAt > 120.0 || (Body->GetActorLocation().Z < Roof.Z - 800.0 && !Wow::Drop::InAir(Body->DropPhase()) && !Body->GetCharacterMovement()->IsFalling()))
		{
			bRoofSaid = true;
			const FString Said = FString::Printf(TEXT("ROOF %.0f s: %s, at %s"), Now - RoofAt, bUp ? *FString::Printf(TEXT("alive, health %.0f"), Body->GetVitals()->GetHealth()) : TEXT("dead"), Body ? *Body->GetActorLocation().ToCompactString() : TEXT("-"));
			Test->AddInfo(Said);
			if (!bUp || Now - RoofAt > 120.0)
			{
				Test->AddError(TEXT("He did not come down off the roof: ") + Said);
			}
		}
	}

	static int32 Kills(UWorld* World)
	{
		int32 Sum = 0;
		for (TActorIterator<AWowPlayerState> It(World); It; ++It)
		{
			Sum += It->Kills;
		}
		return Sum;
	}

	bool Say(UWorld* World)
	{
		FApp::SetUseFixedTimeStep(false);
		const double For = FMath::Max(1.0, Last - From);
		const int32 Sum = World ? Kills(World) : 0;
		const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		const FString Scores = GS ? FString::Printf(TEXT("%d : %d"), GS->ScoreTeam0, GS->ScoreTeam1) : FString();
		Test->AddInfo(FString::Printf(TEXT("MATCH %.0f s: %d kills, %.1f a minute, the first after %.0f s, score %s"), For, Sum, Sum * 60.0 / For, FirstKill, *Scores));
		const double A = FMath::Max(1.0, Alive);
		Test->AddInfo(FString::Printf(TEXT("TIME patrol %.0f%% (%.0f%% fast), investigate %.0f%% (%.0f%%), combat %.0f%%, retreat %.0f%%, search %.0f%%; in cover %.0f%%, crouched %.0f%%, prone %.0f%%"),
			Spent[0] / A * 100.0, Fast[0] / FMath::Max(Spent[0], 1.0) * 100.0, Spent[1] / A * 100.0, Fast[1] / FMath::Max(Spent[1], 1.0) * 100.0, Spent[2] / A * 100.0, Spent[3] / A * 100.0,
			Spent[4] / A * 100.0, Covered / A * 100.0, Crouched / A * 100.0, Prone / A * 100.0));
		Test->AddInfo(FString::Printf(TEXT("SHOTS %d at %.0f m, %d hits (%.0f%%) of %.0f"), Fired, Afar / FMath::Max(1, Fired), Struck, Struck * 100.0 / FMath::Max(1, Fired), Took / FMath::Max(1, Struck)));
		double Way = 0.0;
		for (const TPair<TWeakObjectPtr<AWowBotController>, FOne>& P : All)
		{
			Way += P.Value.Walked;
			if (P.Value.Longest > 25.0)
			{
				const AWowPlayerState* PS = P.Key.IsValid() ? P.Key->GetPlayerState<AWowPlayerState>() : nullptr;
				Test->AddInfo(FString::Printf(TEXT("STOOD %s (team %d) %.0f s at %s, in state %hs, health %.0f, he at %.0f m%s%s"), PS ? *PS->GetPlayerName() : TEXT("-"), PS ? PS->Team : -1, P.Value.Longest,
					*P.Value.Where.ToCompactString(), Wow::Ai::StateName(static_cast<Wow::Ai::State>(P.Value.Doing)), P.Value.Health, P.Value.Off,
					P.Value.bCover ? TEXT(", in cover") : TEXT(""), P.Value.bPlace ? TEXT(", a place to hold") : TEXT("")) + P.Value.More);
			}
		}
		TArray<double> Took2;
		for (const TPair<TWeakObjectPtr<AWowBotController>, FOne>& P : All)
		{
			if (P.Value.Armed >= 0.0)
			{
				Took2.Add(P.Value.Armed - P.Value.Down);
			}
		}
		Took2.Sort();
		if (Took2.Num() > 0)
		{
			Test->AddInfo(FString::Printf(TEXT("TIME to a long gun: %d of %d had one, half of them within %.0f s, the last after %.0f s"), Took2.Num(), All.Num(), Took2[Took2.Num() / 2], Took2.Last()));
		}
		Test->AddInfo(FString::Printf(TEXT("WALKED %.0f m together, %.1f m a second each"), Way, Way / A));
		if (GS && GS->Flags.Num() > 0)
		{
			FString Own;
			for (const FWowFlagState& F : GS->Flags)
			{
				Own += FString::Printf(TEXT(" %d (%.2f)"), F.Owner, F.Progress);
			}
			Test->AddInfo(TEXT("FLAGS") + Own);
		}
		if (Sum * 60.0 / For < Least)
		{
			Test->AddError(FString::Printf(TEXT("Fewer than %.1f kills a minute"), Least));
		}
		return true;
	}

	struct FOne
	{
		bool bNew = true;
		FVector At = FVector::ZeroVector;
		FVector Stood = FVector::ZeroVector;
		FVector Where = FVector::ZeroVector;
		double Walked = 0.0;
		double Still = 0.0;
		double Longest = 0.0;
		int32 Doing = 0;
		double Off = 0.0;
		double Health = 0.0;
		bool bCover = false;
		bool bPlace = false;
		FString More;
		double ShotAt = 0.0;
		double Down = -1.0;     // when his feet touched, and when he had a long gun
		double Armed = -1.0;
	};
	TSet<TWeakObjectPtr<const AWowCharacter>> Watched;
	int32 Fired = 0;
	int32 Struck = 0;
	double Took = 0.0;
	double Afar = 0.0;

	FAutomationTestBase* Test = nullptr;
	double Length = 300.0;
	double Least = 0.0;
	double Began = -1.0;
	double From = -1.0;
	double Last = 0.0;
	double FirstKill = -1.0;
	double Alive = 0.0;
	double Covered = 0.0;
	double Prone = 0.0;
	double Crouched = 0.0;
	double Spent[5] = {};
	double Fast[5] = {};
	TMap<TWeakObjectPtr<AWowBotController>, FOne> All;
	FVector Roof = FVector::ZeroVector;
	TWeakObjectPtr<AWowCharacter> Climber;
	double RoofAt = -1.0;
	int32 Fires = 0;
	TWeakObjectPtr<AWowCharacter> Burning;
	TSet<TWeakObjectPtr<AWowCharacter>> Stood;
	FVector LitAt = FVector::ZeroVector;
	double LitWhen = -99.0, FireAt = -1.0, OutSince = -1.0;
	float HealthWas = 0.f;
	FVector FireFrom = FVector::ZeroVector;
	double TrailAt = 0.0;
	FString Trail;      // (health, how far from where he was put, how fast; *: in the flames)
	bool bRoofSaid = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowWatchTest, "WorldOfWarriors.Bots.Match",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowWatchTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowWatchCommand(this));
	return true;
}

#endif
