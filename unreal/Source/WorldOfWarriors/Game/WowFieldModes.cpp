#include "Game/WowFieldModes.h"

#include "AI/WowSquads.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Kismet/GameplayStatics.h"
#include "World/WowPlayArea.h"
#include "World/WowStrongpoint.h"

#include <array>

namespace
{
	// The last stretch of a match won by holding: from two thirds of the score on.
	constexpr double Stretch = 0.66;
	// Bots leave for the next hardpoint this long before it moves: the second pair at the warning, the
	// first so late.
	constexpr double LeaveLast = 5.0;

	void ByHolding(Wow::TeamMatch& M)
	{
		// Places earn the points; kills only add to the players' own scores.
		M.bKillsScore = false;
		M.bDoubleLast = false;
		M.StretchFrom = Stretch;
	}
}

// ---- Domination ----------------------------------------------------------------------------

AWowDominationGameMode::AWowDominationGameMode()
{
	ScoreLimit = 150;
	TimeLimit = 600.f;
	ModeKey = FName(TEXT("mode.dom"));
	OrderKey = FName(TEXT("brief.dom"));
}

void AWowDominationGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);
	ByHolding(*Match);
}

void AWowDominationGameMode::Gather()
{
	if (Places.Num() > 0)
	{
		return;
	}
	Places.Reset();
	Places.Append(AWowStrongpoint::Of(GetWorld(), AWowStrongpoint::EFor::Flags, {{0.2, 0.0}, {0.5, 0.0}, {0.8, 0.0}}));
	Flags = MakeUnique<Wow::Domination>();
	Flags->Flags.clear();
	for (const AWowStrongpoint* P : Places)
	{
		Flags->Flags.push_back({WowConvert::GroundToRules(P->GetActorLocation()), -1, 0.0});
	}
	At.assign(Flags->Flags.size(), {0, 0});
}

void AWowDominationGameMode::OnPlayStarted()
{
	Places.Reset();
	GoesFor.Reset();
	Gather();
}

void AWowDominationGameMode::TickPlay(float DeltaSeconds)
{
	Gather();
	const size_t N = Flags->Flags.size();
	TArray<TArray<int32>> Who;
	Who.SetNum(static_cast<int32>(N));
	std::vector<int> Before;
	for (size_t I = 0; I < N; ++I)
	{
		int32 Count[2];
		Standing(Places[static_cast<int32>(I)]->GetActorLocation(), Wow::Domination::Radius * 100.0, Count, Who[static_cast<int32>(I)]);
		At[I] = {Count[0], Count[1]};
		Before.push_back(Flags->Flags[I].Owner);
	}
	const std::array<int, 2> Earned = Flags->Tick(DeltaSeconds, At, Match->InStretch() ? Wow::Domination::Middle : -1);
	for (size_t I = 0; I < N; ++I)
	{
		const int Owner = Flags->Flags[I].Owner;
		if (Owner == Before[I])
		{
			continue;
		}
		const FVector Where = Places[static_cast<int32>(I)]->GetActorLocation();
		if (Owner < 0)
		{
			Radio(-1, FName(TEXT("radio.place_lost")), static_cast<int32>(I), Where, nullptr, 1 - Before[I]);
			continue;
		}
		Radio(-1, FName(TEXT("radio.place_taken")), static_cast<int32>(I), Where, nullptr, Owner);
		// A capture: points to each of the side standing at it.
		for (const int32 Id : Who[static_cast<int32>(I)])
		{
			if (Match->TeamFor(Id) == Owner)
			{
				Match->AddScore(Id, Wow::TeamMatch::CapturePoints);
			}
		}
	}
	Match->AddPoints(Flags->Closing(Earned, Match->Scores, Match->Limit()));
	ChooseLeft -= DeltaSeconds;
}

