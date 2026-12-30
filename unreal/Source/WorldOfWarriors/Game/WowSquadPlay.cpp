// How a game mode's sides fight as squads (AWowGameMode): they stand ready behind cover at their own end,
// move out together, go where the mode sends each pair, and come back together from behind their own men,
// never where an enemy is near or sees them. The rules are Wow::Squad and Wow::Returns.
#include "Game/WowGameMode.h"

#include "AI/WowBotController.h"
#include "AI/WowCoverMap.h"
#include "AI/WowSquads.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerStart.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowDrop.h"
#include "WorldOfWarriors.h"
#include "World/WowPlayArea.h"
#include "World/WowStrongpoint.h"

namespace
{
	constexpr double StartRoom = 190.0;     // cm between two of a squad standing ready
	constexpr double StartReach = 1500.0;   // and how far from the start's middle they may stand
	constexpr double ReturnFar = 16000.0;   // cm from the fight nobody comes back further off, given a choice
	constexpr double HoldQuiet = 22.0;      // seconds a quiet place is held in a team match before going on
	constexpr double HuntFresh = 16.0;      // seconds a sighting is worth going after

	bool OpenBetween(const UWorld* World, const FVector& A, const FVector& B)
	{
		const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowReturn), false);
		return !World->LineTraceTestByObjectType(A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
	}

	// Whether one whose eye is at `Eye` could see a man standing at `Foot`, or would after a step aside.
	bool Sees(const UWorld* World, const FVector& Eye, const FVector& Foot)
	{
		const FVector Side = FVector::CrossProduct((Foot - Eye).GetSafeNormal2D(), FVector::UpVector) * 110.0;
		for (const FVector& From : {Eye, Eye + Side, Eye - Side})
		{
			for (const double Height : {170.0, 90.0})
			{
				if (OpenBetween(World, From, Foot + FVector(0.0, 0.0, Height)))
				{
					return true;
				}
			}
		}
		return false;
	}
}

FVector AWowGameMode::HomeOf(int32 Side) const
{
	const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
	if (Side < 0 || Side > 1)
	{
		return Place ? Place->Landmark : FVector::ZeroVector;
	}
	// The start nearest the middle of the side's own (the middle itself may be inside a house).
	const FName Tag(*FString::Printf(TEXT("Team%d"), Side));
	FVector Sum = FVector::ZeroVector;
	TArray<FVector> Mine;
	for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
	{
		if (It->PlayerStartTag == Tag)
		{
			Mine.Add(It->GetActorLocation());
			Sum += Mine.Last();
		}
	}
	if (Mine.IsEmpty())
	{
		const TActorIterator<APlayerStart> Any(GetWorld());
		return Any ? Any->GetActorLocation() : (Place ? Place->Landmark : FVector::ZeroVector);
	}
	const FVector Middle = Sum / Mine.Num();
	Mine.Sort([&](const FVector& A, const FVector& B) { return FVector::DistSquared2D(A, Middle) < FVector::DistSquared2D(B, Middle); });
	return Mine[0];
}

FTransform AWowGameMode::Stand(const FVector& Foot, const FVector& Facing) const
{
	const APawn* Body = DefaultPawnClass ? DefaultPawnClass->GetDefaultObject<APawn>() : nullptr;
	const double Half = Body ? Body->GetSimpleCollisionHalfHeight() : 90.0;
	return FTransform(FRotator(0.0, (Facing - Foot).GetSafeNormal2D().Rotation().Yaw, 0.0), Foot + FVector(0.0, 0.0, Half + 3.0));
}

bool AWowGameMode::HasRoom(const FTransform& At) const
{
	const APawn* Body = DefaultPawnClass ? DefaultPawnClass->GetDefaultObject<APawn>() : nullptr;
	FVector Where = At.GetLocation();
	return !Body || GetWorld()->FindTeleportSpot(Body, Where, At.Rotator());
}

