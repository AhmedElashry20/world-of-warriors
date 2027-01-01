// What the wardrobe puts on a soldier and what he carries: each garment's own material with the choice's
// colours over it (Shaders/WowWear.ush), one made for all who wear the same. Drawing only.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowWardrobe.h"

class AWowPlayerState;
class UMaterialInstanceDynamic;
class UMaterialInterface;
class UPrimitiveComponent;
class USkeletalMeshComponent;

namespace WowOutfit
{
	// What a player's state says he wears (none, or as issued: empty).
	Wow::Store::Outfit Of(const AWowPlayerState* PS);
	TArray<uint8> ToWire(const Wow::Store::Outfit& O);
	// What came over the wire, as it may be (an unknown number: as issued).
	TArray<uint8> Clean(const TArray<uint8>& Wire);

	// The choice of a slot (null: as issued).
	const Wow::Store::Wardrobe::Choice* ChoiceOf(const Wow::Store::Outfit& O, const char* Slot);
	FLinearColor Colour(unsigned Hex);

	// `Body`'s garments: the choice's, or `AsIssued` of its material slot (null: the mesh's own).
	void Dress(USkeletalMeshComponent* Body, const Wow::Store::Outfit& O, TFunctionRef<UMaterialInterface*(FName)> AsIssued);
	// A weapon, or a piece of one, in its paint (null: as it comes).
	void Paint(UPrimitiveComponent* Gun, const Wow::Store::Wardrobe::Choice* C);
	// The sleeves of the player's own arms in his shirt's colour.
	void Sleeves(USkeletalMeshComponent* Arms, const Wow::Store::Wardrobe::Choice* C);
	void Chute(UMaterialInstanceDynamic* Cloth, const Wow::Store::Wardrobe::Choice* C);
	// A shemagh's cloth or fringe (`Was`: its own look) in the choice's threads.
	UMaterialInterface* Shemagh(UMaterialInterface* Was, const Wow::Store::Wardrobe::Choice& C);
}