void AWowDominationGameMode::PairGoals(int32 Side, int32 Pairs, std::vector<Wow::Squad::Goal>& Out)
{
	Gather();
	const size_t N = Flags->Flags.size();
	if (N == 0)
	{
		return;
	}
	const std::vector<Wow::Squad::Man> Men = GetWorld()->GetSubsystem<UWowSquads>()->MenOf(Side);
	// Who is on his way where: the pairs, two each, and the people standing at one (the bots take the others).
	std::vector<std::array<int, 2>> Going(N, {0, 0});
	const size_t S = static_cast<size_t>(Side);
	for (size_t I = 0; I < N; ++I)
	{
		int Bots = 0;
		for (const Wow::Squad::Man& M : Men)
		{
			Bots += (Wow::Vec2{M.At.X, M.At.Z} - Flags->Flags[I].Position).Length() < Wow::Domination::Radius ? 1 : 0;
		}
		Going[I][S] = FMath::Max(0, At[I][S] - Bots);
	}
	for (int32 P = 0; P < Pairs; ++P)
	{
		const int32* Had = GoesFor.Find(Side * 64 + P);
		if (Had)
		{
			Going[static_cast<size_t>(*Had)][S] += 2;
		}
	}
	for (int32 P = 0; P < Pairs; ++P)
	{
		int32 To = GoesFor.Contains(Side * 64 + P) ? GoesFor[Side * 64 + P] : -1;
		if (ChooseLeft <= 0.0 || To < 0)
		{
			Wow::Vec3 Sum;
			int Count = 0;
			for (const Wow::Squad::Man& M : Men)
			{
				if (Wow::Squad::Leader::PairOf(M.Id, Men) == P)
				{
					Sum += M.At;
					++Count;
				}
			}
			const Wow::Vec2 Here = Count > 0 ? Wow::Vec2{Sum.X / Count, Sum.Z / Count} : WowConvert::GroundToRules(HomeOf(Side));
			if (To >= 0)
			{
				Going[static_cast<size_t>(To)][S] -= 2;
			}
			To = Wow::Objective::ChooseFlag(*Flags, Side, Here, Going, At, To, Match->InStretch());
			GoesFor.Add(Side * 64 + P, To);
			Going[static_cast<size_t>(To)][S] += 2;
		}
		Wow::Squad::Goal G = GoalAt(*Places[To], To);
		G.Radius = Wow::Domination::Radius;
		Out.push_back(G);
	}
	if (Side == 1 && ChooseLeft <= 0.0)
	{
		ChooseLeft = 0.5;
	}
}

FVector AWowDominationGameMode::FightAt(int32 Side) const
{
	// The nearest place to its own end that is not (or no longer quite) its own: that is where it is needed.
	const FVector Home = HomeOf(Side);
	FVector Best = AWowPlayArea::In(GetWorld()) ? AWowPlayArea::In(GetWorld())->Landmark : FVector::ZeroVector;
	double Nearest = 1e18;
	for (int32 I = 0; Flags && I < Places.Num(); ++I)
	{
		const Wow::Domination::Flag& F = Flags->Flags[static_cast<size_t>(I)];
		const bool bQuiet = F.Owner == Side && F.Progress * (Side == 0 ? -1.0 : 1.0) > 0.99;
		const double D = FVector::Dist2D(Places[I]->GetActorLocation(), Home) + (bQuiet ? 1e6 : 0.0);
		if (D < Nearest)
		{
			Nearest = D;
			Best = Places[I]->GetActorLocation();
		}
	}
	return Best;
}

void AWowDominationGameMode::SyncModeState()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS || !GetWorld()->HasBegunPlay())
	{
		return;
	}
	Gather();
	GS->Flags.SetNum(Places.Num());
	for (int32 I = 0; I < Places.Num(); ++I)
	{
		const Wow::Domination::Flag& F = Flags->Flags[static_cast<size_t>(I)];
		GS->Flags[I].Position = Places[I]->GetActorLocation();
		GS->Flags[I].Owner = F.Owner;
		GS->Flags[I].Progress = static_cast<float>(F.Progress);
		GS->Flags[I].NameAr = Places[I]->NameAr;
		GS->Flags[I].NameEn = Places[I]->NameEn;
	}
}

// ---- Hardpoint -----------------------------------------------------------------------------

AWowHardpointGameMode::AWowHardpointGameMode()
{
	ScoreLimit = 150;
	TimeLimit = 600.f;
	ModeKey = FName(TEXT("mode.hp"));
	OrderKey = FName(TEXT("brief.hp"));
}

void AWowHardpointGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);
	ByHolding(*Match);
}

void AWowHardpointGameMode::Gather()
{
	if (Zone)
	{
		return;
	}
	Places.Reset();
	Places.Append(AWowStrongpoint::Of(GetWorld(), AWowStrongpoint::EFor::Zones, {{0.5, 0.0}, {0.42, -40.0}, {0.58, 40.0}, {0.35, 30.0}, {0.65, -30.0}}));
	Zone = MakeUnique<Wow::Hardpoint>();
	Zone->Places.clear();
	for (const AWowStrongpoint* P : Places)
	{
		Zone->Places.push_back(WowConvert::GroundToRules(P->GetActorLocation()));
	}
}

void AWowHardpointGameMode::OnPlayStarted()
{
	Zone.Reset();
	bWarned = false;
	Gather();
}

AWowStrongpoint* AWowHardpointGameMode::PlaceAt(const Wow::Vec2& P) const
{
	for (AWowStrongpoint* S : Places)
	{
		if ((WowConvert::GroundToRules(S->GetActorLocation()) - P).Length() < 0.5)
		{
			return S;
		}
	}
	return nullptr;
}

void AWowHardpointGameMode::TickPlay(float DeltaSeconds)
{
	Gather();
	const AWowStrongpoint* Here = PlaceAt(Zone->Position());
	if (!Here)
	{
		return;
	}
	int32 Count[2];
	TArray<int32> Inside;
	Standing(Here->GetActorLocation(), Wow::Hardpoint::Radius * 100.0, Count, Inside);
	const int Was = Zone->Index;
	std::array<int, 2> Earned = Zone->Tick(DeltaSeconds, Count[0], Count[1]);
	if (Zone->Index != Was)
	{
		bWarned = false;
		const AWowStrongpoint* Now = PlaceAt(Zone->Position());
		Radio(-1, FName(TEXT("radio.zone_moved")), Now ? Now->ZoneNo : -1, Now ? Now->GetActorLocation() : FVector::ZeroVector);
	}
	if (!bWarned && Zone->IsWarning())
	{
		// (Settled only now: nearer the side behind.)
		bWarned = true;
		if (Match->Scores[0] != Match->Scores[1])
		{
			Zone->ChooseNext(WowConvert::GroundToRules(HomeOf(Match->Scores[0] < Match->Scores[1] ? 0 : 1)));
		}
		const AWowStrongpoint* Next = PlaceAt(Zone->NextPosition());
		Radio(-1, FName(TEXT("radio.zone_next")), Next ? Next->ZoneNo : -1, Next ? Next->GetActorLocation() : FVector::ZeroVector);
	}
	// Each point the zone earns gives every holder standing in it his share of the score.
	for (const int32 Id : Inside)
	{
		const int32 Team = Match->TeamFor(Id);
		if (Team >= 0 && Team < 2 && Earned[static_cast<size_t>(Team)] > 0)
		{
			Match->AddScore(Id, Wow::TeamMatch::HoldPoints * Earned[static_cast<size_t>(Team)]);
		}
	}
	if (Match->InStretch())
	{
		Earned = {Earned[0] * 2, Earned[1] * 2};
	}
	Match->AddPoints(Earned);
}

void AWowHardpointGameMode::PairGoals(int32 /*Side*/, int32 Pairs, std::vector<Wow::Squad::Goal>& Out)
{
	Gather();
	const AWowStrongpoint* Here = PlaceAt(Zone->Position());
	const AWowStrongpoint* Next = PlaceAt(Zone->NextPosition());
	if (!Here || !Next)
	{
		return;
	}
	for (int32 P = 0; P < Pairs; ++P)
	{
		const bool bOn = P == 0 && Pairs > 1 ? Zone->Clock <= LeaveLast : Zone->IsWarning();
		Wow::Squad::Goal G = GoalAt(bOn ? *Next : *Here, bOn ? Next->ZoneNo : Here->ZoneNo);
		G.Radius = Wow::Hardpoint::Radius;
		Out.push_back(G);
	}
}