void AWowGameMode::MakeStarts(int32 Side)
{
	TArray<FTransform>& Out = Starts.FindOrAdd(Side);
	Out.Reset();
	const FVector Home = HomeOf(Side);
	const FVector Foe = HomeOf(1 - Side);
	const FVector Towards = FightAt(Side);
	const int32 Need = FMath::Max(Match->Count(Side), Match->Rules.TeamSize) + 2;
	TArray<FVector> Used;
	const AWowCoverMap* Cover = AWowCoverMap::In(GetWorld());
	// Behind something towards the enemy's end, and out of sight of where he stands ready.
	const FVector FoeEye = Foe + FVector(0.0, 0.0, 70.0);
	TArray<int32> Near;
	if (Cover)
	{
		Cover->Near(Home, StartReach, Near);
	}
	const Wow::Vec3 Threat = WowConvert::ToRules(Foe);
	TArray<TPair<double, int32>> Ranked;
	for (const int32 I : Near)
	{
		const Wow::Squad::Spot S = Cover->SpotOf(I);
		if (FMath::Abs(Cover->At[I].Z - Home.Z) > 300.0)
		{
			continue;
		}
		Ranked.Emplace(Wow::Squad::Worth(S, Wow::Squad::Sector(S.At, Threat)) * 350.0 - FVector::Dist2D(Cover->At[I], Home), I);
	}
	Ranked.Sort([](const TPair<double, int32>& A, const TPair<double, int32>& B) { return A.Key > B.Key; });
	for (const TPair<double, int32>& R : Ranked)
	{
		const FVector& P = Cover->At[R.Value];
		if (Out.Num() >= Need)
		{
			break;
		}
		if (Used.ContainsByPredicate([&](const FVector& U) { return FVector::DistSquared2D(U, P) < FMath::Square(StartRoom); }) || Sees(GetWorld(), FoeEye, P)
			|| !HasRoom(Stand(P, Towards)))
		{
			continue;
		}
		Used.Add(P);
		Out.Add(Stand(P, Towards));
	}
	// (Not enough to stand behind: the level's own starts.)
	const FName Tag(*FString::Printf(TEXT("Team%d"), Side));
	for (TActorIterator<APlayerStart> It(GetWorld()); It && Out.Num() < Need; ++It)
	{
		const FVector P = It->GetActorLocation();
		if (It->PlayerStartTag == Tag && !Used.ContainsByPredicate([&](const FVector& U) { return FVector::DistSquared2D(U, P) < FMath::Square(120.0); }))
		{
			Used.Add(P);
			Out.Add(FTransform(FRotator(0.0, (Towards - P).Rotation().Yaw, 0.0), P));
		}
	}
}

