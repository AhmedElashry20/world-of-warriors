// The effects of shooting: the muzzle, the tracers, the spent cases, what a bullet strikes.
#include "Fx/WowFxSubsystem.h"

#include "Combat/WowWeaponComponent.h"
#include "Components/DecalComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxSet.h"
#include "Fx/WowFxSurfaces.h"
#include "Materials/MaterialInterface.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/PhysicsSettings.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCompass.h"
#include "World/WowStreetHarm.h"

namespace
{
	FLinearColor ToColour(const Wow::Fx::Colour& C, float A = 1.f)
	{
		return FLinearColor(static_cast<float>(C.R), static_cast<float>(C.G), static_cast<float>(C.B), A);
	}

	const FName MuzzleSocket(TEXT("Muzzle"));
	const FName WeaponBone(TEXT("weapon"));
	// How much of its picture a film's smoke fills when it stands full: a card is drawn this much larger.
	constexpr float PuffFills = 0.72f;
}

UWowFxSubsystem::FMuzzle UWowFxSubsystem::MuzzleOf(const AWowCharacter* Shooter, const FVector& Eye, const FVector& Toward, FName Hold) const
{
	FMuzzle M;
	M.Fore = Toward;
	M.Right = FVector::CrossProduct(FVector::UpVector, Toward).GetSafeNormal(1e-6, FVector::RightVector);
	M.Up = FVector::CrossProduct(Toward, M.Right);
	M.At = Eye + Toward * 55.0 + M.Right * 8.0 - M.Up * 9.0;
	if (!Shooter)
	{
		return M;
	}
	// The weapon as this machine shows it: in the player's own hands, or the body's.
	const bool bOwn = Shooter->IsLocallyControlled() && Shooter->IsPlayerControlled();
	if (const UWowArmsComponent* Hands = bOwn ? Shooter->GetHands() : nullptr)
	{
		// (His own is drawn through a lens of its own, nearer and smaller than it is: its muzzle is where it is seen.)
		FTransform Seen;
		if (Hands->MuzzleAt(Seen))
		{
			M.At = Seen.GetLocation();
			M.bKnown = true;
			if (Hands->EjectAt(Seen))
			{
				M.Port = Seen.GetLocation();
			}
			return M;
		}
	}
	const USceneComponent* Holder = bOwn && Shooter->GetArms() ? static_cast<const USceneComponent*>(Shooter->GetArms()) : Shooter->GetMesh();
	TInlineComponentArray<UMeshComponent*> Meshes(Shooter);
	for (const UMeshComponent* C : Meshes)
	{
		if (C->GetAttachParent() != Holder || C == Holder)
		{
			continue;
		}
		if (C->DoesSocketExist(MuzzleSocket))
		{
			M.At = C->GetSocketLocation(MuzzleSocket);
			M.bKnown = true;
			break;
		}
		const UStaticMeshComponent* Gun = Cast<UStaticMeshComponent>(C);
		const FVector* End = Set ? Set->Muzzles.Find(Hold) : nullptr;
		// (The weapon is the longest thing on its bone: the magazine and the sight's ring hang there too.)
		if (Gun && End && C->GetAttachSocketName() == WeaponBone && Gun->GetStaticMesh() && Gun->GetStaticMesh()->GetBounds().BoxExtent.GetMax() > 8.0)
		{
			M.At = C->GetComponentTransform().TransformPosition(*End);
			M.bKnown = true;
			break;
		}
	}
	return M;
}

