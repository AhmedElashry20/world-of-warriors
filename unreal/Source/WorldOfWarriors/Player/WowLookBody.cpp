// The body as others see it: its steps, its stance, where it looks and how it reloads.
#include "Player/WowLookComponent.h"

#include "Animation/AnimSequence.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowChute.h"
#include "Player/WowLookAnim.h"
#include "Player/WowLookSet.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowCombat.h"

namespace
{
	// The body bends from here up for a look up or down and for a reload.
	const FName UpperBody(TEXT("CC_Base_Waist"));
	// The look the aim clips were made at (radians: export_soldier.gd's AIM).
	constexpr float AimedAt = 1.f;
	const TCHAR* const Ways[] = {TEXT("f"), TEXT("b"), TEXT("l"), TEXT("r")};
}

void UWowLookComponent::MoveBody(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	UWowLookAnim* Anim = Cast<UWowLookAnim>(S->GetMesh()->GetAnimInstance());
	if (!Anim)
	{
		return;
	}
	const FVector Going = S->GetActorRotation().UnrotateVector(S->GetVelocity());
	const float Speed = static_cast<float>(FVector2D(Going).Size()) / 100.f;
	TMap<const UAnimSequence*, float> To;
	const auto Add = [this, &To](const TCHAR* Name, float W)
	{
		if (const UAnimSequence* C = W > 0.f ? Clip(true, Name) : nullptr)
		{
			To.FindOrAdd(C) += W;
		}
	};
	const auto PaceOf = [this](const TCHAR* Name)
	{
		const float* P = Set->Paces.Find(FName(*FString::Printf(TEXT("%s_%s"), *Hold.ToString(), Name)));
		return P ? *P : 1.f;
	};
	const int32 Stance = S->Stance();
	const bool bLying = Stance == Wow::Movement::Prone;
	const UWowChute* Air = S->GetChute();
	if (Air && Air->Pose(To))
	{
		// From the plane to the ground the pose is the drop's.
	}
	else if (S->GetCharacterMovement()->IsFalling())
	{
		Add(TEXT("air"), 1.f);
	}
	else if (bLying || Stance == Wow::Movement::Crouch)
	{
		const float Moving = FMath::Clamp(Speed / 0.4f, 0.f, 1.f);
		Add(bLying ? TEXT("lie") : TEXT("crouch"), 1.f - Moving);
		Add(bLying ? TEXT("crawl") : TEXT("sneak"), Moving);
	}
	else
	{
		// The way it goes, shared among ahead, back, left and right; and how fast, between the gaits
		// whose own paces are either side (a run and a sprint only go ahead).
		const FVector2D Dir = FVector2D(Going).GetSafeNormal();
		float Way[4] = {FMath::Max(0.f, float(Dir.X)), FMath::Max(0.f, float(-Dir.X)), FMath::Max(0.f, float(-Dir.Y)), FMath::Max(0.f, float(Dir.Y))};
		const float Sum = Way[0] + Way[1] + Way[2] + Way[3];
		float Walk = 0.f, Jog = 0.f;
		for (int32 K = 0; K < 4; ++K)
		{
			Way[K] = Sum > 0.f ? Way[K] / Sum : (K == 0 ? 1.f : 0.f);
			Walk += Way[K] * PaceOf(*FString::Printf(TEXT("walk_%s"), Ways[K]));
			Jog += Way[K] * PaceOf(*FString::Printf(TEXT("jog_%s"), Ways[K]));
		}
		const float Run = PaceOf(TEXT("run")), Fast = PaceOf(TEXT("sprint"));
		const auto Between = [Speed](float A, float B) { return FMath::Clamp((Speed - A) / FMath::Max(B - A, 0.01f), 0.f, 1.f); };
		const float A = Between(0.f, Walk), B = Between(Walk, Jog), C = Way[0] > 0.6f ? Between(Jog, Run) : 0.f, D = Way[0] > 0.6f ? Between(Run, Fast) : 0.f;
		Add(bAtEase && Clip(true, TEXT("ease")) ? TEXT("ease") : TEXT("idle"), 1.f - A);
		for (int32 K = 0; K < 4; ++K)
		{
			Add(*FString::Printf(TEXT("walk_%s"), Ways[K]), A * (1.f - B) * Way[K]);
			Add(*FString::Printf(TEXT("jog_%s"), Ways[K]), B * (1.f - C) * Way[K]);
		}
		Add(TEXT("run"), C * (1.f - D));
		Add(TEXT("sprint"), D);
	}
	Lead(BodyWeights, To, DeltaTime, 12.f);

	// The steps go on as far as the feet carry it: the gaits in the mix share them, so they stay in time.
	FWowPlay& Play = Anim->Play;
	float Stride = 0.f, Stepping = 0.f;
	Play = FWowPlay();
	for (const TPair<const UAnimSequence*, float>& W : BodyWeights)
	{
		FWowClip& C = Play.Clips.AddDefaulted_GetRef();
		C.Clip = W.Key;
		C.Weight = W.Value;
		const FName* Name = Set->BodyClips.FindKey(const_cast<UAnimSequence*>(W.Key));
		const float* Pace = Name ? Set->Paces.Find(*Name) : nullptr;
		if (Pace && *Pace > 0.f)
		{
			// (The run's clip is two whole cycles.)
			const float Cycles = W.Key->GetPlayLength() > 1.3f && Name->ToString().EndsWith(TEXT("_run")) ? 2.f : 1.f;
			C.Time = FMath::Fmod(Step, Cycles) / Cycles * W.Key->GetPlayLength();
			Stride += W.Value * *Pace * W.Key->GetPlayLength() / Cycles;
			Stepping += W.Value;
		}
		else
		{
			C.Time = FMath::Fmod(Clock, FMath::Max(0.01f, W.Key->GetPlayLength()));
		}
	}
	if (Stepping > 0.01f)
	{
		Step = FMath::Fmod(Step + FMath::Min(DeltaTime * Speed / FMath::Max(Stride / Stepping, 0.2f), 0.2f), 2.f);
	}

	// The look up and down (others get it with the aim), and the reload, on the upper body.
	const float Pitch = bLying ? 0.f : FMath::DegreesToRadians(FRotator::NormalizeAxis(S->GetBaseAimRotation().Pitch));
	PitchSeen = FMath::FInterpTo(PitchSeen, Pitch, DeltaTime, 18.f);
	Play.UpperFrom = UpperBody;
	Play.Level = Clip(true, TEXT("idle"));
	Play.Aimed = Clip(true, PitchSeen > 0.f ? TEXT("up") : TEXT("down"));
	Play.AimBy = FMath::Min(FMath::Abs(PitchSeen) / AimedAt, 1.3f);
	if (!bLying)
	{
		LayReload(Play, Clip(true, TEXT("reload")));
	}
	if (Air)
	{
		Air->Finish(Play);
	}
	const float Half = S->GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
	const FVector Foot(bLying ? -85.f : 0.f, 0.f, -Half + (bLying ? 14.f : 0.f));
	const FVector Was = S->GetMesh()->GetRelativeLocation();
	const FVector At(FMath::FInterpTo(Was.X, Foot.X, DeltaTime, 10.f), 0.f, Foot.Z);
	if (!At.Equals(Was, 0.05f))
	{
		S->GetMesh()->SetRelativeLocation(At);
		// (What the movement smooths other machines' soldiers about.)
		S->CacheInitialMeshOffset(At, S->GetMesh()->GetRelativeRotation());
	}
}