bool AWowGameMode::FindReturn(int32 Side, const TArray<FVector>& Beside, FVector& Out) const
{
	const UWorld* World = GetWorld();
	const AWowCoverMap* Cover = AWowCoverMap::In(GetWorld());
	TArray<FVector> Eyes;
	TArray<FVector> Enemies;
	TArray<FVector> Mates;
	TArray<FVector> Bodies;
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		if (!It->IsAlive() || !PS)
		{
			continue;
		}
		Bodies.Add(It->GetActorLocation());
		if (PS->Team == Side)
		{
			Mates.Add(It->GetActorLocation());
		}
		else
		{
			Enemies.Add(It->GetActorLocation());
			Eyes.Add(It->EyeLocation());
		}
	}
	const auto ToEnemy = [&](const FVector& P) {
		double D = 1e12;
		for (const FVector& E : Enemies)
		{
			D = FMath::Min(D, FVector::DistSquared2D(E, P));
		}
		return FMath::Sqrt(D);
	};
	double Front = 1e11;
	for (const FVector& M : Mates)
	{
		Front = FMath::Min(Front, ToEnemy(M));
	}
	const FVector Fight = FightAt(Side);
	// Where he could come back: a side's own starts, and beside cover anywhere within reach of the fight.
	struct FChoice
	{
		FVector At;
		double Worth;
	};
	TArray<FChoice> Choices;
	const auto Weigh = [&](const FVector& Foot, bool bCovered) {
		for (const FVector& B : Beside)
		{
			if (FVector::DistSquared2D(B, Foot) < FMath::Square(Wow::Returns::Room * 100.0))
			{
				return;
			}
		}
		if (Beside.Num() > 0 && FVector::DistSquared2D(Beside[0], Foot) > FMath::Square(Wow::Returns::Reach * 100.0))
		{
			return;
		}
		if (Bodies.ContainsByPredicate([&](const FVector& B) { return FVector::DistSquared2D(B, Foot) < FMath::Square(130.0); }))
		{
			return;
		}
		Wow::Returns::Place P;
		P.Enemy = ToEnemy(Foot) / 100.0;
		P.Front = Front / 100.0;
		P.Way = FVector::Dist2D(Foot, Fight) / 100.0;
		P.bCovered = bCovered;
		if (Wow::Returns::Fits(P))
		{
			Choices.Add({Foot, Wow::Returns::Worth(P)});
		}
	};
	const FName Tag(*FString::Printf(TEXT("Team%d"), Side));
	for (TActorIterator<APlayerStart> It(World); It; ++It)
	{
		if (Side > 1 || It->PlayerStartTag == NAME_None || It->PlayerStartTag == Tag)
		{
			FHitResult Floor;
			const FVector P = It->GetActorLocation();
			const bool bFloor = World->LineTraceSingleByObjectType(Floor, P, P - FVector(0.0, 0.0, 400.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects));
			Weigh(bFloor ? FVector(Floor.ImpactPoint) : P - FVector(0.0, 0.0, 88.0), false);
		}
	}
	if (Cover && Cover->At.Num() > 0)
	{
		if (Beside.Num() > 0)
		{
			TArray<int32> Near;
			Cover->Near(Beside[0], Wow::Returns::Reach * 100.0, Near);
			for (const int32 I : Near)
			{
				Weigh(Cover->At[I], true);
			}
		}
		else
		{
			for (int32 K = 0; K < 160; ++K)
			{
				const int32 I = FMath::RandHelper(Cover->At.Num());
				if (FVector::DistSquared2D(Cover->At[I], Fight) < FMath::Square(ReturnFar))
				{
					Weigh(Cover->At[I], true);
				}
			}
		}
	}
	Choices.Sort([](const FChoice& A, const FChoice& B) { return A.Worth > B.Worth; });
	for (int32 I = 0; I < FMath::Min(Choices.Num(), 24); ++I)
	{
		const FVector& Foot = Choices[I].At;
		if (!Eyes.ContainsByPredicate([&](const FVector& E) { return Sees(World, E, Foot); }) && HasRoom(Stand(Foot, Fight)))
		{
			Out = Foot;
			return true;
		}
	}
	return false;
}

bool AWowGameMode::PlaceFor(AController* C, FTransform& Out)
{
	const AWowPlayerState* PS = StateOf(C);
	if (!Match || !PS || PS->Team < 0)
	{
		return false;
	}
	if (Given.RemoveAndCopyValue(C, Out))
	{
		return true;
	}
	if (Match->CurrentPhase == Wow::TeamMatch::Phase::Warmup && Match->TeamCount == Wow::TeamMatch::Teams)
	{
		if (!Starts.Contains(PS->Team))
		{
			MakeStarts(PS->Team);
		}
		for (const FTransform& T : Starts[PS->Team])
		{
			bool bFree = true;
			for (TActorIterator<AWowCharacter> It(GetWorld()); It && bFree; ++It)
			{
				bFree = !It->IsAlive() || FVector::DistSquared2D(It->GetActorLocation(), T.GetLocation()) > FMath::Square(100.0);
			}
			if (bFree && HasRoom(T))
			{
				Out = T;
				return true;
			}
		}
		return false;
	}
	FVector Foot;
	if (FindReturn(PS->Team, {}, Foot))
	{
		Out = Stand(Foot, FightAt(PS->Team));
		return true;
	}
	return false;
}

void AWowGameMode::RestartPlayer(AController* NewPlayer)
{
	FTransform At;
	if (bSquadPlay && NewPlayer && !NewPlayer->IsPendingKillPending() && PlaceFor(NewPlayer, At))
	{
		RestartPlayerAtTransform(NewPlayer, At);
		return;
	}
	Super::RestartPlayer(NewPlayer);
}