void UWowFxSubsystem::Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, int32 InBodies, const Wow::WeaponData* Data)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || Ends.IsEmpty())
	{
		return;
	}
	const bool bOwn = Shooter && Shooter->IsLocallyControlled() && Shooter->IsPlayerControlled();
	const double Now = World->GetTimeSeconds();
	// Heard: the compass marks where others fire from (the latest per shooter, kept a few seconds).
	if (!bOwn && Shooter)
	{
		Heard.RemoveAll([Now, Shooter](const FHeardShot& H) {
			return !H.Who.IsValid() || H.Who.Get() == Shooter || Now - H.Time > Wow::Compass::GunfireShown;
		});
		Heard.Add({Shooter, From, Now});
	}
	if (!Set || !Cards)
	{
		return;
	}
	const UWowWeaponComponent* Gun = Shooter ? Shooter->GetWeapon() : nullptr;
	const FName Hold = Gun ? Gun->HeldHold() : FName("rifle");
	const bool bQuiet = Data && Data->SoundKind().find("_sup") != std::string::npos;
	const Wow::Fx::Muzzle Look = Wow::Fx::MuzzleFor(TCHAR_TO_UTF8(*Hold.ToString()), bQuiet);
	const FVector Facing = (Ends[0] - From).GetSafeNormal(1e-6, FVector::ForwardVector);
	const FMuzzle M = MuzzleOf(Shooter, From, Facing, Hold);
	FSoldierNow& Him = Soldiers.FindOrAdd(Shooter);
	Him.Rounds = Now - Him.LastShot > 6.0 ? 1 : Him.Rounds + 1;
	Him.LastShot = Now;
	Him.Heat = FMath::Min(1.f, Him.Heat + static_cast<float>(Look.Heat));
	Flash(Shooter, M, Look, bOwn, bQuiet);
	Eject(M, Look, Shooter ? Shooter->GetVelocity() : FVector::ZeroVector);

	const int32 Pellets = Data ? FMath::Max(1, Data->Pellets) : Ends.Num();
	if (Pellets == 1 && Wow::Fx::IsTracerRound(Him.Rounds))
	{
		Fly(M.At, Ends[0], Wow::Fx::TracerSpeed, Wow::Fx::TracerLength, false);
	}
	FVector Eye0;
	const bool bEye = Ear(Eye0);
	UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>();
	for (int32 I = 0; I < Ends.Num(); ++I)
	{
		if (Streets)
		{
			Streets->Grazed(From, Ends[I]);      // (what a shop has standing in its way)
		}
		// One impact sound per volley (a shotgun's pellets strike together).
		if (I >= 31 || (InBodies & (1 << I)) == 0)
		{
			Impact(From, Ends[I], I == 0);
		}
		// A round past your ear: its crack stirs the dust off what is beside you.
		if (bEye && !bOwn && I == 0)
		{
			const FVector Near = FMath::ClosestPointOnSegment(Eye0, From, Ends[I]);
			const double Off = FVector::Dist(Near, Eye0);
			FHitResult Hit;
			FCollisionQueryParams Params(SCENE_QUERY_STAT(WowNearMiss), false);
			if (Off < 260.0 && FVector::Dist(Near, Ends[I]) > 200.0
				&& World->LineTraceSingleByObjectType(Hit, Near, Near - FVector(0.0, 0.0, 190.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
			{
				Dust(Hit.ImpactPoint, 0.55, Facing * 260.0);
			}
		}
	}
	Bodies(Shooter, From, Ends, InBodies, Data);
}

void UWowFxSubsystem::Bodies(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, int32 Bits, const Wow::WeaponData* Data)
{
	if (Bits == 0 || !Cards)
	{
		return;
	}
	for (int32 I = 0; I < Ends.Num() && I < 31; ++I)
	{
		if ((Bits & (1 << I)) == 0)
		{
			continue;
		}
		// Whose body: the soldier nearest to where the bullet stopped (an animal's hit finds none).
		const AWowCharacter* Who = nullptr;
		double Best = 130.0;
		for (const TPair<TWeakObjectPtr<const AWowCharacter>, FSoldierNow>& S : Soldiers)
		{
			const AWowCharacter* C = S.Key.Get();
			if (!C || C == Shooter)
			{
				continue;
			}
			const FVector At = C->GetActorLocation();
			const double D = FMath::Min(FVector::Dist2D(At, Ends[I]) + FMath::Max(0.0, FMath::Abs(At.Z - Ends[I].Z) - 95.0), FVector::Dist(C->GetMesh()->Bounds.Origin, Ends[I]));
			if (D < Best)
			{
				Best = D;
				Who = C;
			}
		}
		const FVector Way = (Ends[I] - From).GetSafeNormal(1e-6, FVector::ForwardVector);
		const double Off = FVector::Dist(From, Ends[I]) / 100.0;
		const float Amount = Data ? static_cast<float>(Data->DamageAt(Off, false)) : 25.f;
		const FSoldierNow* His = Who ? Soldiers.Find(Who) : nullptr;
		Hit(Who, Ends[I], Way, Amount, Who && !Who->IsAlive() && (!His || !His->bDead));
	}
}

void UWowFxSubsystem::Flash(const AWowCharacter* Shooter, const FMuzzle& From, const Wow::Fx::Muzzle& Look, bool bOwn, bool bQuiet)
{
	if (Look.Gas <= 0.0)
	{
		return;
	}
	FVector Camera;
	const double Far = Ear(Camera) ? FVector::Dist(Camera, From.At) / 100.0 : 0.0;
	const FVector Moves = Shooter ? Shooter->GetVelocity() : FVector::ZeroVector;
	const float Size = static_cast<float>(Look.Flash * 100.0 * Between(0.8, 1.2));
	// The flame: a star about the muzzle, and its tongue ahead of it. (No two alike; one in five hardly
	// shows: the powder burned in the barrel.)
	const bool bFaint = Rng.Unit() < 0.2;
	FWowCard Star;
	Star.Kind = EWowCard::Flash;
	Star.Cell = static_cast<uint8>(Rng.Next() % 4);
	Star.At = From.At + From.Fore * (bQuiet ? 1.0 : 5.0);
	Star.Velocity = Moves;
	Star.Life = static_cast<float>(Wow::Fx::FlashTime);
	Star.Wide = Size * (bOwn ? 1.25f : 1.f) * (bFaint ? 0.6f : 1.f);
	Star.WideTo = Star.Wide * 1.25f;
	Star.Roll = static_cast<float>(Between(0.0, 2.0 * UE_DOUBLE_PI));
	Star.From = Star.To = FLinearColor(1.f, 0.88f, 0.74f, bFaint ? 0.7f : 1.f);
	Star.FadeOut = 0.6f;
	// (His own is looked at from behind the gun, which hides the heart of it. By day it has the sun against it.)
	Star.Gain = FMath::Lerp(bOwn ? 52.f : 60.f, bOwn ? 20.f : 30.f, NightShare());
	Star.GainTo = Star.Gain * 0.35f;
	Star.Soft = 4.f;
	if (bOwn)
	{
		OwnFlash.Reset();
		OwnFlash.Add(Star);
		OwnFlashOf = Shooter;
	}
	else
	{
		Cards->Add(Star);
	}
	if (Look.Side > 0.0 && !bFaint)
	{
		FWowCard Tongue = Star;
		Tongue.Cell = static_cast<uint8>(4 + Rng.Next() % 4);
		Tongue.Facing = EWowFacing::Stand;
		Tongue.Axis = From.Fore;
		Tongue.At = From.At;
		Tongue.Roll = 0.f;
		Tongue.Wide = Tongue.WideTo = static_cast<float>(Look.Side * 100.0 * Between(0.85, 1.25));
		if (bOwn)
		{
			OwnFlash.Add(Tongue);
		}
		else
		{
			Cards->Add(Tongue);
		}
	}
	Light(From.At + From.Fore * 14.0, static_cast<float>(Look.Light * 42.0 * (bFaint ? 0.5 : 1.0)), Wow::Fx::FlashLightTime, Wow::Fx::FlashLightRange);
	if (Far > 90.0)
	{
		return;
	}
	// Grains of powder still burning, thrown out with it.
	if (!bQuiet && !bFaint && Look.Side > 0.0 && Far < 45.0)
	{
		for (int32 I = static_cast<int32>(Rng.Next() % 5); I > 0; --I)
		{
			FWowCard S;
			S.Kind = EWowCard::Streak;
			S.Facing = EWowFacing::Flown;
			S.At = From.At + From.Fore * 8.0;
			const double Speed = Between(900.0, 2600.0);
			S.Velocity = Around(From.Fore, 24.0) * Speed + Moves;
			S.Gravity = 300.f;
			S.Drag = 7.f;
			S.Life = static_cast<float>(Between(0.05, 0.17));
			S.Wide = S.WideTo = static_cast<float>(Between(0.25, 0.55));
			S.Tall = static_cast<float>(Speed * 0.009 / S.Wide);
			S.From = FLinearColor(1.f, 0.72f, 0.36f, 1.f);
			S.To = FLinearColor(1.f, 0.36f, 0.1f, 1.f);
			S.Gain = bOwn ? 34.f : 70.f;
			S.GainTo = 8.f;
			Cards->Add(S);
		}
	}
	// The gas: thin, thrown ahead, stopped by the air within a metre.
	const int32 Puffs = bOwn ? 1 : 2;
	for (int32 I = 0; I < Puffs; ++I)
	{
		FWowCard Gas;
		Gas.Kind = EWowCard::Puff;
		Gas.At = From.At + From.Fore * (6.0 + 12.0 * I);
		Gas.Velocity = From.Fore * Between(260.0, 420.0) + Around(From.Up, 80.0) * 30.0 + Moves;
		Gas.Drag = 6.5f;
		Gas.Wind = 0.8f;
		Gas.Gravity = -14.f;
		Gas.Life = static_cast<float>(Between(0.7, 1.15));
		Gas.Wide = 9.f / PuffFills;
		Gas.WideTo = static_cast<float>(Look.Gas * 100.0 * Between(0.75, 1.1)) / PuffFills;
		Gas.From = FLinearColor(0.62f, 0.61f, 0.6f, bOwn ? 0.09f : 0.2f);
		Gas.To = Gas.From;
		Gas.FadeIn = 0.03f;
		Gas.FadeOut = 0.92f;
		Gas.Roll = static_cast<float>(Between(0.0, 6.28));
		Gas.Spin = static_cast<float>(Between(-0.8, 0.8));
		Gas.FilmFrom = 0.16f;
		Gas.Soft = 25.f;
		Cards->Add(Gas);
	}
	// Its breath on the ground under a man lying or a muzzle held low.
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowMuzzleDust), false, Shooter);
	if (!bQuiet && GetWorld()->LineTraceSingleByObjectType(Hit, From.At, From.At + From.Fore * 60.0 - FVector(0.0, 0.0, 55.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params) && Hit.ImpactNormal.Z > 0.6)
	{
		Dust(Hit.ImpactPoint, 0.8, From.Fore * 300.0);
	}
}

void UWowFxSubsystem::StepOwnFlash(float DeltaTime)
{
	const AWowCharacter* Who = OwnFlashOf.Get();
	if (OwnFlash.IsEmpty() || !Who || !Cards)
	{
		OwnFlash.Reset();
		return;
	}
	const FMuzzle M = MuzzleOf(Who, Who->EyeLocation(), Who->GetBaseAimRotation().Vector(), Who->GetWeapon() ? Who->GetWeapon()->HeldHold() : FName("rifle"));
	for (FWowCard& C : OwnFlash)
	{
		const bool bTongue = C.Facing == EWowFacing::Stand;
		C.At = M.At + M.Fore * (bTongue ? 0.0 : 5.0);
		C.Axis = M.Fore;
		Cards->Now(C);
		C.Age += DeltaTime;
	}
	OwnFlash.RemoveAll([](const FWowCard& C) { return C.Age >= C.Life; });
}

// ---- Tracers

void UWowFxSubsystem::Fly(const FVector& From, const FVector& To, double Speed, double Length, bool bRicochet)
{
	for (FTracerSlot& T : Tracers)
	{
		if (!T.Rules.Active())
		{
			T.Rules.Start(WowConvert::ToRules(From), WowConvert::ToRules(To), Speed, Length);
			T.bRicochet = bRicochet;
			return;
		}
	}
}

void UWowFxSubsystem::StepTracers(float DeltaTime)
{
	FVector Camera;
	if (!Cards || !Ear(Camera))
	{
		return;
	}
	for (FTracerSlot& T : Tracers)
	{
		Wow::Vec3 Head, Tail;
		if (!T.Rules.Active() || !T.Rules.Step(DeltaTime, Head, Tail))
		{
			continue;
		}
		const FVector A = WowConvert::ToUnreal(Tail), B = WowConvert::ToUnreal(Head);
		const double Long = FVector::Dist(A, B);
		if (Long < 1.0)
		{
			continue;
		}
		FWowCard Streak;
		Streak.Kind = EWowCard::Streak;
		Streak.Facing = EWowFacing::Along;
		Streak.Axis = (B - A) / Long;
		Streak.At = (A + B) * 0.5;
		// Never thinner than about two pixels: a far tracer is a line, not a row of dots.
		const double Off = FVector::Dist(Camera, FMath::ClosestPointOnSegment(Camera, A, B));
		Streak.Wide = Streak.WideTo = static_cast<float>(FMath::Max(T.bRicochet ? 3.0 : 5.5, Off * 0.0042));
		Streak.Tall = static_cast<float>(Long / Streak.Wide);
		Streak.From = Streak.To = T.bRicochet ? FLinearColor(1.f, 0.62f, 0.3f, 1.f) : FLinearColor(1.f, 0.3f, 0.1f, 1.f);
		Streak.FadeOut = 0.f;
		// (By day it is a spark against the sun; at night the eye is open and it burns.)
		Streak.Gain = Streak.GainTo = FMath::Lerp(T.bRicochet ? 30.f : 62.f, 14.f, NightShare());
		Streak.Soft = 5.f;
		Cards->Now(Streak);
	}
}

// ---- Spent cases

void UWowFxSubsystem::Eject(const FMuzzle& From, const Wow::Fx::Muzzle& Look, const FVector& Carried)
{
	FVector Camera;
	if (Look.Case <= 0 || Look.Case > 3 || Cases.IsEmpty() || !Ear(Camera) || FVector::Dist(Camera, From.At) > 3500.0)
	{
		return;
	}
	static const FName Shapes[] = {"CaseRifle", "CasePistol", "CaseShotgun"};
	// How far behind the muzzle the port is, by the round (a carbine's, a pistol's, a shotgun's).
	static const double Behind[] = {42.0, 13.0, 46.0};
	const int32 K = Look.Case - 1;
	UStaticMesh* Shape = Set->Shape(Shapes[K]);
	if (!Shape || !CaseBodies.IsValidIndex(CaseNext))
	{
		return;
	}
	FCase& C = Cases[CaseNext];
	UStaticMeshComponent* Body = CaseBodies[CaseNext];
	CaseNext = (CaseNext + 1) % Cases.Num();
	C = FCase();
	C.Kind = Look.Case;
	C.Delay = Look.CaseDelay;
	C.Age = 0.0;
	C.Half = K == 2 ? 1.05f : 0.48f;
	C.At = From.Port.IsZero() ? From.At - From.Fore * Behind[K] + From.Right * 2.2 + From.Up * 0.5 : From.Port;
	// Out to the right, up and a little back.
	const FVector Way = (From.Right + From.Up * Between(0.35, 0.75) - From.Fore * Between(0.0, 0.35)).GetSafeNormal();
	C.Velocity = Way * (Look.CaseSpeed * 100.0 * Between(0.8, 1.2)) + Carried;
	C.Turn = FRotationMatrix::MakeFromX(From.Fore).ToQuat();
	C.Spin = FVector(Between(-8.0, 8.0), Between(-30.0, 30.0), Between(-34.0, 34.0));
	Body->SetStaticMesh(Shape);
	Body->SetVisibility(false);
	// A wisp out of the port with it.
	if (C.Delay <= 0.0)
	{
		FWowCard Gas;
		Gas.At = C.At + From.Right * 3.0;
		Gas.Velocity = Way * 90.0 + Carried;
		Gas.Drag = 5.f;
		Gas.Wind = 0.7f;
		Gas.Life = 0.45f;
		Gas.Wide = 5.f;
		Gas.WideTo = 22.f;
		Gas.From = Gas.To = FLinearColor(0.6f, 0.6f, 0.6f, 0.09f);
		Gas.FadeOut = 0.9f;
		Gas.FilmFrom = 0.2f;
		Gas.Roll = static_cast<float>(Between(0.0, 6.28));
		Cards->Add(Gas);
	}
}

void UWowFxSubsystem::StepCases(float DeltaTime)
{
	const double Dt = FMath::Min(static_cast<double>(DeltaTime), 0.05);
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowCase), false);
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	for (int32 I = 0; I < Cases.Num(); ++I)
	{
		FCase& C = Cases[I];
		UStaticMeshComponent* Body = CaseBodies.IsValidIndex(I) ? CaseBodies[I] : nullptr;
		if (C.Age < 0.0 || !Body)
		{
			continue;
		}
		if (C.Delay > 0.0)
		{
			C.Delay -= Dt;
			continue;
		}
		C.Age += DeltaTime;
		if (C.Age > 25.0)
		{
			C.Age = -1.0;
			Body->SetVisibility(false);
			continue;
		}
		if (C.bRests)
		{
			continue;
		}
		C.Velocity.Z -= 981.0 * Dt;
		FVector To = C.At + C.Velocity * Dt;
		FHitResult Hit;
		if (GetWorld()->LineTraceSingleByObjectType(Hit, C.At, To - FVector(0.0, 0.0, C.Half), Statics, Params))
		{
			const FVector N = Hit.ImpactNormal;
			To = Hit.ImpactPoint + N * C.Half;
			const double Into = C.Velocity.Dot(N);
			if (Into < 0.0)
			{
				float Pale = 0.f;
				const Wow::Fx::Surface On = SurfaceAt(Hit, Pale);
				const bool bSoft = On == Wow::Fx::Surface::Sand || On == Wow::Fx::Surface::Mud || On == Wow::Fx::Surface::Cloth;
				if (Into < -90.0 && C.Bounces < 2)
				{
					// (How many takes of each there are.)
					const TCHAR* Key = C.Kind == 3 ? (bSoft ? TEXT("shell_hit_soft") : TEXT("shell_hit_hard"))
						: bSoft ? TEXT("case_hit_soft") : C.Bounces == 0 ? TEXT("case_hit_hard") : TEXT("case_tinkle");
					const int32 Takes = C.Kind == 3 ? 2 : !bSoft && C.Bounces == 0 ? 4 : 3;
					PlayAt(TCHAR_TO_UTF8(*FString::Printf(TEXT("%s_%d"), Key, static_cast<int32>(Rng.Next() % Takes) + 1)), To,
						-14.0 + FMath::Clamp(-Into / 60.0, 0.0, 6.0));
				}
				++C.Bounces;
				// Brass rings off stone; sand takes it.
				const double Back = bSoft ? 0.12 : 0.42, Slides = bSoft ? 0.35 : 0.72;
				const FVector Along = C.Velocity - N * Into;
				C.Velocity = Along * Slides - N * (Into * Back) + (bSoft ? FVector::ZeroVector : Around(N, 85.0) * 18.0);
				C.Spin = FVector(Between(-24.0, 24.0), Between(-24.0, 24.0), Between(-24.0, 24.0)) * (bSoft ? 0.2 : 0.8);
				if (N.Z > 0.6 && (C.Velocity.Size() < 34.0 || C.Bounces > 7))
				{
					// At rest: on its side, whichever way it lies.
					C.bRests = true;
					const double A = Rng.Unit() * 2.0 * UE_DOUBLE_PI;
					const FVector Lies = FVector::VectorPlaneProject(FVector(FMath::Cos(A), FMath::Sin(A), 0.0), N).GetSafeNormal();
					C.Turn = FRotationMatrix::MakeFromXZ(Lies, N).ToQuat();
				}
			}
		}
		C.At = To;
		const double Turns = C.Spin.Size() * Dt;
		if (!C.bRests && Turns > 1e-4)
		{
			C.Turn = (FQuat(C.Spin.GetSafeNormal(), Turns) * C.Turn).GetNormalized();
		}
		Body->SetWorldLocationAndRotation(C.At, C.Turn);
		if (!Body->IsVisible())
		{
			Body->SetVisibility(true);
		}
	}
}

