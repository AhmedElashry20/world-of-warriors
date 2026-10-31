// Things in the world a soldier uses with Use (F), Life mode's survival (the rules' Wow::Life):
//   AWowCampfire      cooks one raw dish (8 s), which burns if left on (15 s more)
//   AWowWaterSource   a well or a river (drink your fill, fill the flask) or the sea (salt)
//   AWowGatherSpot    a date palm or the camp's rations crate, once a day per character
//   AWowJobPoint      a place deliveries start and end at (Wow::Jobs): take a parcel, hand it over
//   AWowShopStall     sells one offer (Wow::Shop): paid through the backend, handed over once applied
//   AWowCarcass       what a hunted animal leaves: butchered once for raw meat
//   AWowEscortPost    where a caravan escort starts (Wow::Escort): the caravan, its route, its raids
//   AWowTent          sleep until morning (a short lie-down in a shared world, then the night's
//                     effects), when tired or at night; damage wakes the sleeper
// The server decides; the owner's machine only shows the prompt (from the replicated state and its
// own supplies). Place them in a level; their look (meshes, fire) is the level's.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowEscort.h"
#include "Rules/WowHunt.h"
#include "Rules/WowJobs.h"
#include "Rules/WowLife.h"
#include "Rules/WowShop.h"

#include "WowInteractable.generated.h"

class AWowCharacter;
class UDataTable;
class UPointLightComponent;
class UWowBalanceAsset;

UCLASS(Abstract)
class WORLDOFWARRIORS_API AWowInteractable : public AActor
{
	GENERATED_BODY()

public:
	AWowInteractable();

	// How close a soldier's feet must be (cm, flat).
	UPROPERTY(EditAnywhere, Category = "Wow")
	float Reach = 180.f;


	// Server: `Who` used it; false when there was nothing to do (the caller tries the pickups).
	virtual bool Interact(AWowCharacter* Who) { return false; }
	// What Use would do for `Who` now, shown on its owner's screen (empty: nothing).
	virtual FText Prompt(const AWowCharacter* Who) const { return FText::GetEmpty(); }

	// Whether it can be used at all now (a butchered carcass cannot: the next thing nearby is used).
	virtual bool CanInteract() const { return true; }
	// The nearest one in reach of `Who` (none: nullptr).
	static AWowInteractable* Nearest(const AWowCharacter* Who);

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

protected:
	static FText Str(const TCHAR* Key);
	static void Toast(const AWowCharacter* Who, const FString& Key, FName Item = NAME_None, int32 Number = 0);

private:
	// Every interactable in play (all worlds; Nearest keeps to the asker's): searched without
	// walking the world's actors.
	static TArray<TWeakObjectPtr<AWowInteractable>>& All();
};

UCLASS()
class WORLDOFWARRIORS_API AWowCampfire : public AWowInteractable
{
	GENERATED_BODY()

public:
	AWowCampfire();

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

protected:
	// The dish on the fire and how far it has cooked (0..1), for everyone's prompt.
	UPROPERTY(Replicated)
	FName Dish;

	UPROPERTY(Replicated)
	float Cooked = 0.f;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UPointLightComponent> Glow;

private:
	Wow::Life::Campfire Fire;
	// The cook's numbers (its character's balance), taken when the dish goes on.
	Wow::Balance CookRules;
	float Flicker = 0.f;
};

UENUM(BlueprintType)
enum class EWowWater : uint8
{
	Well,
	River,
	Sea,
};

UCLASS()
class WORLDOFWARRIORS_API AWowWaterSource : public AWowInteractable
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, Category = "Wow")
	EWowWater Kind = EWowWater::Well;

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;
};

UENUM(BlueprintType)
enum class EWowGather : uint8
{
	DatePalm,
	Rations,
};

UCLASS()
class WORLDOFWARRIORS_API AWowGatherSpot : public AWowInteractable
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, Category = "Wow")
	EWowGather Kind = EWowGather::DatePalm;

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;

private:
	// The same on every machine and across restarts: the actor's name in the level.
	FName SourceId() const { return GetFName(); }
};

UCLASS()
class WORLDOFWARRIORS_API AWowTent : public AWowInteractable
{
	GENERATED_BODY()

public:
	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;
};

UCLASS()
class WORLDOFWARRIORS_API AWowJobPoint : public AWowInteractable
{
	GENERATED_BODY()

public:
	// This place's name in the jobs (Content/Data/Jobs.csv's From / To: "camp", "village" ...); its
	// display name is the string "place.<Point>".
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Point;

	// The jobs (rows of FWowJobRow: Content/Data/Jobs.csv), the same table on the server and the
	// clients (the owner's prompt works out the same offer).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TObjectPtr<UDataTable> Jobs;

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;

private:
	const std::vector<Wow::Jobs::Def>& Defs() const;
	mutable std::vector<Wow::Jobs::Def> Cached;
	mutable TWeakObjectPtr<UDataTable> CachedFrom;
};

UCLASS()
class WORLDOFWARRIORS_API AWowShopStall : public AWowInteractable
{
	GENERATED_BODY()

public:
	// The offer it sells: a row name of the Shops table (Content/Data/Shops.csv: "camp_bread" ...).
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Offer;

	// The offers (rows of FWowShopRow), the same table on the server and the clients.
	UPROPERTY(EditAnywhere, Category = "Wow")
	TObjectPtr<UDataTable> Offers;

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;

private:
	// The offer as the rules see it (invalid: nothing sold here).
	bool Find(Wow::Shop::Offer& Out) const;
};

UCLASS()
class WORLDOFWARRIORS_API AWowCarcass : public AWowInteractable
{
	GENERATED_BODY()

public:
	AWowCarcass();

	// Server: what it was (its meat), right after spawning.
	void Setup(const Wow::Hunt::AnimalDef& Def);

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;
	virtual bool CanInteract() const override { return !bButchered; }
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// How long it lies there (s).
	UPROPERTY(EditAnywhere, Category = "Wow")
	float LiesFor = 300.f;

protected:
	UPROPERTY(Replicated)
	bool bButchered = false;

private:
	TOptional<Wow::Hunt::Carcass> Left;
	// Its own id (each carcass once, across servers: the gather's id is made of it).
	FName SourceId;
};

UCLASS()
class WORLDOFWARRIORS_API AWowEscortPost : public AWowInteractable
{
	GENERATED_BODY()

public:
	// The escort it starts: a row of the Escorts table (Content/Data/Escorts.csv), and the table.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Escort;

	UPROPERTY(EditAnywhere, Category = "Wow")
	TObjectPtr<UDataTable> Escorts;

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;

	// Its escort as the rules see it (false: none, or not playable).
	bool Find(Wow::Escort::Def& Out) const;
};