void AWowGameMode::FailedToRestartPlayer(AController* NewPlayer)
{
	Super::FailedToRestartPlayer(NewPlayer);
	const AWowPlayerState* PS = StateOf(NewPlayer);
	UE_LOG(LogWow, Warning, TEXT("No room for %s to stand: again in a moment"), PS ? *PS->GetPlayerName() : TEXT("somebody"));
	FTimerHandle Handle;
	TWeakObjectPtr<AController> Weak = NewPlayer;
	GetWorldTimerManager().SetTimer(Handle, FTimerDelegate::CreateWeakLambda(this, [this, Weak]() {
		AController* C = Weak.Get();
		if (C && !C->IsPendingKillPending() && !C->GetPawn())
		{
			RestartPlayer(C);
		}
	}), 0.25f, false);
}

void AWowGameMode::FinishRestartPlayer(AController* NewPlayer, const FRotator& StartRotation)
{
	FRotator Looks = StartRotation;
	if (const APawn* P = NewPlayer ? NewPlayer->GetPawn() : nullptr)
	{
		constexpr double Blocked = 900.0, Seen = 4000.0;
		const FVector Eye = P->GetActorLocation() + FVector(0.0, 0.0, 70.0);
		FCollisionQueryParams Not(SCENE_QUERY_STAT(WowFirstLook), false, P);
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			Not.AddIgnoredActor(*It);
		}
		const auto Open = [&](double Yaw) {
			// (A narrow look between two things is no street: the nearest of three counts.)
			double Far = Seen;
			for (const double Off : {-7.0, 0.0, 7.0})
			{
				FHitResult Hit;
				if (GetWorld()->LineTraceSingleByChannel(Hit, Eye, Eye + FRotator(0.0, Yaw + Off, 0.0).Vector() * Seen, ECC_Visibility, Not))
				{
					Far = FMath::Min<double>(Far, Hit.Distance);
				}
			}
			return Far;
		};
		if (Open(StartRotation.Yaw) < Blocked)
		{
			double Best = 0.0;
			for (double Turn = -180.0; Turn < 180.0; Turn += 15.0)
			{
				// The open way nearest to where he was to look: behind him is worth half.
				const double Worth = Open(StartRotation.Yaw + Turn) * (0.75 + 0.25 * FMath::Cos(FMath::DegreesToRadians(Turn)));
				if (Worth > Best)
				{
					Best = Worth;
					Looks = FRotator(0.0, FRotator::NormalizeAxis(StartRotation.Yaw + Turn), 0.0);
				}
			}
		}
	}
	Super::FinishRestartPlayer(NewPlayer, Looks);
	if (APawn* P = NewPlayer ? NewPlayer->GetPawn() : nullptr; P && !Looks.Equals(StartRotation, 1.0))
	{
		P->SetActorRotation(FRotator(0.0, Looks.Yaw, 0.0));
	}
}

void AWowGameMode::BringBack(float DeltaSeconds)
{
	if (!Match || Match->CurrentPhase != Wow::TeamMatch::Phase::Playing)
	{
		return;
	}
	Fallen.Step(DeltaSeconds);
	const double Now = GetWorld()->GetTimeSeconds();
	for (int32 Side = 0; Side < Match->TeamCount; ++Side)
	{
		const std::vector<int> Due = Fallen.Due(Side);
		TArray<FVector> Beside;
		for (const int32 Id : Due)
		{
			const TWeakObjectPtr<AController>* Found = ById.Find(Id);
			AController* C = Found ? Found->Get() : nullptr;
			const AWowCharacter* Body = C ? Cast<AWowCharacter>(C->GetPawn()) : nullptr;
			if (!C || (Body && Body->IsAlive()))
			{
				Fallen.Forget(Id);
				continue;
			}
			FVector Foot;
			if (!FindReturn(Side, Beside, Foot))
			{
				// (No good place now: the next tick looks again. The rest of the group goes with him.)
				break;
			}
			Beside.Add(Foot);
			Fallen.Forget(Id);
			Given.Add(C, Stand(Foot, FightAt(Side)));
			ReadyAt.Add(C, Now + Wow::Returns::Ready);
			Respawn(C);
		}
	}
}

double AWowGameMode::WaitFor(const AController* Victim) const
{
	const AWowPlayerState* PS = Victim ? Victim->GetPlayerState<AWowPlayerState>() : nullptr;
	return Match ? Match->RespawnWait(PS ? PS->Team : -1) : RespawnTime;
}