// ---- The barrel's own smoke after a burst

void UWowFxSubsystem::StepBarrels(float DeltaTime)
{
	FVector Camera;
	const bool bCamera = Ear(Camera);
	const double Now = GetWorld()->GetTimeSeconds();
	for (TPair<TWeakObjectPtr<const AWowCharacter>, FSoldierNow>& S : Soldiers)
	{
		FSoldierNow& Him = S.Value;
		if (Him.Heat <= 0.f)
		{
			continue;
		}
		Him.Heat = FMath::Max(0.f, Him.Heat - static_cast<float>(Wow::Fx::BarrelCools) * DeltaTime);
		const AWowCharacter* C = S.Key.Get();
		if (!C || !Cards || !C->IsAlive() || Him.Heat < 0.22f || Now - Him.LastShot < 0.16 || !bCamera || FVector::Dist(Camera, C->GetActorLocation()) > 3000.0)
		{
			continue;
		}
		Him.WispLeft -= DeltaTime;
		if (Him.WispLeft > 0.0)
		{
			continue;
		}
		Him.WispLeft = Between(0.3, 0.5);
		const FMuzzle M = MuzzleOf(C, C->EyeLocation(), C->GetBaseAimRotation().Vector(), C->GetWeapon() ? C->GetWeapon()->HeldHold() : FName("rifle"));
		if (!M.bKnown)
		{
			continue;
		}
		const bool bOwn = C->IsLocallyControlled() && C->IsPlayerControlled();
		FWowCard W;
		W.Kind = EWowCard::Wisp;
		W.Facing = EWowFacing::Stand;
		W.Axis = (FVector::UpVector + Wind * 0.06 + Around(FVector::UpVector, 60.0) * 0.12).GetSafeNormal();
		W.At = M.At;
		W.Velocity = FVector(0.0, 0.0, 16.0);
		W.Wind = 0.5f;
		W.Drag = 1.2f;
		W.Gravity = -8.f;
		W.Life = static_cast<float>(Between(1.3, 2.1));
		W.Wide = static_cast<float>((bOwn ? 20.0 : 27.0) * Between(0.8, 1.25));
		W.WideTo = W.Wide * static_cast<float>(Between(1.7, 2.4));
		W.Tall = static_cast<float>(Between(1.15, 1.7));
		W.From = W.To = FLinearColor(0.66f, 0.66f, 0.67f, FMath::Clamp((Him.Heat - 0.15f) * 0.5f, 0.f, bOwn ? 0.13f : 0.24f));
		W.FadeIn = 0.16f;
		W.FadeOut = 0.84f;
		W.FilmFrom = static_cast<float>(Between(0.22, 0.42));
		W.FilmTo = 0.95f;
		W.Soft = 8.f;
		Cards->Add(W);
	}
}

