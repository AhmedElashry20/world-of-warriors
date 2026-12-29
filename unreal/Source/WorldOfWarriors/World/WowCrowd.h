// Draws the people of a place: each is a few instances (a head, a robe, what covers the head, what is in
// the hand) of meshes shared by all, moved by their material from one picture of every bone in every frame
// (UWowPeopleSet, Tools/import_people.py). A street of eighty costs the processor a few numbers a person
// and the graphics card no skinning. Nothing of it is on a dedicated server.
// Whoever has people (AWowTownsfolk) dresses them once and then says each frame where each is and what
// he does; how he moves is chosen here.
#pragma once

#include "Components/ActorComponent.h"
#include "CoreMinimal.h"
#include "Rules/WowPeople.h"
#include "Rules/WowTown.h"

#include "WowCrowd.generated.h"

class UInstancedStaticMeshComponent;
class UStaticMesh;
class UWowPeopleSet;

UCLASS()
class WORLDOFWARRIORS_API UWowCrowd : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowCrowd();

	// Everyone, in order. False: this machine has no people to draw with (the assets were not made).
	bool Dress(const std::vector<Wow::People::Look>& Looks, const std::vector<Wow::People::Work>& Works);
	int32 Num() const { return Men.Num(); }

	// Where he is, which way he faces (Unreal's), how fast he goes (cm/s) and what he does.
	void Place(int32 Man, const FVector& At, float Yaw, float Speed, Wow::Town::Doing Doing);

	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* Function) override;

private:
	static constexpr int32 Floats = 15;     // (the material's own numbers for one instance; see Tools/import_people.py)

	struct FPart
	{
		int32 Mesh = INDEX_NONE;
		int32 Instance = INDEX_NONE;
	};

	struct FMan
	{
		TArray<FPart, TInlineAllocator<7>> Parts;
		FPart Thing;                       // what he carries, seen only while its own clip runs
		int32 ThingClip = INDEX_NONE;
		FName Carry;
		bool bFemale = false;
		FVector At = FVector::ZeroVector;
		float Yaw = 0.f;
		float Speed = 0.f;
		Wow::Town::Doing Doing = Wow::Town::Doing::Idle;
		FVector Scale = FVector::OneVector;
		FTransform Before = FTransform::Identity;
		int32 Clip = INDEX_NONE;
		int32 Last = INDEX_NONE;           // the clip he is leaving
		float Frame = 0.f;
		float LastFrame = 0.f;
		float Fade = 0.f;                  // how much of the last is left
		int32 Turn = 0;                    // which of the ways of doing it
		float Waited = 0.f;                // since he was last moved on
		bool bShown = false;
	};

	struct FMesh
	{
		TObjectPtr<UInstancedStaticMeshComponent> Component;
		TArray<FTransform> Now, Before;
		TArray<float> Numbers;
		bool bChanged = false;
	};

	int32 ClipFor(FMan& Man, int32 Index) const;
	void Move(FMan& Man, int32 Index, float Dt, bool bNear);
	void Set(const FPart& Part, const FTransform& Now, const FTransform& Before, const float (&Moves)[5]);
	FPart AddPart(FName Name, const FLinearColor& Main, const FLinearColor& Second, const FLinearColor& Skin, float Beard);

	UPROPERTY(Transient)
	TObjectPtr<UWowPeopleSet> People;

	UPROPERTY(Transient)
	TArray<TObjectPtr<UInstancedStaticMeshComponent>> Components;

	TArray<FMan> Men;
	TArray<FMesh> Meshes;
	TMap<FName, int32> MeshOf;
	uint32 Frames = 0;
};
