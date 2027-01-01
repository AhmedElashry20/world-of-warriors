// What every client sees of the match (the server's Wow::TeamMatch): phase, clock, team scores,
// winner; and each player's team, kills, deaths and score on their player state.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/PlayerState.h"
#include "Game/WowBackendSubsystem.h"
#include "Game/WowRadio.h"
#include "Rules/WowWeather.h"
#include "Rules/WowPath.h"

#include "WowGameState.generated.h"

UENUM(BlueprintType)
enum class EWowMatchPhase : uint8
{
	Warmup,
	Playing,
	Results,
};

// A Domination flag as clients see it.
USTRUCT(BlueprintType)
struct FWowFlagState
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FVector Position = FVector::ZeroVector;

	// -1 nobody, 0 or 1.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Owner = -1;

	// -1 (team 0) .. +1 (team 1).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Progress = 0.f;

	// The place's real name (AWowStrongpoint), in Arabic and in English.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FString NameAr;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FString NameEn;
};

// A soldier fell: what every screen's list of the fallen shows (kept on each machine for a while).
struct FWowFallen
{
	FString Killer;  // empty: nobody (a fall, the circle)
	FString Victim;
	int32 KillerTeam = -1;
	int32 VictimTeam = -1;
	int32 KillerId = 0;
	int32 VictimId = 0;
	FName With;
	bool bHead = false;
	double At = 0.0;  // this machine's clock
};

UCLASS()
class WORLDOFWARRIORS_API AWowGameState : public AGameStateBase
{
	GENERATED_BODY()

public:
	// Server: `Victim` fell to `Killer` (none, or himself: nobody's) by `With`.
	UFUNCTION(NetMulticast, Reliable)
	void MulticastFallen(APlayerState* Killer, APlayerState* Victim, FName With, bool bHead);
	// The last ones, the newest at the end.
	const TArray<FWowFallen>& Fallen() const { return LastFallen; }

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	EWowMatchPhase Phase = EWowMatchPhase::Warmup;

	// Seconds left in the phase.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float Clock = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ScoreTeam0 = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ScoreTeam1 = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ScoreLimit = 30;

	// -1: a draw (or not over).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Winner = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Round = 1;

	// The combat operation's circle (no circle: radius 0). State: 0 waiting, 1 closing, 2 done.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ZoneState = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float ZoneClock = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector ZoneCentre = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float ZoneRadius = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector ZoneNextCentre = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float ZoneNextRadius = 0.f;

	// A story mission's blast (what was planted going up): the grenade's burst on every screen.
	UFUNCTION(NetMulticast, Reliable)
	void MulticastBlast(FVector Where);

	// Parked cars blown up in this match, by where each stood: whoever joins later finds them burnt out.
	UPROPERTY(ReplicatedUsing = OnRep_BurntCars)
	TArray<FVector_NetQuantize> BurntCars;

	UFUNCTION()
	void OnRep_BurntCars();

	// Server: the car standing there goes up, on every screen.
	void BurnCar(const FVector& Where);

	UFUNCTION(NetMulticast, Reliable)
	void MulticastCarBlast(FVector_NetQuantize Where);

	// A car that begins to smoke (Wow::CarHarm::Stage), or to burn: seen only.
	UFUNCTION(NetMulticast, Unreliable)
	void MulticastCarHurt(FVector_NetQuantize Where, uint8 Stage);

	// A story mission (Story mode; StoryState < 0: none): its state (Wow::Story::State), the step,
	// the seconds left to hold or set, the step's objective (a string key) and where it points.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 StoryState = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 StoryStep = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float StoryHoldLeft = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FName StoryObjective;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector StoryTarget = FVector::ZeroVector;

	// A search: points found, of how many (0 of 0: no search). The step's time left (s; 0: no limit),
	// whether it is a stealth step, and at the end why it was lost or what the win finished (keys).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 StoryFound = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 StoryCount = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float StoryLimitLeft = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	bool bStoryUnseen = false;

	// In a stealth step: how far the sentry who has made out most of the player has got (1: seen), and
	// where that one stands.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float StoryNotice = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector StoryNoticeFrom = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FName StoryEnd;

	// Life mode: a world, not a match (no teams to score, no clock): the HUD shows no score line.
	// (Nor the fighting posts at the crossings: AWowStrongpoint::ClearAway.)
	UPROPERTY(ReplicatedUsing = OnRep_World, BlueprintReadOnly, Category = "Wow")
	bool bWorld = false;

	UFUNCTION()
	void OnRep_World();

	// Each player picks his own long gun here (AWowGameMode::MayChooseWeapons), taken with the next life.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	bool bChooseWeapons = false;

	// Added to the server's clock for the in-game calendar (Life mode: seconds since the world's
	// epoch, the same on every server, so a day is the same day everywhere).
	UPROPERTY(Replicated)
	double CalendarSeconds = 0.0;

	// The hour a match is played at (its ?time=; below 0: the map's own light, a clock of no hour).
	// Life mode's world has its calendar's hour instead.
	UPROPERTY(Replicated)
	float MatchHour = -1.f;

