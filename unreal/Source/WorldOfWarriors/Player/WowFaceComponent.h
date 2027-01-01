// A soldier's own head under the helmet, in place of the masked one: whose face it is, and what it does.
// The eyes go where he looks and dart about as eyes do, the lids blink, he squints down the sights, winces
// when hit, breathes through the mouth when spent, and is still when dead. Drawing only, each machine for
// itself: nothing is sent, and a dedicated server has none of it. The heads are the face set's
// (/Game/MetaHumans, made on each machine by Tools/import_faces.py); without them the mask stays on.
#pragma once

#include "Animation/AnimInstance.h"
#include "Animation/AnimInstanceProxy.h"
#include "Components/SkeletalMeshComponent.h"
#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"
#include "Rules/WowWardrobe.h"

#include "WowFaceComponent.generated.h"

class AWowCharacter;
class UMaterialInterface;
class USkeletalMesh;

// The heads there are, and which part of the body they stand in for.
UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowFaceSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TArray<USkeletalMesh*> Heads;
	// The body's material slot that is not drawn once a head is on.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	FName Hides = TEXT("Mark_HeadMasked");
	// The body without that head and its glasses, and which body it stands in for.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* Bare = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* BareOf = nullptr;
	// Shemaghs on the heads' own bones: round the neck, and drawn up over the nose.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* Neckcloth = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* Veil = nullptr;
	// Its colours by team (red and white, black and white), and its fringe's.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TArray<UMaterialInterface*> ClothLooks;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TArray<UMaterialInterface*> FringeLooks;
};

// What a soldier has of the shemagh.
enum class EWowShemagh : uint8
{
	None,
	Neck,
	Veil,
};

// Which face set the game draws with (Project Settings > Game > World of Warriors Faces).
UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Faces"))
class WORLDOFWARRIORS_API UWowFaceSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowFaceSet> FaceSet = TSoftObjectPtr<UWowFaceSet>(FSoftObjectPath(TEXT("/Game/MetaHumans/WowFaceSet.WowFaceSet")));
};

// The head's bones: the soldier's own where he has them, and the eyes turned in it.
struct FWowFaceProxy : public FAnimInstanceProxy
{
	FWowFaceProxy() = default;
	explicit FWowFaceProxy(UAnimInstance* In) : FAnimInstanceProxy(In) {}

	virtual void PreUpdate(UAnimInstance* In, float DeltaSeconds) override;
	virtual bool Evaluate(FPoseContext& Output) override;

	TArray<FTransform, TInlineAllocator<8>> Bones;   // in the component's space, by the head's own bones
};

UCLASS(Transient, NotBlueprintable)
class UWowFaceAnim : public UAnimInstance
{
	GENERATED_BODY()

protected:
	virtual FAnimInstanceProxy* CreateAnimInstanceProxy() override { return new FWowFaceProxy(this); }
};

UCLASS(ClassGroup = (Wow))
class WORLDOFWARRIORS_API UWowFaceComponent : public USkeletalMeshComponent
{
	GENERATED_BODY()

public:
	UWowFaceComponent();

	// Puts a head on the soldier whose body this is, if there are any. Null when there is none to put.
	static UWowFaceComponent* PutOn(USkeletalMeshComponent* Body);

	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction) override;

	// Which of the set's heads it is; choosing one by hand (a mirror, a picture) keeps it.
	int32 GetFace() const { return Face; }
	void ChooseFace(int32 Index);
	// The same for the shemagh, and its colours (0 red, 1 black).
	void ChooseShemagh(EWowShemagh What, int32 Colour);
	// The wardrobe's: a cloth drawn over his face in these colours (null: as his name has it).
	void Cover(const Wow::Store::Wardrobe::Choice* With);
	// He winces, this much (0 to 1): for whoever knows of a blow before his health does.
	void Wince(float Much);
	// Holds one of the face's moves (a picture's); none: all are his own again.
	void Hold(FName Move, float Much);
	// He is talking: his mouth goes with it.
	bool bSpeaks = false;
	// How the head is turned in the world: its face looks along this one's +Y, its crown along +Z.
	FQuat FacingOf() const;
	// Where the bones are this frame (FWowFaceProxy).
	void Place(TArray<FTransform, TInlineAllocator<8>>& Out) const;

private:
	AWowCharacter* Soldier() const;
	USkeletalMeshComponent* Body() const;
	int32 FaceOf() const;
	void Wear(int32 Index);
	void Wrap(EWowShemagh What, int32 Colour);
	void DressByName();
	void Live(float DeltaTime);
	void Look(float DeltaTime);
	void Set(FName Move, float To, float DeltaTime, float Rate);

	UPROPERTY(Transient)
	UWowFaceSet* Faces = nullptr;
	UPROPERTY(Transient)
	USkeletalMeshComponent* Cloth = nullptr;

	// The body's bone of each of the head's (none: an eye), and the eyes' place in the head at rest.
	TArray<int32, TInlineAllocator<8>> From;
	FTransform HeadRest = FTransform::Identity;
	int32 HeadBone = INDEX_NONE;

	TMap<FName, float> Now;
	TMap<FName, float> Held;
	FRandomStream Chance;
	int32 Face = INDEX_NONE;
	bool bChosen = false;
	bool bClothChosen = false;
	EWowShemagh Wrapped = EWowShemagh::None;
	int32 ClothColour = INDEX_NONE;
	FString SeenName;
	int32 SeenTeam = INDEX_NONE;

	// The eyes: where they turn (degrees, right and up, in the head), and the darting about it.
	FVector2f Gaze = FVector2f::ZeroVector;
	FVector2f Dart = FVector2f::ZeroVector;
	FVector2f Wander = FVector2f::ZeroVector;
	float NextDart = 0.f;
	float NextWander = 0.f;
	float NextBlink = 2.f;
	float Blinking = -1.f;
	float Pain = 0.f;
	float Flinch = 0.f;
	float Spent = 0.f;
	float Clock = 0.f;
	float SeenHealth = -1.f;
	bool bStill = false;       // dead, and settled
};
