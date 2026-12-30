// A whole match of any mode, bots alone, measured (Tools/mode_test.sh): how long it was, the kills, the
// first contact, the places taken, how the fallen came back (never where an enemy sees them or stands
// near), how long anyone stood idle in the open. On a dedicated server with nothing drawn it runs as
// fast as the machine can, with a fixed step:
//   UnrealEditor WorldOfWarriors.uproject "/Game/Maps/Cairo?game=dom" -server -nullrhi -benchmark -FPS=30
//     -WowModeFor=900 -ExecCmds="Automation RunTests WorldOfWarriors.Modes; Quit"

#include "Misc/AutomationTest.h"
#include "Core/WowConvert.h"
#include "GameFramework/PlayerState.h"
#include "NavigationSystem.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Rules/WowDrop.h"
#include "Survival/WowVitalsComponent.h"

namespace
{
	UWorld* ModeWorld()
	{
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			if ((Context.WorldType == EWorldType::Game || Context.WorldType == EWorldType::PIE) && Context.World())
			{
				return Context.World();
			}
		}
		return nullptr;
	}

	bool ModeClearLine(const UWorld* World, const FVector& A, const FVector& B)
	{
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowModeSight), false);
		return !World->LineTraceTestByObjectType(A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
	}
}

class FWowModeCommand : public IAutomationLatentCommand
{
public:
	explicit FWowModeCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FParse::Value(FCommandLine::Get(), TEXT("WowModeFor="), Longest);
		FParse::Value(FCommandLine::Get(), TEXT("WowRounds="), Rounds);
	}

	virtual bool Update() override
	{
		UWorld* World = ModeWorld();
		if (!World || !World->HasBegunPlay())
		{
			return false;
		}
		if (!bReopened)
		{
			// From its very start, with its options.
			bReopened = true;
			Before = World;
			FString Url = UWorld::RemovePIEPrefix(World->GetOutermost()->GetName());
			for (const FString& Op : World->URL.Op)
			{
				Url += TEXT("?") + Op;
			}
			World->ServerTravel(Url, true);
			return false;
		}
		AWowGameState* GS = World->GetGameState<AWowGameState>();
		AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
		if (World == Before.Get() || !GS || !Mode)
		{
			return false;
		}
		const double Now = World->GetTimeSeconds();
		if (FrameFrom == 0)
		{
			FrameFrom = GFrameCounter;
			RealFrom = FPlatformTime::Seconds();
			Test->AddInfo(FString::Printf(TEXT("MODE %s on %s"), *Mode->GetClass()->GetName(), *World->GetMapName()));
		}
		const double Dt = LastAt < 0.0 ? 0.0 : Now - LastAt;
		LastAt = Now;
		if (GS->Phase != LastPhase)
		{
			OnPhase(World, *GS, Now);
		}
		if (GS->Phase == EWowMatchPhase::Playing)
		{
			Look(World, *GS, Now, Dt);
		}
		if (Now - SaidAt >= 20.0)
		{
			SaidAt = Now;
			Say(World, *GS, Now);
		}
		if (Done >= Rounds)
		{
			return true;
		}
		if (Now > Longest)
		{
			Finish(World, *GS, Now, false);
			Test->AddError(FString::Printf(TEXT("The match did not end in %.0f s"), Longest));
			return true;
		}
		return false;
	}

