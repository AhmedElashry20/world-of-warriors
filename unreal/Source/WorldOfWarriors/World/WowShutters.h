// The roller shutters of a city's shops: up while the street trades; when there is shooting near by they
// come rattling down, one after another, and stay down until it has been quiet a while. The server says
// when each moves; the moving itself is the material's (Tools/import_people.py), so a shutter that stands
// still costs nothing. They are thin sheets before a front that was solid already: they change nothing
// for the fight.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

#include "WowShutters.generated.h"

class UInstancedStaticMeshComponent;

UCLASS()
class WORLDOFWARRIORS_API AWowShutters : public AActor
{
	GENERATED_BODY()

public:
	AWowShutters();

	// The shop fronts: the middle of each, looking out of the shop (+X), scaled to its width (Y) and height (Z) in metres.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FTransform> Fronts;

	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Server: a shot (or a blast) at `From`.
	static void HeardShot(UWorld* World, const FVector& From);
	// How many are down or coming down (for tests).
	int32 Down() const;

protected:
	// When each last began to move, by the server's clock: down (above nought) or up again (below it); 0: never.
	UPROPERTY(ReplicatedUsing = OnRep_Moved)
	TArray<float> Moved;

	UFUNCTION()
	void OnRep_Moved();

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UInstancedStaticMeshComponent> Sheets;

private:
	float ServerTime() const;

	static constexpr double Hears = 4500.0;       // cm from the shot
	static constexpr float QuietFor = 40.f;       // s without a shot before they go up again
	static constexpr int32 Floats = 4;            // when it moved, which way, its height (cm), its paint
	TArray<float> LastShot;
	bool bDrawn = false;
};
