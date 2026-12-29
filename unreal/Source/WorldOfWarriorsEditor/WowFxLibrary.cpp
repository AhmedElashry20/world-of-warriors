#include "WowFxLibrary.h"

#include "Engine/StaticMesh.h"
#include "PhysicsEngine/BodySetup.h"

void UWowFxLibrary::KeepWhole(UStaticMesh* Mesh)
{
	if (!Mesh || Mesh->GetNumSourceModels() < 1)
	{
		return;
	}
	Mesh->Modify();
	FStaticMeshSourceModel& From = Mesh->GetSourceModel(0);
	From.BuildSettings.bUseFullPrecisionUVs = true;
	From.BuildSettings.bRecomputeNormals = false;
	From.BuildSettings.bGenerateLightmapUVs = false;
	From.BuildSettings.DistanceFieldResolutionScale = 0.f;
	Mesh->bGenerateMeshDistanceField = false;
	if (UBodySetup* Body = Mesh->GetBodySetup())
	{
		Body->RemoveSimpleCollision();
		Body->CollisionTraceFlag = CTF_UseSimpleAsComplex;
	}
	Mesh->Build(true);
	Mesh->PostEditChange();
}