FVector AWowGameMode::FightAt(int32 Side) const
{
	// Where a side's men are, or the landmark.
	FVector Sum = FVector::ZeroVector;
	int32 N = 0;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		if (PS && PS->Team == Side && It->IsAlive() && Match && Match->CurrentPhase == Wow::TeamMatch::Phase::Playing)
		{
			Sum += It->GetActorLocation();
			++N;
		}
	}
	const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
	return N > 0 ? Sum / N : (Place ? Place->Landmark : (HomeOf(0) + HomeOf(1)) * 0.5);
}

Wow::Squad::Goal AWowGameMode::GoalAt(const AWowStrongpoint& Place, int32 Number, bool bTake) const
{
	Wow::Squad::Goal G;
	G.At = WowConvert::ToRules(Place.GetActorLocation());
	G.Radius = Place.Radius / 100.0;
	G.Place = Number;
	G.bTake = bTake;
	for (const FVector& W : Place.Ways)
	{
		G.Ways.push_back(WowConvert::ToRules(W));
	}
	return G;
}

void AWowGameMode::Standing(const FVector& At, double Radius, int32 (&Count)[2], TArray<int32>& Who) const
{
	Count[0] = Count[1] = 0;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		// (On the same ground: not on the roof over it, nor under the bridge.)
		if (It->IsAlive() && PS && PS->Team >= 0 && PS->Team < 2 && FVector::DistSquared2D(It->GetActorLocation(), At) <= FMath::Square(Radius)
			&& FMath::Abs(It->GetActorLocation().Z - At.Z) < 400.0)
		{
			++Count[PS->Team];
			Who.Add(PS->MatchId);
		}
	}
}

void AWowGameMode::PairGoals(int32 Side, int32 Pairs, std::vector<Wow::Squad::Goal>& Out)
{
	const TArray<AWowStrongpoint*> Places = AWowStrongpoint::Of(GetWorld(), AWowStrongpoint::EFor::Zones, {{0.5, 0.0}, {0.42, -40.0}, {0.58, 40.0}, {0.35, 30.0}, {0.65, -30.0}});
	UWowSquads* Squads = GetWorld()->GetSubsystem<UWowSquads>();
	if (Places.IsEmpty() || !Squads)
	{
		return;
	}
	const Wow::Squad::Leader& Leader = Squads->LeaderOf(Side);
	const double Now = GetWorld()->GetTimeSeconds();
	const std::vector<Wow::Squad::Man> Men = Squads->MenOf(Side);
	for (int32 P = 0; P < Pairs; ++P)
	{
		FHunt& H = Hunts.FindOrAdd(Side * 64 + P);
		FVector At = FVector::ZeroVector;
		int32 N = 0;
		bool bFights = false;
		for (const Wow::Squad::Man& M : Men)
		{
			if (Wow::Squad::Leader::PairOf(M.Id, Men) == P)
			{
				At += WowConvert::ToUnreal(M.At);
				++N;
				bFights = bFights || M.bBusy;
			}
		}
		At = N > 0 ? At / N : HomeOf(Side);
		// Somebody of the side has met the enemy: those who have not go there.
		if (Leader.Knows(HuntFresh) && !bFights && FVector::Dist2D(WowConvert::ToUnreal(Leader.Enemy()), At) < 11000.0)
		{
			Wow::Squad::Goal G;
			G.At = Leader.Enemy();
			G.Radius = 12.0;
			G.bTake = false;
			// (The same piece of ground for a moment: not a new way for every step he takes.)
			G.At.X = FMath::RoundToDouble(G.At.X / 8.0) * 8.0;
			G.At.Z = FMath::RoundToDouble(G.At.Z / 8.0) * 8.0;
			H.Since = Now;
			Out.push_back(G);
			continue;
		}
		if (!Places.IsValidIndex(H.Place))
		{
			// The first pair to the one in the middle, the others to those beside it.
			H.Place = Side > 1 ? FMath::RandHelper(Places.Num()) : P % Places.Num();
			H.Since = Now;
		}
		const bool bThere = FVector::Dist2D(At, Places[H.Place]->GetActorLocation()) < Places[H.Place]->Radius + 700.0;
		H.Since = bThere ? H.Since : Now;
		if (bThere && Now - H.Since > HoldQuiet)
		{
			// Nobody comes: on, towards the other side's end more often than not.
			const FVector Foe = Side > 1 ? Places[FMath::RandHelper(Places.Num())]->GetActorLocation() : HomeOf(1 - Side);
			int32 Best = H.Place;
			double BestCost = 1e18;
			for (int32 I = 0; I < Places.Num(); ++I)
			{
				const double Cost = FVector::Dist2D(Places[I]->GetActorLocation(), At) * 0.5 + FVector::Dist2D(Places[I]->GetActorLocation(), Foe) * FMath::FRandRange(0.3, 1.3);
				if (I != H.Place && Cost < BestCost)
				{
					BestCost = Cost;
					Best = I;
				}
			}
			H.Place = Best;
			H.Since = Now;
		}
		Out.push_back(GoalAt(*Places[H.Place], H.Place, false));
	}
}

