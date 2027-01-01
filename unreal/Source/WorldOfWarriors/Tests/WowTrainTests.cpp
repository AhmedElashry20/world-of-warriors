// The trains on a city's raised lines keep their times: each goes on without a leap, stands at every stop as long
// as it should, never runs into the one before it, and its carriages stand on the rail one behind another.
// Tools/trains_test.sh runs it on a map that has some.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "World/WowTrains.h"

class FWowTrainsCommand : public IAutomationLatentCommand
{
public:
	explicit FWowTrainsCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		const double Clock = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Clock : Began;
		const AWowTrains* Trains = nullptr;
		if (World && World->HasBegunPlay())
		{
			for (TActorIterator<AWowTrains> It(World); It; ++It)
			{
				Trains = *It;
			}
		}
		if (!Trains || World->GetTimeSeconds() < 2.0)
		{
			if (Clock - Began > 90.0)
			{
				Test->AddError(TEXT("no trains on this map"));
				return true;
			}
			return false;
		}
		int32 Running = 0;
		for (int32 L = 0; L < Trains->Lines.Num(); ++L)
		{
			const FWowTrainLine& Line = Trains->Lines[L];
			const int32 Count = Trains->TrainsOn(L);
			Running += Count;
			if (Count == 0)
			{
				Test->AddInfo(FString::Printf(TEXT("TRAINS line %d: too short for a train"), L));
				continue;
			}
			constexpr double Step = 0.1;
			const double Long = Line.Carriages * Line.CarriageLong;
			double Whole = 0.0;
			for (int32 K = 1; K < Line.Line.Num(); ++K)
			{
				Whole += FVector::Dist(Line.Line[K - 1], Line.Line[K]);
			}
			double Before = Trains->WhereAt(L, 0, 0.0), Stood = 0.0, Leap = 0.0, Close = 1.0e12;
			int32 Turns = 0, Stands = 0;
			for (double T = Step; T < 1800.0; T += Step)
			{
				double Speed = 0.0;
				const double At = Trains->WhereAt(L, 0, T, &Speed);
				if (At < Before - 1.0)
				{
					++Turns;
				}
				else
				{
					Leap = FMath::Max(Leap, At - Before);
				}
				if (Speed <= 0.0)
				{
					Stands += Stood <= 0.0 ? 1 : 0;
					Stood += Step;
				}
				else if (Stood > 0.0)
				{
					// (The first may have begun before nought.)
					if (Stands > 1 && (Stood < 20.0 || Stood > 24.0))
					{
						Test->AddError(FString::Printf(TEXT("line %d: it stood %.1f s at a stop"), L, Stood));
					}
					Stood = 0.0;
				}
				for (int32 Other = 1; Other < Count; ++Other)
				{
					double Gap = FMath::Abs(Trains->WhereAt(L, Other, T) - At);
					Gap = Line.bRing ? FMath::Min(FMath::Fmod(Gap, Whole), Whole - FMath::Fmod(Gap, Whole)) : Gap;
					Close = FMath::Min(Close, Gap);
				}
				Before = At;
			}
			Test->AddInfo(FString::Printf(TEXT("TRAINS line %d: %.0f m%s, %d trains, %d stops, came by %d times in half an hour, stood %d times, longest step %.2f m, nearest two %.0f m"),
				L, Whole / 100.0, Line.bRing ? TEXT(" round") : TEXT(""), Count, Line.Stops.Num(), Turns, Stands, Leap / 100.0, Count > 1 ? Close / 100.0 : -1.0));
			Test->TestTrue(FString::Printf(TEXT("line %d: no leap"), L), Leap <= Line.Speed * Step * 1.05);
			Test->TestTrue(FString::Printf(TEXT("line %d: it comes round again"), L), Turns >= 2);
			Test->TestTrue(FString::Printf(TEXT("line %d: it stands at its stops"), L), Line.Stops.Num() == 0 || Stands >= Line.Stops.Num());
			Test->TestTrue(FString::Printf(TEXT("line %d: one never runs into another"), L), Count < 2 || Close > Long);
		}
		Test->TestTrue(TEXT("some run"), Running > 0);
		// Those on the line now stand on it: at its height, and near its points.
		int32 Seen = 0, Off = 0;
		TInlineComponentArray<UInstancedStaticMeshComponent*> Rows(Trains);
		for (const UInstancedStaticMeshComponent* Row : Rows)
		{
			for (int32 K = 0; K < Row->GetInstanceCount(); ++K)
			{
				FTransform Where;
				Row->GetInstanceTransform(K, Where, true);
				if (Where.GetLocation().Z < -50000.0)
				{
					continue;
				}
				++Seen;
				double Nearest = 1.0e12;
				for (const FWowTrainLine& Line : Trains->Lines)
				{
					for (int32 P = 1; P < Line.Line.Num(); ++P)
					{
						Nearest = FMath::Min(Nearest, FMath::PointDistToSegment(Where.GetLocation(), Line.Line[P - 1], Line.Line[P]));
					}
				}
				// (In a bend a carriage's middle hangs a little inside it.)
				Off += Nearest > 80.0 ? 1 : 0;
			}
		}
		Test->AddInfo(FString::Printf(TEXT("TRAINS %d carriages on the lines now, %d off the rail"), Seen, Off));
		Test->TestTrue(TEXT("carriages on the lines"), Seen > 0);
		Test->TestEqual(TEXT("carriages off the rail"), Off, 0);
		return true;
	}

private:
	FAutomationTestBase* Test = nullptr;
	double Began = -1.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowTrainsTest, "WorldOfWarriors.Trains.Timetable",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowTrainsTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowTrainsCommand(this));
	return true;
}

#endif
