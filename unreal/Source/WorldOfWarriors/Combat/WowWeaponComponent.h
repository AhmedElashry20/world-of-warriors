// The weapons a soldier carries (the rules' Wow::Loadout), stepped with each input frame.
// The server decides every shot: it steps the loadout with the frames the owner sends, traces the
// static world, tests the other soldiers where the shooter saw them (lag compensation, the rules'
// hit geometry over each one's pose log) and hands damage to the victim's vitals. The owning client
// steps its own copy with the same frames and seeds only to show its shots at once; the server's
// state, replicated back, is what counts.
#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "Player/WowInputFrame.h"
#include "Rules/WowCombat.h"
#include "Rules/WowMelee.h"
#include "Templates/UniquePtr.h"

#include "WowWeaponComponent.generated.h"

class UDataTable;
class AWowCharacter;
class AWowThrowable;

USTRUCT(BlueprintType)
struct FWowWeaponState
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FName WeaponId;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Slot = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Ammo = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Reserve = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bReloading = false;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bEquipping = false;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Grenades = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Bandages = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Kits = 0;

	// Which guns are carried (catalog indices: the primary, a second long gun or -1) and the
	// other throwables: the owner's prediction holds the same guns as the server.
	UPROPERTY()
	int32 Primary = 0;

	UPROPERTY()
	int32 Primary2 = -1;

	UPROPERTY()
	int32 Smokes = 0;

	UPROPERTY()
	int32 Flashes = 0;

	// The syringes and pills carried, the pills' energy (0..100) and the backpack's level (0 none).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Syringes = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Pills = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Boost = 0.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Backpack = 0;

	// Put away (bare fists), and which of its fire modes the weapon is set to.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bAway = false;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 FireMode = 0;
};

DECLARE_DYNAMIC_MULTICAST_DELEGATE_TwoParams(FWowShotEvent, FVector, From, FVector, To);

UCLASS(ClassGroup = (Wow), meta = (BlueprintSpawnableComponent))
class WORLDOFWARRIORS_API UWowWeaponComponent : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowWeaponComponent();

	// Every weapon there is, as rows of FWowWeaponRow (Content/Data/Weapons.csv). Row "rifle" is
	// the default primary and "pistol" the second slot. None: the rules' built-in four.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	UDataTable* WeaponTable = nullptr;

	// How far back the server rewinds others for a shot (seconds): more ping than this is not
	// given the benefit of the doubt.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	float MaxRewind = 0.25f;

	// What a thrown grenade is in the world (a Blueprint child with the art; none: the C++ class).
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	TSubclassOf<AWowThrowable> ThrowableClass;

	UFUNCTION(BlueprintPure, Category = "Wow")
	const FWowWeaponState& GetState() const { return State; }

	// The held weapon's aim-down-sights move factor (slower while aiming).
	float AdsMoveFactor() const;
	// Server: the rules' loadout (picking things up changes it), and publishing it after.
	Wow::Loadout* GetLoadout() const { return Loadout.Get(); }
	void Changed() { PublishState(); }
	// The catalog index of a weapon row (-1: not carried in this catalog).
	int32 IndexOf(FName Row) const { return RowNames.IndexOfByKey(Row); }
	const TArray<FName>& GetRowNames() const { return RowNames; }
	// How the weapon in the hands is held, for every machine: rifle, marksman, shotgun or pistol.
	FName HeldHold() const;
	// Which model it is (a key of UWowGunSet::Guns), for every machine.
	FName HeldKey() const;
	// ... and of a row of the project's own table.
	static FName ModelOf(FName Row);
	// The held weapon's ADS amount 0..1 (for the camera's zoom).
	float AdsAmount() const;
	// Server: blows struck so far (the body strikes with them, for the others to see).
	uint32 GetStrikes() const { return StrikesMade; }
	// Whether the eye is at the held weapon's scope.
	bool IsScoped() const;
	// The held weapon's recoil, degrees (added to the view).
	FVector2D RecoilDegrees() const;
	// The held weapon's numbers (none before BeginPlay).
	const Wow::WeaponData* HeldData() const { return Loadout ? &Loadout->Current().Data : nullptr; }
	// Shots fired by the player at this machine (predicted, or the host's own): the view's punch.
	uint32 GetLocalShots() const { return LocalShots; }
	// Server: when it last fired (world seconds): the flash gives its owner away (a bot's eyes).
	double GetShotAt() const { return ShotAt; }
	// The same of the things thrown and the blows struck, and the buttons held at the last step.
	uint32 GetLocalThrows() const { return LocalThrows; }
	uint32 GetLocalStrikes() const { return LocalStrikes; }
	uint32 GetHeldButtons() const { return HeldButtons; }
	// The owner asks for another long gun (its row in the table); the server gives it when it may.
	UFUNCTION(Server, Reliable)
	void ServerChoosePrimary(FName Row);
	// Whether this soldier may choose it: the mode lets him, and his level has reached it.
	bool MayChoose(FName Row) const;
	// Server: the chosen long gun in place of the issued one, everything full (a life's beginning).
	void TakeChosen(FName Row);
	// The owner asks for one kind of healing by name ("bandage", "kit", "syringe", "pills"); the rules
	// begin it if it is carried and would help. (Wow::Input::Heal picks by itself.)
	void HealWith(FName Kind);
	UFUNCTION(Server, Reliable)
	void ServerHealWith(FName Kind);
	// Fragmentation grenades left (a bot's brain counts them).
	int32 GrenadesLeft() const { return Loadout ? Loadout->GrenadeCount : 0; }

	// One input frame where the pawn is controlled: the server steps for real (a bot); the
	// owning client predicts and sends the frame on.
	void StepInput(const FWowInputFrame& Frame, const Wow::Input& In, float DeltaSeconds, float SpeedMps, bool bGrounded, bool bSprinting);

	// Whether Use is held now (the server's: a story's charge is set while it is).
	bool IsUseHeld() const { return bUseHeld; }
	// The buttons a soldier whose hands are busy may use (see the .cpp); keeps the weapon levels.
	uint32 BusyButtons(uint32 Buttons, bool bBusy);

	virtual void BeginPlay() override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Shots seen by everyone else (the server sends; each client draws tracers and flashes).
	UPROPERTY(BlueprintAssignable, Category = "Wow")
	FWowShotEvent OnShot;