	// The hour of the day now (0 to 24), below 0 where the map keeps its own light.
	double HourNow(const Wow::Balance& B) const;

	// The weather's seed (Wow::Weather; 0: always clear). With the calendar it gives every machine
	// the same sky and wind without sending them. WeatherForce >= 0 holds one kind (a development
	// option: -WowWeather=storm).
	UPROPERTY(Replicated)
	int32 WeatherSeed = 0;

	UPROPERTY(Replicated)
	int32 WeatherForce = -1;

	// The calendar's seconds now (the server's clock plus CalendarSeconds).
	double CalendarNow() const;
	// The air now: the weather, and the wind it blows (m/s, rules axes: X right, Y = rules Z).
	Wow::Weather::Sky SkyNow(const Wow::Balance& B) const { return SkyAt(CalendarNow(), B); }
	Wow::Vec2 WindNow(const Wow::Balance& B) const { return WindAt(CalendarNow(), B); }
	// ... at calendar time `T` (a move's own time: UWowMovementComponent::AirClock).
	Wow::Weather::Sky SkyAt(double T, const Wow::Balance& B) const;
	Wow::Vec2 WindAt(double T, const Wow::Balance& B) const;
	// The same for any world (none, or no game state: clear and the plain wind at time 0).
	static Wow::Weather::Sky SkyIn(const UWorld* World, const Wow::Balance& B);
	static Wow::Vec2 WindIn(const UWorld* World, const Wow::Balance& B);

	// Domination's flags, and the war's front from the first side's end (none in other modes).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	TArray<FWowFlagState> Flags;

	// The briefing before a match: the mode and what is to be done (string keys), where (the place's real
	// name); the hour is MatchHour, the count Clock. bHeld: the squads stand ready at their starts and
	// nobody moves until the count is over.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FName ModeKey;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FName OrderKey;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FString PlaceAr;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FString PlaceEn;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	bool bHeld = false;

	// Every side's score, where there are more than two (free for all: a side is one man).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	TArray<int32> TeamScores;

	// The war: the chapter (0: no war) and which of Flags is fought over now.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 WarChapter = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 FrontAt = -1;

	// The names of the hardpoint's place and of the next.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FString HardpointAr;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FString HardpointEn;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FString HardpointNextAr;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FString HardpointNextEn;

	// The player's own machine: something was said on the radio of his side (AWowPlayerController::ClientRadio).
	FOnWowRadio OnRadio;

	// Hardpoint: the zone (radius 0: not this mode), the next one, who holds it (-1 nobody, 0 or
	// 1, 2 contested) and the seconds until it moves.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector HardpointCentre = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector HardpointNext = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float HardpointRadius = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 HardpointHolder = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float HardpointClock = 0.f;

	// The combat operation's plane (duration 0: none): where it set off, its velocity (cm/s), the
	// server time it set off and the seconds it takes across the area.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector PlaneFrom = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector PlaneVelocity = FVector::ZeroVector;

	UPROPERTY(Replicated)  // (a double cannot be shown to Blueprints in 4.27)
	double PlaneStart = 0.0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float PlaneDuration = 0.f;

	// The circle's first wait has not begun: somebody is still aboard, falling or under a canopy.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	bool bZoneHeld = false;

	// 0 at the start of the path, 1 at the far edge of the area (more after); 0 with no plane.
	double PlaneShare() const;
	FVector PlanePosition() const;

	// The server's simulation tick that the picture on this machine's screen shows the others at (for
	// lag compensation): the one they were drawn at in the last frame. The server's own machine and a
	// match alone: now.
	double ViewTick() const;
	// The server's moment (seconds) everybody else is drawn at in this frame (Wow::Net::Behind).
	double DrawnAt() const;
	// A place came for a soldier whose newest known place was at `Before` (the server's seconds).
	void HeardPlace(double Before) { Behind.Heard(Before, GetServerWorldTimeSeconds()); }
	double DrawnBehind() const { return Behind.Get(); }

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

private:
	TArray<FWowFallen> LastFallen;
	mutable Wow::Net::Behind Behind;
	mutable uint64 DrawnFrame = 0;
	mutable double Drawn = 0.0;
	mutable double DrawnBefore = 0.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowPlayerState : public APlayerState
{
	GENERATED_BODY()

public:
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Team = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Kills = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Deaths = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 MatchScore = 0;

	// The long gun he has picked (its row in the weapon table; none: the one everybody is issued).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FName Primary;

	// Which squad of this match (1, 2 ..; 0 none; never its code), and what the player plays with as the
	// server has seen it (Wow::Online::Hand).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	uint8 SquadNo = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	uint8 Hand = 2;

	// What he wears, a number for each slot of the wardrobe (Wow::Store::Wardrobe::Pack; empty: as issued).
	// Looks only: nothing of the match reads it.
	UPROPERTY(Replicated)
	TArray<uint8> Outfit;

	// The id the rules' match knows this player by (players positive, bots negative).
	int32 MatchId = 0;

	// Server: the character from the backend (none: a guest with the default spread).
	FString CharacterId;
	TOptional<FWowCharacterRecord> Record;

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
};
