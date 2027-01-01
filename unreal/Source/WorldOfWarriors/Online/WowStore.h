// The store on this device: what the player has (stars, elite, looks, the season's pass, his level) and what
// he wears, kept in a file of the game's own; the rules are Rules/WowWardrobe.h's, the goods and the prices
// Content/Data/Store's. Looks only, never power.
//   Money buys nothing here yet: no store of a phone or a console is connected, so elite is shown as
// "soon". When one is, the backend counts it, not this file (docs/DECISIONS.md, "The store").
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowWardrobe.h"
#include "Subsystems/GameInstanceSubsystem.h"

#include "WowStore.generated.h"

UCLASS()
class WORLDOFWARRIORS_API UWowStore : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	static UWowStore* Of(const UObject* Where);
	// What there is to wear and to buy, read once (nothing in it: the files are not there).
	static const Wow::Store::Catalog& Goods();
	static const Wow::Store::Wardrobe& Wardrobe() { return Goods().Wear; }

	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;

	const Wow::Store::State& Mine() const { return State; }
	int32 Level() const { return Wow::Store::LevelOf(State.TotalXp).Level; }

	bool Buy(const std::string& Id);
	// One choice, or a whole outfit's clothes (the weapon's paint and the parachute stay). Only what is his.
	bool Wear(const std::string& Slot, const std::string& Choice);
	bool WearSet(const std::string& Name);
	// What a grant is, put on ("slot:choice", "set:name").
	bool WearGrant(const std::string& Grant);
	bool IsWorn(const std::string& Grant) const;
	void AimFor(const std::string& Id);
	bool Take(bool bPaid, int32 Tier);
	bool OpenPaid();
	// What he wears as it is told to the server (a number for each slot).
	TArray<uint8> Wire() const;

	// A match is over: its experience counted once (`Match`: its own name, the same for the same match).
	void MatchOver(const FString& Match, int32 Xp);
	// What the last one gave, for the screen after it.
	struct FGain
	{
		Wow::Store::Pay Pay;
		std::vector<Wow::Store::LevelPay> Levels;
	};
	const FGain& LastGain() const { return Gain; }

	// What a piece is called ("shop.piece"), and what a grant is.
	static FText NameOf(const std::string& Grant);
	// Something of it changed.
	FSimpleMulticastDelegate OnChanged;

private:
	static FString File();
	void Keep();

	Wow::Store::State State;
	FGain Gain;
};
