#include "World/WowLightPlates.h"

#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Misc/App.h"
#include "Misc/PackageName.h"
#include "RHI.h"
#include "RenderUtils.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowLightPlates, Log, All);

FString UWowLightPlates::PathFor(const FString& Map)
{
	return TEXT("/Game/Data/Light/") + FPackageName::GetShortName(Map);
}

bool UWowLightPlatesSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	// (A phone's renderer has no distance fields to put them in.)
	return Super::ShouldCreateSubsystem(Outer) && FApp::CanEverRender() && GMaxRHIFeatureLevel >= ERHIFeatureLevel::SM5 && DoesPlatformSupportDistanceFields(GMaxRHIShaderPlatform);
}

void UWowLightPlatesSubsystem::OnWorldBeginPlay(UWorld& World)
{
	Super::OnWorldBeginPlay(World);
	const FString Path = UWowLightPlates::PathFor(UWorld::RemovePIEPrefix(World.GetOutermost()->GetName()));
	if (!FPackageName::DoesPackageExist(Path))
	{
		return;
	}
	const UWowLightPlates* P = LoadObject<UWowLightPlates>(nullptr, *Path);
	if (!P || !P->IsWhole())
	{
		UE_LOG(LogWowLightPlates, Error, TEXT("%s is not whole: lay it again (Tools/lay_light.py)"), *Path);
		return;
	}
	const double Began = FPlatformTime::Seconds();
	FActorSpawnParameters How;
	How.ObjectFlags |= RF_Transient;
	AActor* Holder = World.SpawnActor<AActor>(How);
	UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(Holder, TEXT("Plates"));
	C->SetMobility(EComponentMobility::Static);
	C->SetStaticMesh(P->Plate);
	C->SetNumCustomDataFloats(3);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCanEverAffectNavigation(false);
	C->SetGenerateOverlapEvents(false);
	C->SetCastShadow(false);
	C->bUseAsOccluder = false;
	C->bAffectDistanceFieldLighting = true;
	C->bAffectDynamicIndirectLighting = true;
	C->bAffectIndirectLightingWhileHidden = true;
	C->SetHiddenInGame(true);
	C->SetVisibility(false);
	Holder->SetRootComponent(C);
	TArray<FTransform> All;
	All.Reserve(P->At.Num());
	for (int32 K = 0; K < P->At.Num(); ++K)
	{
		All.Emplace(FQuat(P->Turn[K]), FVector(P->At[K]), FVector(P->Size[K]));
	}
	C->AddInstances(All, false, true);
	for (int32 K = 0; K < All.Num(); ++K)
	{
		const FLinearColor L(P->Colour[K]);
		const float Rgb[3] = {L.R, L.G, L.B};
		C->SetCustomData(K, MakeArrayView(Rgb, 3));
	}
	C->RegisterComponent();
	SetOut = All.Num();
	UE_LOG(LogWowLightPlates, Display, TEXT("%d plates for the bounced light, %.0f ms"), SetOut, (FPlatformTime::Seconds() - Began) * 1000.0);
}
