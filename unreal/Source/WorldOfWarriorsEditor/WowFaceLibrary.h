// Makes the soldiers' heads: a man's photographed head (the Rocketbox avatars under assets/characters)
// fitted with the engine's MetaHuman face model, his skin laid on it, the face's moves taken from
// Epic's face rig as morph targets, brows, beard and lashes as hair cards, and a few bones that follow
// the soldier's own neck. Called from Python (Tools/import_faces.py). What it makes holds Epic's face
// geometry: it goes to /Game/MetaHumans, which is never committed.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowFaceLibrary.generated.h"

class UMaterialInterface;
class USkeletalMesh;

// How one man's skin is made from his photograph.
USTRUCT(BlueprintType)
struct FWowSkinWish
{
	GENERATED_BODY()

	// What his skin is on the whole, and how much of the photograph's own light and shade is taken out (0 to 1).
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	FColor Tone = FColor(176, 126, 98);
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Even = 0.6f;
	// Hair just under the skin where a beard and a moustache grow, brows, and hair cut short under the helmet (0 to 1).
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Beard = 0.f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Moustache = 0.f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Brows = 0.5f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Scalp = 0.8f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	FColor Hair = FColor(28, 22, 19);
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	int32 Seed = 1;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	int32 Size = 2048;
};

// The hair of one man's face, as cards. Lengths in cm; none grows where the share is 0.
USTRUCT(BlueprintType)
struct FWowHairWish
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Beard = 0.f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float BeardLength = 1.4f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Moustache = 0.f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float MoustacheLength = 0.9f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Brows = 1.f;
	// The cropped hair of the temples and the nape, below the helmet.
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	float Crop = 1.f;
	UPROPERTY(BlueprintReadWrite, EditAnywhere, Category = "Wow")
	int32 Seed = 1;
};

UCLASS()
class UWowFaceLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// Lines saying what is in a skeletal mesh: its sections, vertices, bounds, a few bones (to see what an import made).
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static TArray<FString> Describe(USkeletalMesh* Mesh);

	// Fits the archetype's face to the head of `Man` and writes where its vertices go (every mesh of the first
	// level of detail, one after the other in the rig's order) to `File`. `Slot`: his head's material;
	// `Within`: the part of his texture that is skin (u0, v0, u1, v1). A landmark is a point of his texture
	// (`ManAt`) and a vertex of the archetype's head (`HeadVertices`). `Lids`: the head vertices round the
	// two eyes, the left's first; `Lips`: those where the lips meet. Returns what came of it in a line; empty when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static FString Fit(USkeletalMesh* Man, FName Slot, FVector4 Within, const TArray<FVector2D>& ManAt, const TArray<int32>& HeadVertices,
		const TArray<int32>& Lids, const TArray<int32>& Lips, const FString& File);

	// Lays the skin of a man's photograph (head_albedo.jpg, head_normal.png and head_rough.jpg of `Folder`) on the
	// archetype's texture, by where the fitted face `File` has it, and writes <Out>_D.png (colour), _N.png (normal)
	// and _M.png (roughness, and how much hair is there). Arguments as Fit's.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static bool BakeSkin(USkeletalMesh* Man, FName Slot, FVector4 Within, const TArray<FVector2D>& ManAt, const TArray<int32>& HeadVertices,
		const FString& File, const FString& Folder, const FWowSkinWish& Wish, const FString& Out);

	// The strands that every hair card shows, on one map of columns: coverage, each strand's own shade, and how
	// deep it lies. The first six columns are beard, the last two brows.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static bool DrawHair(const FString& File, int32 Size);

	// Makes the head at `Path` from the fitted face `File`, set on the neck and in the helmet of `Body` (what of it
	// they hide is pressed under them), with its levels of detail. `Materials` by slot: Skin, Eye, Shade (over the
	// eye, under the lids), Teeth, Lash, Hair. `Moves`: morph targets by name, each a pose of Epic's rig
	// ("eyeBlinkL=1 eyeSquintInnerL=.3"). The skeleton is made beside it when there is none.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static USkeletalMesh* MakeHead(const FString& File, USkeletalMesh* Body, const FString& Path, const FString& SkeletonPath, const TMap<FName, UMaterialInterface*>& Materials,
		const TMap<FName, FString>& Moves, const FWowHairWish& Hair);

	// The soldier's body for a man with a face of his own, at `Path`: without the masked head (`HeadSlot`) and the
	// glasses it wore, which are a loose piece of the helmet.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static USkeletalMesh* MakeBare(USkeletalMesh* Body, const FString& Path, FName HeadSlot);

	// A shemagh at `Path` (WowFaceCloth.cpp): a cloth laid round the soldier's neck, and over his nose and mouth too
	// when `bVeil`, let fall on `Body` and `Heads` until it lies. On the heads' own bones, to follow whichever is worn.
	// `Materials` by slot: Cloth, Fringe.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static USkeletalMesh* MakeShemagh(USkeletalMesh* Body, const TArray<USkeletalMesh*>& Heads, bool bVeil, const FString& Path, const TMap<FName, UMaterialInterface*>& Materials);

	// A shemagh's weave, one tile of it, as <Out>_W.png (the coloured threads of the field and of the border's
	// bands, and how high each thread lies), <Out>_N.png (its relief) and <Out>_F.png (the knotted fringe).
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static bool DrawShemagh(const FString& Out, int32 Size);

	// Where some of the archetype's head vertices are.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static TArray<FVector3f> Where(const TArray<int32>& HeadVertices);

	// The archetype's head vertices nearest to points of its texture.
	UFUNCTION(BlueprintCallable, Category = "Wow|Face")
	static TArray<int32> VerticesAt(const TArray<FVector2D>& UVs);
};
