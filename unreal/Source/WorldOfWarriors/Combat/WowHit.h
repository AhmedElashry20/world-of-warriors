// A soldier struck, as the server tells every machine (AWowCharacter::MulticastHit): the effects and
// the body listen to AWowCharacter::OnWowHit for the blood, the flinch, the way it falls.
#pragma once

#include "CoreMinimal.h"

struct FWowHit
{
	FVector Where = FVector::ZeroVector;      // the point struck, in the world
	FVector Normal = FVector::UpVector;       // out of the body there
	FVector Direction = FVector::ForwardVector;  // the way the bullet (or the blast) was going
	uint8 Part = 0;                           // Wow::Wounds::Zone: 0 torso, 1 head, 2 arm, 3 leg
	float Amount = 0.f;                       // the health it took (after the armour)
	bool bKilled = false;
};

DECLARE_MULTICAST_DELEGATE_OneParam(FOnWowHit, const FWowHit&);

// The player's own body hurt: from where in the world, how much, in the head or not.
DECLARE_MULTICAST_DELEGATE_ThreeParams(FOnWowHurt, const FVector& /*From*/, float /*Amount*/, bool /*bHead*/);
