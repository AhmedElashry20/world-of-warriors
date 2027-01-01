// The main menu is a place: the player's soldier standing in the old town with the lamps lit, a camera
// that breathes and walks to another view for each page, and the menus over it. A map opened with
// ?game=menu is one; the game starts there (Config/DefaultEngine.ini: the engine's empty map with that
// option, which shows the picture at once and opens the city behind it).
#pragma once

#include "CoreMinimal.h"
#include "Game/WowGameMode.h"
#include "GameFramework/Actor.h"
#include "Player/WowPlayerController.h"

#include "WowMenuMode.generated.h"

class ACameraActor;
class AWowCharacter;
class SWowShell;
class USpotLightComponent;
enum class EWowPage : uint8;

UCLASS()
class WORLDOFWARRIORS_API AWowMenuGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowMenuGameMode();

	// The map the menu stands in ("Riyadh", or "Test" where the city is not there).
	static FName StageMap();

	virtual void InitGameState() override;
	// Nobody is given a body here: the menu's soldier is the stage's.
	virtual void RestartPlayer(AController*) override {}
};

// The soldier, the camera and the light on him. Drawn by the menu's own machine only.
UCLASS(NotPlaceable)
class WORLDOFWARRIORS_API AWowMenuStage : public AActor
{
	GENERATED_BODY()

public:
	AWowMenuStage();
	void Raise();
	void Show(EWowPage Page);
	void Turn(float Degrees) { Turned += Degrees; }
	ACameraActor* Eye() const { return Camera; }
	AWowCharacter* Soldier() const { return Man; }
	virtual void Tick(float DeltaSeconds) override;

private:
	void Arm();

	UPROPERTY()
	ACameraActor* Camera = nullptr;
	UPROPERTY()
	AWowCharacter* Man = nullptr;
	UPROPERTY()
	USpotLightComponent* Key = nullptr;
	UPROPERTY()
	USpotLightComponent* Rim = nullptr;

	// How a page looks at him: from how far (cm), at what height, where on the screen he stands (-1 the
	// side the words are on .. 1 the other), how wide, how blurred what lies beyond is (0: not).
	struct FShot
	{
		float Far = 330.f;
		float At = 118.f;
		float Up = 132.f;
		float Side = 0.4f;
		float Fov = 38.f;
		float Stop = 2.8f;
	};
	static FShot ShotOf(EWowPage Page);
	FShot Now;
	FShot To;
	EWowPage PageNow{};
	bool bPlaced = false;
	FVector Feet = FVector::ZeroVector;
	float Way = 0.f;        // the yaw from the camera to him
	float Turned = 0.f;
	float TurnedNow = 0.f;
	float Mirror = 1.f;     // -1: the words are on the right (Arabic)
	double Clock = 0.0;
	FName Held;
	// The parachute of the store's side for them, open over the street behind him.
	void ShowWing();
	UPROPERTY()
	class UStaticMeshComponent* Wing = nullptr;
	UPROPERTY()
	class UMaterialInstanceDynamic* WingCloth = nullptr;
	float WingIn = 0.f;
};

UCLASS()
class WORLDOFWARRIORS_API AWowMenuController : public AWowPlayerController
{
	GENERATED_BODY()

public:
	AWowMenuController();
	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void PlayerTick(float DeltaTime) override;
	AWowMenuStage* GetStage() const { return Stage; }
	TSharedPtr<SWowShell> GetShell() const { return Shell; }

private:
	UPROPERTY()
	AWowMenuStage* Stage = nullptr;
	TSharedPtr<SWowShell> Shell;
};
