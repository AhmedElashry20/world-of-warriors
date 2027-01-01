// The effects' cards: smoke, dust, fire, sparks, chips and drops, each a flat picture turned to the eye,
// moved here on the game thread and drawn in one component, sorted together from back to front (so a
// fireball sits inside its smoke). Their looks are the materials of the effect set (Shaders/WowFx.ush).
#pragma once

#include "Components/PrimitiveComponent.h"
#include "CoreMinimal.h"

#include "WowFxCards.generated.h"

class UMaterialInterface;

enum class EWowCard : uint8
{
	Struck,  // dust and grit beaten out of a wall (a film: its first half from the side, along its axis; the other from before)
	Puff,    // a billow (a film)
	Wisp,    // a thread of smoke rising (a film)
	Blast,   // a grenade's burst: fire, soot and dust (a film)
	Flash,   // a muzzle's flame (cells 0-3 from the front, 4-7 from the side, leaving from the left)
	Streak,  // a line of light: a tracer, a spark
	Glow,    // a round glow
	Bits,    // a stone, a splinter, a shard, a drop (cells)
	Splash,  // a raindrop breaking
	Gush,    // blood leaving a man (a film: its first half from the side, along its axis; the other half from before)
	Fire,    // a flame that stands and burns (a film, any stretch of it)
	Count
};

enum class EWowFacing : uint8
{
	Eye,    // turned to the eye
	Stand,  // its foot at its place, up along its axis, turned to the eye about it
	Along,  // its middle at its place, its length along its axis (a streak), turned to the eye about it
	Flown   // as Along, its axis the way it flies
};

enum class EWowLand : uint8
{
	Never,
	Bounce,  // off the floor under it, and to rest
	Stain    // blood: gone where it strikes, with a stain (UWowFxCards::OnStain)
};

struct FWowCard
{
	EWowCard Kind = EWowCard::Puff;
	EWowFacing Facing = EWowFacing::Eye;
	EWowLand Land = EWowLand::Never;
	uint8 Cell = 0;

	FVector At = FVector::ZeroVector;
	FVector Velocity = FVector::ZeroVector;  // cm/s
	FVector Axis = FVector::UpVector;
	float Life = 1.f;          // seconds
	float Delay = 0.f;         // seconds before it is seen
	float Wide = 10.f;         // cm across when new
	float WideTo = 10.f;       // and at the end
	float Grow = 0.5f;         // (a power: under 1 it grows fast at first)
	float Tall = 1.f;          // its height by its width
	FLinearColor From = FLinearColor::White;  // (alpha: how plain)
	FLinearColor To = FLinearColor::White;
	float FadeIn = 0.f;        // shares of its life
	float FadeOut = 0.5f;
	float Drag = 0.f;          // 1/s
	float Gravity = 0.f;       // cm/s² down (less than none: it rises)
	float Wind = 0.f;          // how much of the wind takes it (0 .. 1)
	float Roll = 0.f;          // radians
	float Spin = 0.f;          // radians/s
	float FilmFrom = 0.f;      // of its film, the share shown (0 .. 1)
	float FilmTo = 1.f;
	float Pace = 1.f;          // (a power: under 1 its film runs fast at first)
	float Gain = 1.f;          // brightness of what glows; a drop's or a chip's shine
	float GainTo = 0.f;
	float Soft = 20.f;         // cm over which it melts into a wall
	float Floor = -1.e9f;      // the height it bounces on
	bool bMirror = false;      // (every other film is turned about: no two billows alike)

	float Age = 0.f;
};

UCLASS()
class WORLDOFWARRIORS_API UWowFxCards : public UPrimitiveComponent
{
	GENERATED_BODY()

public:
	UWowFxCards();

	// The materials, by EWowCard (a missing one draws nothing).
	void SetLooks(const TArray<UMaterialInterface*>& InLooks);
	void Add(const FWowCard& Card);
	// For this frame only (a tracer in flight).
	void Now(const FWowCard& Card) { Passing.Add(Card); }
	// Moves them on; `Wind` in cm/s. Drawn from the next frame.
	void Step(float DeltaTime, const FVector& Wind);
	int32 Num() const { return Cards.Num(); }
	int32 Drawn() const { return LastDrawn; }

	// A drop of blood struck something: where, what way that faces, the way it flew (cm/s), its size.
	TFunction<void(const FVector&, const FVector&, const FVector&, float)> OnStain;

	virtual FPrimitiveSceneProxy* CreateSceneProxy() override;
	virtual FBoxSphereBounds CalcBounds(const FTransform& LocalToWorld) const override;
	virtual void GetUsedMaterials(TArray<UMaterialInterface*>& OutMaterials, bool bGetDebugMaterials = false) const override;
	virtual void SendRenderDynamicData_Concurrent() override;
	virtual void CreateRenderState_Concurrent(FRegisterComponentContext* Context) override;
	virtual int32 GetNumMaterials() const override { return Looks.Num(); }
	virtual UMaterialInterface* GetMaterial(int32 I) const override { return Looks.IsValidIndex(I) ? Looks[I] : nullptr; }

private:
	UPROPERTY(Transient)
	TArray<UMaterialInterface*> Looks;

	TArray<FWowCard> Cards;
	TArray<FWowCard> Passing;
	bool bAny = false;
	int32 LastDrawn = 0;
	uint32 Added = 0;
	static constexpr int32 Most = 900;
};
