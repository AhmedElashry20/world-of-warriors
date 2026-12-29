// The server's squads: the rules' Wow::Squad::Leader for each side, on this map's ground (its navigation
// mesh, its cover: AWowCoverMap). A game mode says where each pair of a side is to go; every bot gets an
// order from its leader, which its controller carries out while its own brain has nothing to do.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowSquad.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowSquads.generated.h"

class AWowBotController;
class AWowCoverMap;

UCLASS()
class WORLDOFWARRIORS_API UWowSquads : public UWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual void Deinitialize() override;

	// Everything anew: a new match.
	void Reset();
	// One step of side `Side`: its bots who stand, to `Goals` (by pair), the enemy coming from `Front` when
	// nothing is known of him.
	void Step(float DeltaSeconds, int32 Side, const std::vector<Wow::Squad::Goal>& Goals, const FVector& Front);
	// The bots of a side who stand, as its leader counts them.
	std::vector<Wow::Squad::Man> MenOf(int32 Side) const;
	Wow::Squad::Leader& LeaderOf(int32 Side);
	// The order of a bot now (none: null).
	const Wow::Squad::Order* OrderFor(const AWowBotController* Bot) const;
	// `Bot` saw an enemy at `At` (or heard a shot there): his whole squad knows, and he may say so.
	void Seen(AWowBotController* Bot, const FVector& At, bool bSaw);
	// He says something, if the side's radio is free for it.
	void Tell(AWowBotController* Bot, Wow::Squad::Say What, const FVector& At);
	// Whether a bot's smoke order has not been thrown yet; it is then taken as thrown.
	bool TakeSmoke(const AWowBotController* Bot);

private:
	TMap<int32, TSharedPtr<Wow::Squad::Leader>> Leaders;
	TMap<int32, int32> Thrown;
};
