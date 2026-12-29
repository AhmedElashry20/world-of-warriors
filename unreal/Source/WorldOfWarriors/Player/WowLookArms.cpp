// The arms and the weapon the player sees.
#include "Player/WowLookComponent.h"

#include "Animation/AnimSequence.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookAnim.h"
#include "Player/WowLookSet.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowCombat.h"

namespace
{
	// A sight's ring is seen only through its window: from this much of the way to the eye on.
	constexpr float RingFrom = 0.45f;
}

void UWowLookComponent::MoveArms(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	UWowLookAnim* Anim = Cast<UWowLookAnim>(S->GetArms()->GetAnimInstance());
	if (!Anim)
	{
		return;
	}
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(S->GetCharacterMovement());
	const bool bSprinting = Move && Move->bWantsToSprint && Move->CanSprintNow() && S->GetVelocity().Size2D() > 250.0;
	Sprint = FMath::FInterpConstantTo(Sprint, bSprinting && ReloadFor < 0.f ? 1.f : 0.f, DeltaTime, 5.f);
	const float Aim = FMath::SmoothStep(0.f, 1.f, S->GetWeapon() ? S->GetWeapon()->AdsAmount() : 0.f);
	const float Fast = FMath::SmoothStep(0.f, 1.f, Sprint) * (1.f - Aim);
	FWowPlay& Play = Anim->Play;
	Play = FWowPlay();
	Play.Clips.Add({Clip(false, TEXT("hip")), 0.f, (1.f - Aim) * (1.f - Fast)});
	Play.Clips.Add({Clip(false, TEXT("aim")), 0.f, Aim});
	Play.Clips.Add({Clip(false, TEXT("sprint")), 0.f, Fast});
	LayReload(Play, Clip(false, TEXT("reload")));
	if (ViewRing)
	{
		const float Seen = Set->Rings.Contains(Hold) ? FMath::Clamp((Aim - RingFrom) / (1.f - RingFrom), 0.f, 1.f) : 0.f;
		ViewRing->SetVisibility(Seen > 0.f && ViewGun->IsVisible());
		RingLook->SetScalarParameterValue(TEXT("Seen"), Seen);
	}
}