void AWowGameMode::TickSquads(float DeltaSeconds)
{
	UWowSquads* Squads = GetWorld()->GetSubsystem<UWowSquads>();
	if (!Squads || !Match || Match->CurrentPhase != Wow::TeamMatch::Phase::Playing)
	{
		return;
	}
	const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
	for (int32 Side = 0; Side < Match->TeamCount; ++Side)
	{
		const int32 Men = static_cast<int32>(Squads->MenOf(Side).size());
		if (Men == 0)
		{
			continue;
		}
		std::vector<Wow::Squad::Goal> Goals;
		PairGoals(Side, (Men + 1) / 2, Goals);
		const FVector Front = Side < 2 ? HomeOf(1 - Side) : (Place ? Place->Landmark : FVector::ZeroVector);
		Squads->Step(DeltaSeconds, Side, Goals, Front);
		for (const Wow::Squad::Call& C : Squads->LeaderOf(Side).TakeCalls())
		{
			const TWeakObjectPtr<AController>* By = ById.Find(C.Man);
			Radio(Side, FName(UTF8_TO_TCHAR(Wow::Squad::SayKey(C.What))), C.Place, WowConvert::ToUnreal(C.At), By ? By->Get() : nullptr, C.What == Wow::Squad::Say::FallBack ? 1 - Side : -1);
		}
	}
}

bool AWowGameMode::BotGoal(const AController* Bot, FVector& Out) const
{
	const UWowSquads* Squads = bSquadPlay ? GetWorld()->GetSubsystem<UWowSquads>() : nullptr;
	const Wow::Squad::Order* O = Squads ? Squads->OrderFor(Cast<AWowBotController>(Bot)) : nullptr;
	if (!O)
	{
		return false;
	}
	Out = WowConvert::ToUnreal(O->To);
	return true;
}

bool AWowGameMode::StandsBy(const AController* Bot, FVector& LookAt) const
{
	if (!bSquadPlay || !Match || Match->CurrentPhase == Wow::TeamMatch::Phase::Playing)
	{
		return false;
	}
	const AWowPlayerState* PS = Bot ? Bot->GetPlayerState<AWowPlayerState>() : nullptr;
	LookAt = PS && PS->Team >= 0 && PS->Team < 2 ? HomeOf(1 - PS->Team) : HomeOf(-1);
	return true;
}

void AWowGameMode::Radio(int32 Side, FName Key, int32 Place, const FVector& At, AController* By, int32 GoodFor)
{
	FWowRadioCall Call;
	Call.Key = Key;
	Call.Place = Place;
	Call.At = At;
	Call.By = By ? By->PlayerState : nullptr;
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
	{
		AWowPlayerController* PC = Cast<AWowPlayerController>(It->Get());
		const AWowPlayerState* PS = StateOf(PC);
		if (!PC || !PS || (Side >= 0 && PS->Team != Side))
		{
			continue;
		}
		Call.Tone = GoodFor < 0 ? 0 : (PS->Team == GoodFor ? 1 : 2);
		PC->ClientSquadRadio(Call);
	}
	UE_LOG(LogWow, Verbose, TEXT("Radio %d: %s %d"), Side, *Key.ToString(), Place);
}