private:
	struct FBody
	{
		FVector At = FVector::ZeroVector;
		FVector Anchor = FVector::ZeroVector;  // where it last got two metres from
		double AnchorAt = 0.0;
		double StillFor = 0.0;
		double LookAt = 0.0;
		bool bOpen = false;
		float Health = 100.f;
		bool bWasAlive = true;
	};

	static int32 TeamOf(const AWowCharacter* C)
	{
		const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
		return PS ? PS->Team : -1;
	}

	void OnPhase(UWorld* World, const AWowGameState& GS, double Now)
	{
		const EWowMatchPhase Was = LastPhase;
		LastPhase = GS.Phase;
		if (GS.Phase == EWowMatchPhase::Playing)
		{
			Began = Now;
			Contact = -1.0;
			Kills = 0;
			Captures = 0;
			ZoneOwner = -1;
			Returns = 0;
			SeenReturns = 0;
			NearReturns = 0;
			Nearest = 1e9;
			Alive = 0.0;
			OpenStill = 0.0;
			Still = 0.0;
			LongestStill = 0.0;
			Walked = 0.0;
			ZoneDeaths = 0;
			Bodies.Empty();
			Owners.Empty();
			// (Those standing there when play starts did not come back: they were there.)
			double Apart = 1e9;
			bool bSeen = false;
			TArray<AWowCharacter*> All;
			for (TActorIterator<AWowCharacter> It(World); It; ++It)
			{
				if (It->IsAlive() && It->GetController())
				{
					All.Add(*It);
					Bodies.Add(*It, Fresh(*It, Now));
				}
			}
			for (AWowCharacter* A : All)
			{
				for (AWowCharacter* B : All)
				{
					if (TeamOf(A) < TeamOf(B))
					{
						Apart = FMath::Min(Apart, FVector::Dist(A->GetActorLocation(), B->GetActorLocation()) / 100.0);
						bSeen = bSeen || ModeClearLine(World, A->EyeLocation(), B->EyeLocation());
					}
				}
			}
			Test->AddInfo(FString::Printf(TEXT("START round %d: %d soldiers, the sides %.0f m apart at the nearest%s"), GS.Round, All.Num(), Apart, bSeen ? TEXT(", IN SIGHT of each other") : TEXT(", out of sight")));
		}
		else if (Was == EWowMatchPhase::Playing)
		{
			Finish(World, GS, Now, true);
			++Done;
		}
	}

	static FBody Fresh(const AWowCharacter* C, double Now)
	{
		FBody B;
		B.At = B.Anchor = C->GetActorLocation();
		B.AnchorAt = Now;
		B.Health = C->GetVitals() ? C->GetVitals()->GetHealth() : 100.f;
		return B;
	}

	void Look(UWorld* World, const AWowGameState& GS, double Now, double Dt)
	{
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			AWowCharacter* C = *It;
			FBody* Known = Bodies.Find(C);
			if (!Known && C->IsAlive() && C->GetController())
			{
				Returned(World, C, Now);
				Known = &Bodies.Add(C, Fresh(C, Now));
			}
			if (!Known)
			{
				continue;
			}
			const float Health = C->GetVitals() ? C->GetVitals()->GetHealth() : 0.f;
			if (Contact < 0.0 && Health < Known->Health - 1.f && !Wow::Drop::InAir(C->DropPhase()))
			{
				Contact = Now - Began;
			}
			Known->Health = Health;
			if (Known->bWasAlive && !C->IsAlive())
			{
				Known->bWasAlive = false;
				++Kills;
			}
			if (!C->IsAlive() || Wow::Drop::InAir(C->DropPhase()))
			{
				continue;
			}
			const FVector At = C->GetActorLocation();
			const double Step = FVector::Dist2D(At, Known->At);
			Walked += Step < 500.0 ? Step : 0.0;
			Known->At = At;
			Alive += Dt;
			if (FVector::Dist2D(At, Known->Anchor) > 100.0)
			{
				Known->Anchor = At;
				Known->AnchorAt = Now;
			}
			const double For = Now - Known->AnchorAt;
			if (For > 2.0)
			{
				Still += Dt;
				LongestStill = FMath::Max(LongestStill, For);
				// (Somebody who stands half a minute: who, where and what he thinks he does.)
				if (For > 30.0 && FMath::Fmod(For, 30.0) < Dt)
				{
					const AWowBotController* B = Cast<AWowBotController>(C->GetController());
					const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
					FNavLocation On;
					const bool bOnMesh = Nav && Nav->ProjectPointToNavigation(At, On, FVector(40.0, 40.0, 150.0));
					UE_LOG(LogTemp, Display, TEXT("STANDS %s for %.0f s at %s: mode %d, way %d, stance %d, walks %d, on the mesh %d, knocked %d, objective %d, known %.0f m off, unseen %.0f s, finds his way out %d"), C->GetPlayerState() ? *C->GetPlayerState()->GetPlayerName() : TEXT("-"), For,
						*At.ToCompactString(), B && B->GetBrain() ? static_cast<int32>(B->GetBrain()->Mode) : -1, B ? static_cast<int32>(B->GetMoveStatus()) : -1, C->Stance(), C->GetVelocity().Size2D() > 5.0, bOnMesh, C->IsKnocked(),
						B && B->GetBrain() && B->GetBrain()->bObjective, B && B->GetBrain() ? (B->GetBrain()->LastKnown - WowConvert::ToRules(At)).Length() : -1.0, B && B->GetBrain() ? B->GetBrain()->UnseenFor() : -1.0, B && B->IsStray());
				}
				if (Now >= Known->LookAt)
				{
					Known->LookAt = Now + 0.5;
					Known->bOpen = InTheOpen(World, C);
				}
				OpenStill += Known->bOpen ? Dt : 0.0;
			}
			if (AWowBotController* Bot = Cast<AWowBotController>(C->GetController()))
			{
				StateFor[Bot->GetBrain() ? static_cast<int32>(Bot->GetBrain()->Mode) : 0] += Dt;
			}
		}
		// Places changing hands.
		Owners.SetNum(FMath::Max(GS.Flags.Num(), 1), EAllowShrinking::No);
		for (int32 I = 0; I < GS.Flags.Num(); ++I)
		{
			Captures += GS.Flags[I].Owner >= 0 && GS.Flags[I].Owner != Owners[I].Get(-1) ? 1 : 0;
			Owners[I] = GS.Flags[I].Owner;
		}
		if (GS.HardpointRadius > 0.f)
		{
			const int32 H = GS.HardpointHolder;
			// (The war's front is told by its flags.)
			Captures += GS.WarChapter == 0 && (H == 0 || H == 1) && H != ZoneOwner ? 1 : 0;
			ZoneOwner = H == 0 || H == 1 ? H : ZoneOwner;
		}
	}

	// Nothing to stand behind within a step and a half, on any side.
	static bool InTheOpen(const UWorld* World, const AWowCharacter* C)
	{
		const FVector From = C->GetActorLocation() - FVector(0.0, 0.0, C->GetSimpleCollisionHalfHeight() - 70.0);
		for (int32 K = 0; K < 12; ++K)
		{
			if (!ModeClearLine(World, From, From + FRotator(0.0, 30.0 * K, 0.0).Vector() * 190.0))
			{
				return false;
			}
		}
		return true;
	}

	void Returned(UWorld* World, const AWowCharacter* C, double Now)
	{
		++Returns;
		double D = 1e9;
		bool bSeen = false;
		FString By;
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			if (!It->IsAlive() || TeamOf(*It) == TeamOf(C) || !It->GetController())
			{
				continue;
			}
			const double Off = FVector::Dist(It->GetActorLocation(), C->GetActorLocation()) / 100.0;
			D = FMath::Min(D, Off);
			if (ModeClearLine(World, It->EyeLocation(), C->EyeLocation()) || ModeClearLine(World, It->EyeLocation(), C->GetActorLocation()))
			{
				bSeen = true;
				By += FString::Printf(TEXT(" %.0f m"), Off);
			}
		}
		Nearest = FMath::Min(Nearest, D);
		SeenReturns += bSeen ? 1 : 0;
		NearReturns += D < 25.0 ? 1 : 0;
		if (bSeen || D < 25.0)
		{
			Test->AddInfo(FString::Printf(TEXT("RETURN badly at %.0f s: %s, the nearest enemy %.0f m off, seen from%s"), Now - Began, *C->GetName(), D, bSeen ? *By : TEXT(" nowhere")));
		}
	}

	void Say(UWorld* World, const AWowGameState& GS, double Now) const
	{
		int32 Up[2] = {0, 0};
		FString Where;
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			const int32 T = TeamOf(*It);
			if (It->IsAlive() && It->GetController() && (T == 0 || T == 1))
			{
				++Up[T];
				const AWowBotController* Bot = Cast<AWowBotController>(It->GetController());
				Where += FString::Printf(TEXT(" %d:%.0f,%.0f%s"), T, It->GetActorLocation().Y / 100.0, -It->GetActorLocation().X / 100.0,
					Bot && Bot->GetBrain() ? *FString(Wow::Ai::StateName(Bot->GetBrain()->Mode)).Left(1) : TEXT(""));
			}
		}
		FString Places;
		for (const FWowFlagState& F : GS.Flags)
		{
			Places += FString::Printf(TEXT(" [%d %.1f]"), F.Owner, F.Progress);
		}
		if (GS.HardpointRadius > 0.f)
		{
			Places += FString::Printf(TEXT(" {held by %d, %.0f s}"), GS.HardpointHolder, GS.HardpointClock);
		}
		if (GS.ZoneRadius > 0.f)
		{
			Places += FString::Printf(TEXT(" (circle %.0f m, state %d, %.0f s)"), GS.ZoneRadius / 100.f, GS.ZoneState, GS.ZoneClock);
		}
		UE_LOG(LogTemp, Display, TEXT("AT %.0f phase %d clock %.0f score %d:%d up %d:%d kills %d%s |%s"), Now - Began, static_cast<int32>(GS.Phase), GS.Clock,
			GS.ScoreTeam0, GS.ScoreTeam1, Up[0], Up[1], Kills, *Places, *Where);
	}

	void Finish(UWorld* World, const AWowGameState& GS, double Now, bool bEnded)
	{
		const double For = Now - Began;
		const double Fps = static_cast<double>(GFrameCounter - FrameFrom) / FMath::Max(FPlatformTime::Seconds() - RealFrom, 0.01);
		Test->AddInfo(FString::Printf(TEXT("RESULT %s %s round %d: %s, winner %d, %d:%d, length %.0f s, kills %d, first contact %.0f s, captures %d, returns %d (seen %d, within 25 m %d, nearest %.0f m), still in the open %.1f%% of the time, still %.1f%%, longest still %.0f s, walked %.0f m each a minute, %.0f frames a second"),
			*UWorld::RemovePIEPrefix(World->GetMapName()), *World->GetAuthGameMode()->GetClass()->GetName(), GS.Round, bEnded ? TEXT("ended") : TEXT("NOT ended"), GS.Winner,
			GS.ScoreTeam0, GS.ScoreTeam1, For, Kills, Contact, Captures, Returns, SeenReturns, NearReturns, Nearest > 1e8 ? -1.0 : Nearest,
			100.0 * OpenStill / FMath::Max(Alive, 1.0), 100.0 * Still / FMath::Max(Alive, 1.0), LongestStill, Walked / 100.0 / FMath::Max(Alive / 60.0, 0.01), Fps));
		FString States;
		for (int32 S = 0; S < 5; ++S)
		{
			States += FString::Printf(TEXT(" %s %.0f%%"), UTF8_TO_TCHAR(Wow::Ai::StateName(static_cast<Wow::Ai::State>(S))), 100.0 * StateFor[S] / FMath::Max(Alive, 1.0));
			StateFor[S] = 0.0;
		}
		Test->AddInfo(TEXT("BOTS spent their time:") + States);
		Test->TestTrue(TEXT("Nobody came back within sight of an enemy"), SeenReturns == 0);
		Test->TestTrue(TEXT("Nobody came back within 25 m of an enemy"), NearReturns == 0);
		Test->TestTrue(TEXT("The sides fought"), Kills > 0);
	}

	FAutomationTestBase* Test = nullptr;
	double Longest = 1500.0;
	int32 Rounds = 1;
	int32 Done = 0;
	bool bReopened = false;
	TWeakObjectPtr<UWorld> Before;
	EWowMatchPhase LastPhase = EWowMatchPhase::Warmup;
	double LastAt = -1.0;
	double Began = 0.0;
	double Contact = -1.0;
	double SaidAt = -100.0;
	uint64 FrameFrom = 0;
	double RealFrom = 0.0;
	int32 Kills = 0;
	int32 ZoneDeaths = 0;
	int32 Captures = 0;
	int32 ZoneOwner = -1;
	int32 Returns = 0;
	int32 SeenReturns = 0;
	int32 NearReturns = 0;
	double Nearest = 1e9;
	double Alive = 0.0;
	double Still = 0.0;
	double OpenStill = 0.0;
	double LongestStill = 0.0;
	double Walked = 0.0;
	double StateFor[5] = {0.0, 0.0, 0.0, 0.0, 0.0};
	TMap<TWeakObjectPtr<AWowCharacter>, FBody> Bodies;
	TArray<TOptional<int32>> Owners;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowModeTest, "WorldOfWarriors.Modes.Match",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::ServerContext | EAutomationTestFlags::EngineFilter)
bool FWowModeTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowModeCommand(this));
	return true;
}

#endif