// ---- Impacts

Wow::Fx::Surface UWowFxSubsystem::SurfaceAt(const FHitResult& Hit, float& Pale) const
{
	Pale = 0.7f;
	if (Hit.PhysMaterial.IsValid() && Hit.PhysMaterial->SurfaceType != SurfaceType_Default)
	{
		for (const FPhysicalSurfaceName& Named : UPhysicsSettings::Get()->PhysicalSurfaces)
		{
			if (Named.Type == Hit.PhysMaterial->SurfaceType)
			{
				return Wow::Fx::SurfaceFor(TCHAR_TO_UTF8(*Named.Name.ToString().ToLower()));
			}
		}
	}
	if (Surfaces)
	{
		const Wow::Fx::Surface S = Surfaces->At(Hit.ImpactPoint, Hit.ImpactNormal, Pale);
		if (S != Wow::Fx::Surface::None)
		{
			return S;
		}
		// (The open land round the city is not in its survey.)
		return Hit.ImpactNormal.Z > 0.7 ? Wow::Fx::Surface::Sand : Wow::Fx::Surface::Plaster;
	}
	// Unnamed ground and walls: concrete (a house, a road), as the test bed's default.
	return Wow::Fx::Surface::Concrete;
}

void UWowFxSubsystem::Impact(const FVector& From, const FVector& End, bool bSound)
{
	FVector Camera;
	if (Ear(Camera) && FVector::Dist(Camera, End) > MarksWithin * 100.0)
	{
		return;
	}
	const FVector Dir = (End - From).GetSafeNormal();
	// What the static world has there: traced a little either side of the end on this machine (the
	// server sends where, not what).
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowImpactFx), true);
	Params.bReturnPhysicalMaterial = true;
	if (!GetWorld()->LineTraceSingleByObjectType(Hit, End - Dir * 30.0, End + Dir * 30.0,
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
	{
		return;
	}
	float Pale = 0.7f;
	const Wow::Fx::Surface What = SurfaceAt(Hit, Pale);
	Marked(What, Hit.ImpactPoint, Hit.ImpactNormal, Dir, Pale, bSound, true);
	const Wow::Vec3 D = WowConvert::DirToRules(Dir), N = WowConvert::DirToRules(Hit.ImpactNormal);
	if (bSound && Rng.Unit() < Wow::Fx::RicochetOdds(What, D, N))
	{
		const FVector Away = WowConvert::DirToUnreal(Wow::Fx::RicochetDir(D, N, WowConvert::DirToRules(Around(Hit.ImpactNormal, 90.0) * 0.2)));
		Fly(Hit.ImpactPoint, Hit.ImpactPoint + Away * Between(600.0, 1300.0), Wow::Fx::RicochetSpeed, 1.2, true);
		if (FVector::Dist(Camera, Hit.ImpactPoint) < Wow::Fx::RicochetHeard * 100.0)
		{
			PlayAt(TCHAR_TO_UTF8(*FString::Printf(TEXT("ricochet_%d"), static_cast<int32>(Rng.Next() % Wow::Fx::RicochetTakes) + 1)), Hit.ImpactPoint, -5.0);
		}
	}
}

void UWowFxSubsystem::Struck(Wow::Fx::Surface What, const FVector& At, const FVector& Normal, const FVector& Way, float Pale)
{
	if (Set && Cards)
	{
		Marked(What, At, Normal, Way, Pale, true, true);
	}
}

void UWowFxSubsystem::Marked(Wow::Fx::Surface What, const FVector& At, const FVector& Normal, const FVector& Way, float Pale, bool bSound, bool bHole)
{
	const Wow::Fx::Impact I = Wow::Fx::ImpactFor(What);
	if (bSound)
	{
		const std::string Key = Wow::Fx::ImpactSoundKey(I, static_cast<int>(Rng.Next() & 0xffff));
		if (!Key.empty())
		{
			PlayAt(Key.c_str(), At, I.VolumeDb);
		}
	}
	if (!Cards)
	{
		return;
	}
	// Broken off the way it came, turned by how flat it struck.
	const double Into = Way.Dot(Normal);
	const FVector Off = (Way - Normal * (2.0 * Into)).GetSafeNormal(1e-6, Normal);
	const FVector Jet = (Normal * 1.35 + Off * 0.65).GetSafeNormal(1e-6, Normal);
	const FLinearColor Tone = ToColour(I.Dust) * FMath::Lerp(0.75f, 1.15f, Pale);
	if (I.DustAmount > 0.0)
	{
		// Beaten out in a fan of streaks and stopped by the air: a film of it from the side, and another for
		// who looks at the wall squarely (or stands behind the gun).
		FVector Camera;
		const double Facing = Ear(Camera) ? FMath::Abs(Jet.Dot((Camera - At).GetSafeNormal())) : 0.0;
		const float Before = static_cast<float>(FMath::SmoothStep(0.55, 0.85, Facing));
		const float Big = static_cast<float>(I.DustSize * 100.0);
		for (int32 K = 0; K < 3; ++K)
		{
			// (The third is a second, smaller throw from the side it is seen on: no two fans alike.)
			const bool bFront = K == 1 || (K == 2 && Before > 0.5f);
			const float Shown = bFront ? Before : 1.f - Before;
			if (Shown < 0.03f)
			{
				continue;
			}
			FWowCard P;
			P.Kind = EWowCard::Struck;
			P.Facing = bFront ? EWowFacing::Eye : EWowFacing::Stand;
			P.Axis = K == 2 ? Around(Jet, 24.0) : Jet;
			P.At = At + Normal * (bFront ? 5.0 : 0.5);
			P.Life = static_cast<float>(I.DustLife * Between(0.75, 1.0));
			P.Wide = Big * static_cast<float>(Between(1.05, 1.4)) * (K == 2 ? 0.7f : 1.f);
			P.WideTo = P.Wide * 1.12f;
			P.Velocity = Jet * 14.0;
			P.Drag = 1.6f;
			P.Wind = 0.3f;
			P.Gravity = 6.f;
			P.From = P.To = Tone;
			P.From.A = P.To.A = static_cast<float>(FMath::Min(1.0, I.DustAmount * 1.1)) * Shown;
			P.FadeOut = 0.8f;
			P.FilmFrom = bFront ? 0.508f : 0.f;
			P.FilmTo = P.FilmFrom + 0.492f;
			P.Pace = 0.53f;
			P.Roll = bFront ? static_cast<float>(Between(0.0, 6.28)) : 0.f;
			P.Soft = bFront ? 3.f : 5.f;
			Cards->Add(P);
		}
		const int32 N = I.DustSize > 0.6 ? 2 : 1;
		for (int32 K = 0; K < N; ++K)
		{
			FWowCard C;
			C.Kind = EWowCard::Puff;
			C.At = At + Normal * 6.0;
			C.Velocity = Around(Jet, 28.0) * (I.DustSize * Between(90.0, 210.0));
			C.Drag = 4.2f;
			C.Wind = 0.75f;
			C.Gravity = 9.f;
			C.Life = static_cast<float>(I.DustLife * Between(1.0, 1.6));
			C.Wide = static_cast<float>(I.DustSize * 16.0) / PuffFills;
			C.WideTo = static_cast<float>(I.DustSize * Between(52.0, 82.0)) / PuffFills;
			C.Grow = 0.42f;
			C.From = C.To = Tone;
			C.From.A = C.To.A = static_cast<float>(I.DustAmount * 0.26);
			C.FadeIn = 0.22f;
			C.FadeOut = 0.9f;
			C.Roll = static_cast<float>(Between(0.0, 6.28));
			C.Spin = static_cast<float>(Between(-0.6, 0.6));
			C.FilmFrom = 0.3f;
			C.Soft = 14.f;
			Cards->Add(C);
		}
	}
	FHitResult Under;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowChipFloor), false);
	const FVector Out = At + Normal * 30.0;
	const bool bFloor = I.Chips > 0 && GetWorld()->LineTraceSingleByObjectType(Under, Out, Out - FVector(0.0, 0.0, 600.0),
		FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
	for (int32 K = 0; K < I.Chips; ++K)
	{
		FWowCard C;
		C.Kind = EWowCard::Bits;
		const uint32 R = static_cast<uint32>(Rng.Next());
		C.Cell = static_cast<uint8>(I.ChipKind == Wow::Fx::Chip::Stone ? R % 7 : I.ChipKind == Wow::Fx::Chip::Splinter ? 7 + R % 4 : I.ChipKind == Wow::Fx::Chip::Shard ? 11 + R % 2 : 13);
		C.At = At + Normal * 2.0;
		C.Velocity = Around(Jet, 48.0) * Between(140.0, 520.0);
		C.Gravity = 981.f;
		C.Drag = 0.5f;
		C.Life = static_cast<float>(Between(0.9, 2.6));
		const double Few = Rng.Unit();
		C.Wide = C.WideTo = static_cast<float>(I.ChipSize * 100.0 * (0.5 + 1.7 * Few * Few * Few));
		C.From = C.To = ToColour(I.ChipTint) * static_cast<float>(FMath::Lerp(0.75f, 1.1f, Pale) * Between(0.75, 1.1));
		C.From.A = C.To.A = 1.f;
		C.FadeOut = 0.15f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Spin = static_cast<float>(Between(-22.0, 22.0));
		C.Gain = C.GainTo = I.ChipKind == Wow::Fx::Chip::Shard || I.ChipKind == Wow::Fx::Chip::Drop ? 0.9f : 0.08f;
		C.Soft = 0.5f;
		C.Land = EWowLand::Bounce;
		C.Floor = bFloor ? static_cast<float>(Under.ImpactPoint.Z + C.Wide * 0.3) : -1.e9f;
		Cards->Add(C);
	}
	for (int32 K = 0; K < I.Sparks; ++K)
	{
		FWowCard C;
		C.Kind = EWowCard::Streak;
		C.Facing = EWowFacing::Flown;
		C.At = At + Normal * 1.5;
		const double Speed = Between(260.0, 1050.0);
		C.Velocity = Around((Normal + Off * 1.2).GetSafeNormal(1e-6, Normal), 52.0) * Speed;
		C.Gravity = 700.f;
		C.Drag = 2.4f;
		C.Life = static_cast<float>(Between(0.1, 0.42));
		C.Wide = C.WideTo = static_cast<float>(Between(0.7, 1.3));
		C.Tall = static_cast<float>(Speed * 0.021 / C.Wide);
		C.From = FLinearColor(1.f, 0.78f, 0.42f, 1.f);
		C.To = FLinearColor(1.f, 0.36f, 0.1f, 1.f);
		C.FadeOut = 0.4f;
		C.Gain = 90.f;
		C.GainTo = 22.f;
		C.Soft = 1.f;
		Cards->Add(C);
	}
	if (What == Wow::Fx::Surface::Metal)
	{
		FWowCard G;
		G.Kind = EWowCard::Glow;
		G.At = At + Normal * 2.0;
		G.Life = 0.05f;
		G.Wide = G.WideTo = 13.f;
		G.From = G.To = FLinearColor(1.f, 0.7f, 0.38f, 1.f);
		G.Gain = 34.f;
		G.Soft = 2.f;
		Cards->Add(G);
		Light(At + Normal * 8.0, 5.f, 0.05, 2.5);
	}
	if (bHole && I.Hole())
	{
		const int32 Cell = I.HoleFirst + static_cast<int32>(Rng.Next() % static_cast<uint64>(I.HoleCount));
		// A flat hit on a hard wall digs a groove along its way, not a pit.
		const bool bHard = What == Wow::Fx::Surface::Concrete || What == Wow::Fx::Surface::Limestone || What == Wow::Fx::Surface::Plaster || What == Wow::Fx::Surface::Tile || What == Wow::Fx::Surface::Mud;
		const bool bGraze = bHard && FMath::Abs(Into) < 0.34;
		FLinearColor Mark = ToColour(I.HoleTint) * FMath::Lerp(0.72f, 1.12f, Pale);
		Mark.A = static_cast<float>((bGraze ? 14 + static_cast<int32>(Rng.Next() % 2) : Cell) + 0.5) / 16.f;
		double Roll = Rng.Unit() * 360.0;
		// Up the picture (against the decal's Z) lies the wood's grain, and a groove's way.
		if (bGraze || What == Wow::Fx::Surface::Wood)
		{
			const FVector Up = bGraze ? FVector::VectorPlaneProject(Way, Normal).GetSafeNormal(1e-6, FVector::UpVector) : FVector::UpVector;
			const FTransform Flat((-Normal).Rotation());
			const FVector In = Flat.InverseTransformVectorNoScale(Up);
			Roll = FMath::RadiansToDegrees(FMath::Atan2(-In.Y, In.Z));
		}
		UDecalComponent* D = Decal(Set->Look("Hole"), At, Normal, I.HoleSize * Between(0.82, 1.22) * (bGraze ? 1.35 : 1.0), 0.07, Mark, 0.f, 0.f, Roll);
		if (D)
		{
			D->SetSortOrder(3);
		}
		Keep(Holes, HoleRing, D);
	}
}

