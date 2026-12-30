// A soldier's place as the server logs it, sends it and as others have it (Rules/WowPath.h).
#include "Player/WowCharacter.h"

#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Player/WowMovementComponent.h"

namespace
{
constexpr double HalfUnit = 2.0;  // half centimetres to the centimetre, for the capsule's half height
}

void AWowCharacter::LogPose()
{
	UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	const double At = Move ? Move->MovedAt() : GetWorld()->GetTimeSeconds();
	if (At > LastLogged)
	{
		AWowGameState* GS = GetNetMode() == NM_ListenServer ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
		if (GS && LastLogged > 0.0 && GetRemoteRole() == ROLE_AutonomousProxy && !IsLocallyControlled() && GetVelocity().Size() >= Wow::Net::Path::Rest)
		{
			GS->HeardPlace(LastLogged);  // (a host draws its guests as far back as their lines need)
		}
		PoseLog.Record(At * PoseRate, CurrentPose());
		LastLogged = At;
	}
	DrawGuest();
}

void AWowCharacter::PreReplication(IRepChangedPropertyTracker& ChangedPropertyTracker)
{
	Super::PreReplication(ChangedPropertyTracker);
	// A new time only with a new place: who stands still costs nothing.
	const FRepMovement& Told = GetReplicatedMovement();
	const float Yaw = static_cast<float>(Told.Rotation.Yaw);
	if (Moved != 0 && Told.Location == ToldAt && Told.LinearVelocity == ToldSpeed && Yaw == ToldYaw)
	{
		return;
	}
	ToldAt = Told.Location;
	ToldSpeed = Told.LinearVelocity;
	ToldYaw = Yaw;
	UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	const double At = Move ? Move->MovedAt() : GetWorld()->GetTimeSeconds();
	const uint32 Half = static_cast<uint32>(FMath::Clamp(FMath::RoundToInt32(GetCapsuleComponent()->GetScaledCapsuleHalfHeight() * HalfUnit), 1, 255));
	Moved = static_cast<uint32>(static_cast<int64>(At * 1000.0) & 0xFFFF) | (Half << 16);
}

void AWowCharacter::OnRep_Moved()
{
	UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	if (!Move || !GS || GetLocalRole() != ROLE_SimulatedProxy)
	{
		return;
	}
	// The whole time from its low bits: the one nearest the server's clock now.
	const int64 Now = static_cast<int64>(GS->GetServerWorldTimeSeconds() * 1000.0);
	const int16 Off = static_cast<int16>(static_cast<uint16>((Moved & 0xFFFF) - static_cast<uint32>(Now & 0xFFFF)));
	const FRepMovement& Told = GetReplicatedMovement();
	const FVector At = FRepMovement::RebaseOntoLocalOrigin(Told.Location, this);
	Wow::Net::Place P;
	P.T = static_cast<double>(Now + Off) / 1000.0;
	P.At = {At.X, At.Y, At.Z - static_cast<double>(Moved >> 16) / HalfUnit};
	P.Speed = {Told.LinearVelocity.X, Told.LinearVelocity.Y, Told.LinearVelocity.Z};
	P.Yaw = Told.Rotation.Yaw;
	Move->HeardPlace(P);
}

void AWowCharacter::DrawGuest()
{
	const AWowGameState* GS = GetNetMode() == NM_ListenServer && !IsLocallyControlled() && !bDead ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	Wow::Pose Then;
	if (!GS || !GetMesh() || !PoseLog.Sample(GS->DrawnAt() * PoseRate, Then))
	{
		return;
	}
	const FVector Feet = GetActorLocation() - FVector(0.0, 0.0, GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
	FVector Back = WowConvert::ToUnreal(Then.Feet) - Feet;
	if (Back.SizeSquared() > FMath::Square(Wow::Net::Path::Jump))
	{
		Back = FVector::ZeroVector;  // (put elsewhere: there at once)
	}
	const double Turn = FRotator::NormalizeAxis(WowConvert::YawToUnreal(Then.Yaw) - GetActorRotation().Yaw);
	GetMesh()->SetRelativeLocationAndRotation(GetBaseTranslationOffset() + GetActorRotation().UnrotateVector(Back),
		(FRotator(0.0, Turn, 0.0).Quaternion() * GetBaseRotationOffset()).Rotator());
}
