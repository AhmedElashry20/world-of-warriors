// What the heads' makers share (WowFaceLibrary.h): triangle meshes read from Epic's face rig and from
// brought-in models, and the sums done on them.
#pragma once

#include "CoreMinimal.h"

class IDNAReader;
class USkeletalMesh;
struct FMeshDescription;
struct FReferenceSkeleton;
struct FSkeletalMaterial;

namespace WowFace
{
	// A triangle mesh with a texture position for each corner.
	struct FSkin
	{
		TArray<FVector3f> At;
		TArray<FIntVector3> Faces;       // into At
		TArray<FVector2f> UV;            // three to a face
	};

	// The archetype face with its rig, in Unreal's axes (cm, Z up, looking along +Y).
	TSharedPtr<IDNAReader> Archetype();
	FSkin ReadDna(const IDNAReader& Dna, int32 Mesh);
	// The faces of one material of a skeletal mesh (none: of all), as it was brought in.
	FSkin ReadSlot(const USkeletalMesh& Mesh, FName Slot, FVector4 Within = FVector4(-10.0, -10.0, 10.0, 10.0));

	// Where a fitted face's vertices are (UWowFaceLibrary::Fit): every mesh of the rig's first level of
	// detail, one after the other; `First` says where each begins.
	struct FFitted
	{
		TArray<FVector3f> At;
		TArray<int32> First;

		bool Read(const IDNAReader& Dna, const FString& File);
		TArrayView<const FVector3f> Of(int32 Mesh) const { return MakeArrayView(At).Slice(First[Mesh], First[Mesh + 1] - First[Mesh]); }
	};

	// The point of the surface that a point of its texture is on (or the nearest that has any).
	FVector3f AtUV(const FSkin& S, FVector2f P, int32* Face = nullptr, FVector3f* Share = nullptr);
	// The move, turn and even scale that best lays `From` on `To` (Horn's quaternion, by power iteration).
	FTransform3f Laid(const TArray<FVector3f>& From, const TArray<FVector3f>& To);
	TArray<FVector3f> NormalsOf(TConstArrayView<FVector3f> At, const TArray<FIntVector3>& Faces);
	TArray<TArray<int32>> Neighbours(int32 Vertices, const TArray<FIntVector3>& Faces);
	// Each value led toward its neighbours' mean, `Passes` times.
	void Smooth(TArray<FVector3f>& Values, const TArray<TArray<int32>>& Near, int32 Passes);

	// The nearest point of a surface, found by cells.
	class FNearest
	{
	public:
		FNearest(TConstArrayView<FVector3f> InAt, const TArray<FIntVector3>& InFaces, float InCell = 0.8f);
		// The face and its corners' shares; false when there is none within `Reach`.
		bool Find(const FVector3f& P, float Reach, int32& Face, FVector3f& Share) const;

	private:
		FIntVector CellOf(const FVector3f& P) const { return FIntVector(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell), FMath::FloorToInt32(P.Z / Cell)); }

		TArray<FVector3f> At;
		TArray<FIntVector3> Faces;
		TMap<FIntVector, TArray<int32>> Cells;
		float Cell;
	};

	template <typename T>
	T Blend(TConstArrayView<T> Of, const FIntVector3& Face, const FVector3f& Share)
	{
		return Of[Face.X] * Share.X + Of[Face.Y] * Share.Y + Of[Face.Z] * Share.Z;
	}

	// How far along a ray a surface is first met; negative when it is not.
	float Meets(const FSkin& S, const FVector3f& From, const FVector3f& Way, bool bLast = false);  // (bLast: the last it meets, not the first: the lips, not the mouth behind them)

	// Smooth noise, about -1 to 1.
	float Noise(FVector3f P);
	float Noise(FVector2f P, int32 Seed);

	// Where hair grows on the archetype's texture, 0 to 1 (the texture is one for all the men).
	float BeardAt(FVector2f UV);
	float MoustacheAt(FVector2f UV);
	float BrowAt(FVector2f UV);
	float LipsAt(FVector2f UV);
	float ScalpAt(FVector2f UV);

	// A skeletal mesh at `Path`, afresh, of these levels of detail (the first the finest), on these bones; the skeleton
	// is made at `SkeletonPath` when there is none. `Sizes`: how large on the screen it must be for each level.
	USkeletalMesh* Made(const FString& Path, const TArray<FMeshDescription>& Levels, const FReferenceSkeleton& Bone, const TArray<FSkeletalMaterial>& Looks,
		const FString& SkeletonPath, TConstArrayView<float> Sizes);
}
