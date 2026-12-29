// A place a force would fight for and hold: a market crossing, a khan's gate, a roundabout, a bridge, by
// its real name. Tools/import_modes.py finds them in the city's own data (Tools/make_places.py), puts one
// of these at each and dresses it (sandbags, barriers, crates, a radio, a ring of whitewashed stones that
// says how far it goes); the modes ask for the ones they use. On a map without any the server makes plain
// ones at the street points of the play area.
//
// On screen each has a mast while the mode uses it: the flag of the side that holds it on it, in the
// wind, coming down as the hold is lost and the other's going up.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

#include "WowStrongpoint.generated.h"

class AWowGameState;
class UMaterialInstanceDynamic;
class UStaticMesh;
class UStaticMeshComponent;

UCLASS()
class WORLDOFWARRIORS_API AWowStrongpoint : public AActor
{
	GENERATED_BODY()

public:
	AWowStrongpoint();

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString NameAr;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString NameEn;

	// crossing, gate, bridge, roundabout, market, square, street.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FName Kind;

	// How far it goes (cm).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	double Radius = 700.0;

	// Which of Domination's flags (0, 1, 2), Hardpoint's places and the war's front (from the first side's
	// end) it is; -1: none.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	int32 FlagNo = -1;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	int32 ZoneNo = -1;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	int32 FrontNo = -1;

	// The ways into it: a point on the ground some 20 m out along each.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Ways;

	// The world's by one of the numbers above, in its order (a server on a map without them makes `Need`
	// plain ones, `Shares` of the way from the first side's starts to the other's and across it, m).
	enum class EFor : uint8 { Flags, Zones, Front };
	static TArray<AWowStrongpoint*> Of(UWorld* World, EFor What, const TArray<FVector2D>& Shares);
	// All of them, along the way from the first side's starts to the other's.
	static TArray<AWowStrongpoint*> All(const UWorld* World);

	// Works out the ways in from the ground about it: where a man can come from, some way out.
	UFUNCTION(BlueprintCallable, Category = "Wow")
	void FindWays();

	// For the level step that looks for the places: the ground a man can stand on within `Reach` cm of `At`
	// (the same point back: none), and the way he walks from one point to another (empty: there is none).
	UFUNCTION(BlueprintCallable, Category = "Wow", meta = (WorldContext = "Context"))
	static FVector GroundAt(const UObject* Context, const FVector& At, double Reach);

	UFUNCTION(BlueprintCallable, Category = "Wow", meta = (WorldContext = "Context"))
	static TArray<FVector> WayTo(const UObject* Context, const FVector& From, const FVector& To);

	// What dresses the places (actors with this tag) belongs to a fight: where the city is lived in
	// (Life mode) it is taken away.
	static const FName Dressing;
	static void ClearAway(UWorld* World);

	virtual void Tick(float DeltaSeconds) override;
	virtual void BeginPlay() override;

	static constexpr double MastHeight = 640.0;

private:
	int32 NumberFor(EFor What) const { return What == EFor::Flags ? FlagNo : (What == EFor::Zones ? ZoneNo : FrontNo); }
	// How the hold stands for the mast: in use at all, whose flag (0, 1; -1 none) and how high (0 to 1).
	bool Held(const AWowGameState& GS, int32& Side, float& Height) const;
	void Raise();

	UPROPERTY(Transient)
	TObjectPtr<UStaticMeshComponent> Mast;

	UPROPERTY(Transient)
	TObjectPtr<UStaticMeshComponent> Cloth;

	UPROPERTY(Transient)
	TObjectPtr<UMaterialInstanceDynamic> Look;

	int32 Shown = -1;
	float Up = 0.f;
	float WindNow = 0.5f;
};
