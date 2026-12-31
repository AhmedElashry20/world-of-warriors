// The doors of a map's open houses (Rules/WowDoor.h): every leaf that hangs in a doorway one can go through.
// Tools/import_doors.py takes them out of the city's fixed walls and hangs them here. The server says which stand
// open; what stops bodies and bullets is turned at once on every machine, and the leaf that is seen swings there.
// Soldiers open and shut them with Use, the machine's soldiers open one on their way in, and the people of the
// street open one before them and let it fall shut behind.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowDoor.h"

#include "WowDoors.generated.h"

class AWowCharacter;
class UInstancedStaticMeshComponent;
class UNavLinkComponent;
class UStaticMesh;

// One shape hung on a leaf (its wood, its ring): which of the actor's shapes, which copy of it, on which door, and
// where it is from the hinge while the door is shut.
USTRUCT(BlueprintType)
struct FWowDoorPiece
{
	GENERATED_BODY()

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	int32 Shape = 0;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	int32 Copy = 0;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	int32 Door = 0;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	FTransform From;
};

UCLASS()
class WORLDOFWARRIORS_API AWowDoors : public AActor
{
	GENERATED_BODY()

public:
	AWowDoors();

	// Each door's hinge on the ground, its Y along the shut leaf.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TArray<FTransform> Hinges;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TArray<FWowDoorPiece> Pieces;

	// How far a leaf turns to stand open (degrees of yaw).
	UPROPERTY(EditAnywhere, Category = "Wow")
	double OpenYaw = 100.0;

	// Whether they stand open when a round begins.
	UPROPERTY(EditAnywhere, Category = "Wow")
	bool bOpenAtFirst = false;

	// A leaf's own size (cm): thick, wide, high.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	FVector Leaf = FVector(7.0, 112.0, 224.0);

	// The shapes that are seen, each with all its copies.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TArray<TObjectPtr<UInstancedStaticMeshComponent>> Shapes;

	// What stops a body and a bullet: a box a door.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UInstancedStaticMeshComponent> Solid;

	// The way through each doorway, for whoever walks by the level's own map of its ground: that is drawn in squares, and a
	// doorway that lies askew to them came out too narrow to go through.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UNavLinkComponent> Thresholds;

	// The map's (none: nullptr).
	static AWowDoors* Of(const UWorld* World);

	int32 Num() const { return Hinges.Num(); }
	bool IsOpen(int32 Door) const { return States.IsValidIndex(Door) ? (States[Door] & Opened) != 0 : bOpenAtFirst; }
	// The middle of a doorway, on the ground.
	FVector Middle(int32 Door) const;
	// The door `Who` could open or shut now (-1: none).
	int32 InReach(const AWowCharacter* Who) const;
	FText Prompt(const AWowCharacter* Who) const;

	// Server: `Who` pressed Use. False when there is no door by him, or somebody stands in it.
	bool Use(const AWowCharacter* Who);
	// Server: a soldier of the machine's at `Feet` on his way along `Way`: a shut door before him opens. True if it did.
	bool WalkInto(const FVector& Feet, const FVector& Way);
	// Server: the same for one of the street's people; it falls shut again behind them.
	bool LetIn(const FVector& Feet, const FVector& Way);
	// Server.
	void SetOpen(int32 Door, bool bOpen, bool bByStreet = false);

	// Lays the ways through the doorways (the maker of a level does, before its ground is laid out).
	void LinkWays();
	// Puts every box and shape where its door stands, `bShut` or as the round begins.
	void Hang(bool bShut);

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

protected:
	static constexpr uint8 Opened = 1;
	static constexpr uint8 ByStreet = 2;   // moved by one of the street's people, no soldier's hand

	UPROPERTY(ReplicatedUsing = OnRep_States)
	TArray<uint8> States;

	UFUNCTION()
	void OnRep_States();

private:
	struct FSwing
	{
		int32 Door = 0;
		double From = 0.0;
		double To = 0.0;
		double Since = 0.0;
	};
	double YawOf(bool bOpen) const { return bOpen ? OpenYaw : 0.0; }
	void Follow(bool bAtOnce);
	void Draw(int32 Door, double Yaw);
	void Block(int32 Door, double Yaw);
	void Tell(int32 Door) const;
	void ShutBehind();
	std::vector<Wow::Vec3> Standing() const;

	Wow::Door::Ways Ways;
	TArray<uint8> Shown;              // as this machine last drew them
	bool bHeard = false;              // client: the server has said once how they stand
	TArray<double> Yaws;              // where each leaf is now
	TArray<TArray<int32>> Hung;       // the pieces of each door
	TArray<FSwing> Swings;
	TMap<int32, double> Behind;       // server: the doors that fall shut again, and when
};
