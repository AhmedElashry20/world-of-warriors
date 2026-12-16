#pragma once
#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/Character.h"
#include "BathaMode.generated.h"

UCLASS()
class ABathaWalker : public ACharacter
{
    GENERATED_BODY()
public:
    ABathaWalker();
    virtual void Tick(float Delta) override;
    TArray<FVector> Route;
    int32 Goal=0, Step=1;
private:
    UPROPERTY() TObjectPtr<class UStaticMeshComponent> LeftLeg;
    UPROPERTY() TObjectPtr<class UStaticMeshComponent> RightLeg;
    float Phase=0;
};

UCLASS()
class ABathaMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    ABathaMode();
    virtual void BeginPlay() override;
    UPROPERTY() TObjectPtr<class UStaticMesh> Cube;
    UPROPERTY() TObjectPtr<class UMaterialInterface> Paint;
};