FVector AWowHardpointGameMode::FightAt(int32 /*Side*/) const
{
	const AWowPlayArea* Area = AWowPlayArea::In(GetWorld());
	const AWowStrongpoint* To = Zone ? PlaceAt(Zone->IsWarning() ? Zone->NextPosition() : Zone->Position()) : nullptr;
	return To ? To->GetActorLocation() : (Area ? Area->Landmark : FVector::ZeroVector);
}

void AWowHardpointGameMode::SyncModeState()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS || !GetWorld()->HasBegunPlay())
	{
		return;
	}
	Gather();
	const AWowStrongpoint* Here = PlaceAt(Zone->Position());
	const AWowStrongpoint* Next = PlaceAt(Zone->NextPosition());
	if (!Here || !Next)
	{
		return;
	}
	GS->HardpointCentre = Here->GetActorLocation();
	GS->HardpointNext = Next->GetActorLocation();
	GS->HardpointRadius = static_cast<float>(Wow::Hardpoint::Radius * 100.0);
	GS->HardpointHolder = Zone->Holder;
	GS->HardpointClock = static_cast<float>(Zone->Clock);
	GS->HardpointAr = Here->NameAr;
	GS->HardpointEn = Here->NameEn;
	GS->HardpointNextAr = Next->NameAr;
	GS->HardpointNextEn = Next->NameEn;
}

// ---- The war -------------------------------------------------------------------------------

AWowWarGameMode::AWowWarGameMode()
{
	ScoreLimit = 150;
	TimeLimit = 600.f;
	ModeKey = FName(TEXT("mode.war"));
	OrderKey = FName(TEXT("brief.war"));
}

void AWowWarGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);
	ByHolding(*Match);
	Chapter = FMath::Clamp(UGameplayStatics::GetIntOption(Options, TEXT("chapter"), 1), 1, Wow::War::Chapters);
	Match->ScoreLimitOverride = Wow::War::Limit(Chapter);
	Match->Extra = Wow::War::Extra(Chapter, false);
}

void AWowWarGameMode::Gather()
{
	if (Front)
	{
		return;
	}
	Places.Reset();
	Places.Append(AWowStrongpoint::Of(GetWorld(), AWowStrongpoint::EFor::Front, {{0.2, 0.0}, {0.35, 0.0}, {0.5, 0.0}, {0.65, 0.0}, {0.8, 0.0}}));
	std::vector<Wow::Vec2> At;
	for (const AWowStrongpoint* P : Places)
	{
		At.push_back(WowConvert::GroundToRules(P->GetActorLocation()));
	}
	Front = MakeUnique<Wow::War::Front>(At);
}

void AWowWarGameMode::OnPlayStarted()
{
	Front.Reset();
	bLate = false;
	Match->Extra = Wow::War::Extra(Chapter, false);
	Gather();
	BalanceBots();
}

void AWowWarGameMode::TickPlay(float DeltaSeconds)
{
	Gather();
	if (Places.IsEmpty())
	{
		return;
	}
	const AWowStrongpoint* Here = Places[Front->At];
	int32 Count[2];
	TArray<int32> Inside;
	Standing(Here->GetActorLocation(), Wow::War::Front::Radius * 100.0, Count, Inside);
	const int32 Was = Front->At;
	int Moved = -1;
	std::array<int, 2> Earned = Front->Tick(DeltaSeconds, Count[0], Count[1], Moved);
	for (const int32 Id : Inside)
	{
		const int32 Team = Match->TeamFor(Id);
		if (Team >= 0 && Team < 2)
		{
			Match->AddScore(Id, Wow::TeamMatch::HoldPoints * Earned[static_cast<size_t>(Team)] + (Moved == Team ? Wow::TeamMatch::CapturePoints : 0));
		}
	}
	if (Match->InStretch())
	{
		Earned = {Earned[0] * 2, Earned[1] * 2};
	}
	if (Moved >= 0)
	{
		Radio(-1, FName(TEXT("radio.front_moved")), Front->At, Places[Front->At]->GetActorLocation(), nullptr, Moved);
	}
	if (Front->Winner != Wow::War::Front::Nobody)
	{
		// Driven out of the last of theirs.
		Radio(-1, FName(TEXT("radio.driven_out")), Was, Here->GetActorLocation(), nullptr, Front->Winner);
		Match->EndRound(Front->Winner);
		return;
	}
	Match->AddPoints(Earned);
	// Help for our side near the end (chapters 1 and 5).
	if (!bLate && Match->InStretch() && Match->CurrentPhase == Wow::TeamMatch::Phase::Playing)
	{
		bLate = true;
		const std::array<int, 2> More = Wow::War::Extra(Chapter, true);
		if (More != Match->Extra)
		{
			Match->Extra = More;
			BalanceBots();
			Radio(Wow::War::Shield, FName(TEXT("radio.help_here")), -1, HomeOf(Wow::War::Shield), nullptr, Wow::War::Shield);
		}
	}
}

