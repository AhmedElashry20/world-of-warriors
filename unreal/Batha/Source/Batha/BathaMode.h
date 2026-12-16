#pragma once
#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/Character.h"
#include "BathaFrameWindow.h"
#include "BathaMode.generated.h"

UCLASS()
class ABathaWalker : public ACharacter
{
    GENERATED_BODY()
public:
    ABathaWalker();
    virtual void Tick(float Delta) override;
    TArray<FVector> Route;
    int32 Goal=0;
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
    virtual void Tick(float DeltaSeconds) override;
private:
    FBathaFrameWindow Timing;
    TWeakObjectPtr<ABathaWalker> Pilot;
    TArray<TWeakObjectPtr<ABathaWalker>> Walkers;
    FVector Station = FVector::ZeroVector;
    float Heading = 0;
    double ReadyAt = 0, SetupMs = 0;
    FString Profile, BuildId;
    bool bRecording = false;
public:
    virtual void BeginPlay() override;
    UPROPERTY() TObjectPtr<class UStaticMesh> Cube;
    UPROPERTY() TObjectPtr<class UMaterialInterface> Paint;
};
