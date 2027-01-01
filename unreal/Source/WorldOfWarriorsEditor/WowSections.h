#pragma once

#include "Engine/StaticMesh.h"
#include "Materials/MaterialInterface.h"

// Tells a mesh made here which of its materials each of its parts has. The engine writes that down itself only when it builds
// the mesh for the first time: one it already has in its cache (the same shape made again) is left without, and is then saved
// with a distance field of no triangles at all. Bounced light and far shadows go through such a wall as if it were not there.
inline void WowTellSections(UStaticMesh* M)
{
	for (int32 K = 0; K < M->GetStaticMaterials().Num(); ++K)
	{
		if (!M->GetSectionInfoMap().IsValidSection(0, K))
		{
			M->GetSectionInfoMap().Set(0, K, FMeshSectionInfo(K));
		}
		if (!M->GetOriginalSectionInfoMap().IsValidSection(0, K))
		{
			M->GetOriginalSectionInfoMap().Set(0, K, FMeshSectionInfo(K));
		}
	}
}

// Whether what this mesh is made of is a district's walls, roofs or ground: the bounced light goes by the plates that lie over
// those (WowLightLibrary.h), and the mesh itself has no distance field. Forty-eight metres of streets have more faces than the
// thirty-two cards the engine sees a mesh by, and what it does not see is black to it.
inline bool WowPlated(const UStaticMesh* M)
{
	return M->GetStaticMaterials().ContainsByPredicate([](const FStaticMaterial& S)
	{
		const FString Name = S.MaterialInterface ? S.MaterialInterface->GetName() : FString();
		for (const TCHAR* Kind : {TEXT("_building"), TEXT("_ground"), TEXT("_roof_skin"), TEXT("_tiled_roof"), TEXT("_baghdadi_floor")})
		{
			if (Name.EndsWith(Kind))
			{
				return true;
			}
		}
		return false;
	});
}