void UWowFxSubsystem::Dust(const FVector& At, double Strength, const FVector& Carried)
{
	if (Strength <= 0.0 || !Cards)
	{
		return;
	}
	FVector Camera;
	if (Ear(Camera) && FVector::Dist(Camera, At) > 6000.0)
	{
		return;
	}
	// Wet ground gives none.
	const float Dry = 1.f - FMath::Clamp(static_cast<float>(ShownWet) * 1.6f, 0.f, 1.f);
	if (Dry < 0.05f)
	{
		return;
	}
	const Wow::Fx::Puff D = Wow::Fx::Dust(Strength, WowConvert::DirToRules(Carried / 100.0), WowConvert::DirToRules(Wind));
	const FVector Flat(Carried.X, Carried.Y, 0.0);
	const FVector Way = (FVector::UpVector + Flat.GetSafeNormal() * 0.22).GetSafeNormal();
	for (int32 K = 0; K < D.Count; ++K)
	{
		FVector V = Around(Way, D.Spread);
		V.Z = FMath::Abs(V.Z) * (1.0 - D.Flat);
		FWowCard C;
		C.At = At + FVector(0.0, 0.0, 4.0) + Flat * 0.03;
		C.Velocity = V * (Between(D.SpeedMin, D.SpeedMax) * 100.0) + Flat * 0.12;
		C.Drag = 2.2f;
		C.Wind = 0.6f;
		C.Gravity = -4.f;
		C.Life = static_cast<float>(D.Life * Between(0.7, 1.2));
		C.Wide = static_cast<float>(D.Size * 30.0) / PuffFills;
		C.WideTo = static_cast<float>(D.Size * Between(90.0, 150.0)) / PuffFills;
		C.From = C.To = FLinearColor(0.68f, 0.55f, 0.4f, static_cast<float>(D.From.A) * 0.55f * Dry);
		C.FadeIn = 0.08f;
		C.FadeOut = 0.9f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Spin = static_cast<float>(Between(-0.5, 0.5));
		C.FilmFrom = 0.25f;
		C.Soft = 18.f;
		Cards->Add(C);
	}
}