protected:
	UFUNCTION(Server, Unreliable)
	void ServerInput(const FWowInputFrame& Frame);

	UFUNCTION(NetMulticast, Unreliable)
	// `Bodies`: bit i set when pellet i struck a soldier (the server knows; the clients' trace may not).
	void MulticastShots(const TArray<FVector>& Ends, FVector From, int32 Weapon, int32 Bodies);

	UPROPERTY(ReplicatedUsing = OnRep_State)
	FWowWeaponState State;

	// The owner's predicted copy is brought back to the server's ammo, reserve and slot.
	UFUNCTION()
	void OnRep_State();

private:
	double ShotAt = -1000.0;
	AWowCharacter* Soldier() const;
	uint64 SeedFor(uint32 Seq) const;
	void StepAuthority(const Wow::Input& In, float DeltaSeconds, float SpeedMps, bool bGrounded, bool bSprinting);
	// Server: the nearest thing a shot from `From` along `Dir` hits; returns its end point.
	// `bBody`: a soldier was struck; `bHead` / `bKilled` / `bHurt`: what it did to them.
	struct FShotResult
	{
		bool bBody = false;
		bool bHurt = false;
		bool bHead = false;
		bool bKilled = false;
		bool bArmour = false;  // the vest or the helmet took some of it
	};
	FVector ResolveShot(const FVector& From, const FVector& Dir, double ViewTick, const Wow::WeaponData& Data, FShotResult& Result);
	// The bullet's way from `From` aimed along `Aimed` (Wow::Ballistics::Path, in the world's units):
	// the wind at the frame's view tick, segments where it strays, a straight line where it would not.
	TArray<FVector> BulletWay(const FVector& From, const FVector& Aimed, double ViewTick, const Wow::WeaponData& Data) const;
	void PublishState();
	// The weapon a shot was fired with, as this machine knows it: the loadout on the server and the
	// shooter's machine, else the catalog row the shot names (`Weapon`, an index of RowNames).
	Wow::WeaponData FiredWith(int32 Weapon = INDEX_NONE) const;
	// One trigger pull's sounds on this machine (one bang per shot fired, not per pellet; one crack).
	void SoundVolley(const FVector& From, const TArray<FVector>& Ends, const Wow::WeaponData& Data, int32 Bodies = 0) const;
	// The magazine, the bolt, the pump ... heard by the holder, from its own (predicted) step.
	void HandlingSounds(const Wow::LoadoutStepResult& Out) const;
	// Server: a grenade leaves the hand, cooked for `Cooked` seconds.
	void SpawnThrow(const Wow::Input& In, const Wow::LoadoutStepResult& Out);
	uint32 StrikesMade = 0;

	TUniquePtr<Wow::Loadout> Loadout;
	TArray<FName> RowNames;
	// Input frames the server will still take this second (a client cannot send more than one a tick).
	double FrameBudget = 15.0;
	double LastBudgetTime = 0.0;
	uint32 LastSeq = 0;
	uint32 HeldLevels = 0;
	// Fist strikes (server): one per press and cooldown.
	Wow::Melee::Striker Fists;
	// (False: too tired for it.)
	bool Strike(double Yaw);
	bool bUseHeld = false;
	uint32 LocalShots = 0;
	uint32 LocalThrows = 0;
	uint32 LocalStrikes = 0;
	uint32 HeldButtons = 0;
	void CountOwn(const Wow::LoadoutStepResult& Out, bool bStruck);
	// What the server last said of the slot and the fire mode, and when the owner last changed his own:
	// a state sent before that does not undo it.
	int32 ServerSlot = 0;
	int32 ServerMode = 0;
	double ChangedAt = -10.0;
	// (A gun picked in the first moments of a life is taken at once.)
	double BornAt = 0.0;
	static constexpr double ChooseWithin = 12.0;
};
