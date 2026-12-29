#include "World/WowOpSet.h"

UStaticMesh* UWowOpSet::Mesh(const TCHAR* Name) const
{
	UStaticMesh* const* M = Meshes.Find(FName(Name));
	return M ? *M : nullptr;
}

UMaterialInterface* UWowOpSet::Material(const TCHAR* Name) const
{
	UMaterialInterface* const* M = Materials.Find(FName(Name));
	return M ? *M : nullptr;
}

UAnimSequence* UWowOpSet::Clip(const TCHAR* Name) const
{
	UAnimSequence* const* C = Clips.Find(FName(Name));
	return C ? *C : nullptr;
}

UWowOpSet* UWowOpSet::Get()
{
	return GetDefault<UWowOpSettings>()->OpSet.LoadSynchronous();
}