void AWowWarGameMode::PairGoals(int32 /*Side*/, int32 Pairs, std::vector<Wow::Squad::Goal>& Out)
{
	Gather();
	if (Places.IsEmpty())
	{
		return;
	}
	for (int32 P = 0; P < Pairs; ++P)
	{
		Wow::Squad::Goal G = GoalAt(*Places[Front->At], Front->At);
		G.Radius = Wow::War::Front::Radius;
		Out.push_back(G);
	}
}

double AWowWarGameMode::WaitFor(const AController* Victim) const
{
	const AWowPlayerState* PS = Victim ? Victim->GetPlayerState<AWowPlayerState>() : nullptr;
	const double Theirs = PS && PS->Team == Wow::War::Legion && Front ? Wow::War::LegionWait(Chapter, Match->Clock, Front->Holder) : -1.0;
	return Theirs >= 0.0 ? Theirs : Super::WaitFor(Victim);
}

FVector AWowWarGameMode::FightAt(int32 /*Side*/) const
{
	const AWowPlayArea* Area = AWowPlayArea::In(GetWorld());
	return Front && Places.IsValidIndex(Front->At) ? Places[Front->At]->GetActorLocation() : (Area ? Area->Landmark : FVector::ZeroVector);
}

void AWowWarGameMode::SyncModeState()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS || !GetWorld()->HasBegunPlay())
	{
		return;
	}
	Gather();
	if (Places.IsEmpty())
	{
		return;
	}
	GS->WarChapter = Chapter;
	GS->FrontAt = Front->At;
	GS->Flags.SetNum(Places.Num());
	for (int32 I = 0; I < Places.Num(); ++I)
	{
		const int Owner = Front->OwnerOf(I);
		GS->Flags[I].Position = Places[I]->GetActorLocation();
		GS->Flags[I].Owner = Owner;
		GS->Flags[I].Progress = Owner == 0 ? -1.f : (Owner == 1 ? 1.f : static_cast<float>(Front->Progress));
		GS->Flags[I].NameAr = Places[I]->NameAr;
		GS->Flags[I].NameEn = Places[I]->NameEn;
	}
	// The place fought over, as the HUD knows a hardpoint (who is in it, no time to move).
	GS->HardpointCentre = Places[Front->At]->GetActorLocation();
	GS->HardpointNext = GS->HardpointCentre;
	GS->HardpointRadius = static_cast<float>(Wow::War::Front::Radius * 100.0);
	GS->HardpointHolder = Front->Holder;
	GS->HardpointClock = static_cast<float>(FMath::Max(0.0, Match->Clock));
	GS->HardpointAr = Places[Front->At]->NameAr;
	GS->HardpointEn = Places[Front->At]->NameEn;
}

// ---- Free for all --------------------------------------------------------------------------

AWowFreeForAllGameMode::AWowFreeForAllGameMode()
{
	bBotsDress = true;
	TeamSize = 1;
	ScoreLimit = 20;
	TimeLimit = 480.f;
	ModeKey = FName(TEXT("mode.ffa"));
	OrderKey = FName(TEXT("brief.ffa"));
}

void AWowFreeForAllGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);
	Match->Rules.TeamSize = 1;  // (whatever size a room was opened at)
	Match->SetTeamCount(Fighters);
}
