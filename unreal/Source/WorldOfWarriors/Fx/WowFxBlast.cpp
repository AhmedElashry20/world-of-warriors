// Grenades: the burst of a frag, the flash of a stun grenade, and the smoke's cloud, which stands exactly
// where the rules say no one sees through (Wow::Throwables::SmokeRadiusAt).
#include "Fx/WowFxSubsystem.h"

#include "Camera/PlayerCameraManager.h"
#include "Components/DecalComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxEye.h"
#include "Fx/WowFxSet.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
	constexpr double CloudFades = 2.6;  // seconds it thins away over, once the rules see through it
}

void UWowFxSubsystem::Burst(int32 Kind, const FVector& Where)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || !Host)
	{
		return;
	}
	if (Kind == Wow::Throwables::Smoke)
	{
		FCloud C;
		C.At = Where;
		C.Born = World->GetTimeSeconds();
		C.Drift = Wind * 100.0 * 0.35;
		C.Seed = static_cast<float>(Between(0.0, 7.0));
		Clouds.Add(C);
		return;
	}
	if (Kind == Wow::Throwables::Flash)
	{
		// White, hard and over at once; a little smoke stays.
		Light(Where + FVector(0.0, 0.0, 40.0), 9000.f, 0.16, 30.0, FLinearColor(0.93f, 0.96f, 1.f));
		if (!Cards)
		{
			return;
		}
		FWowCard G;
		G.Kind = EWowCard::Glow;
		G.At = Where + FVector(0.0, 0.0, 12.0);
		G.Life = 0.12f;
		G.Wide = 260.f;
		G.WideTo = 420.f;
		G.From = G.To = FLinearColor(0.95f, 0.97f, 1.f, 1.f);
		G.Gain = 900.f;
		G.Soft = 30.f;
		Cards->Add(G);
		for (int32 I = 0; I < 14; ++I)
		{
			FWowCard S;
			S.Kind = EWowCard::Streak;
			S.Facing = EWowFacing::Flown;
			S.At = Where;
			const double Speed = Between(500.0, 1600.0);
			S.Velocity = Around(FVector::UpVector, 100.0) * Speed;
			S.Gravity = 600.f;
			S.Drag = 4.f;
			S.Life = static_cast<float>(Between(0.12, 0.35));
			S.Wide = S.WideTo = 1.4f;
			S.Tall = static_cast<float>(Speed * 0.02 / 1.4);
			S.From = S.To = FLinearColor(1.f, 0.95f, 0.85f, 1.f);
			S.Gain = 160.f;
			S.GainTo = 40.f;
			Cards->Add(S);
		}
		for (int32 I = 0; I < 4; ++I)
		{
			FWowCard C;
			C.At = Where + FVector(0.0, 0.0, 15.0);
			C.Velocity = Around(FVector::UpVector, 75.0) * Between(80.0, 220.0);
			C.Drag = 3.f;
			C.Wind = 0.9f;
			C.Gravity = -10.f;
			C.Life = static_cast<float>(Between(2.0, 3.2));
			C.Wide = 40.f;
			C.WideTo = static_cast<float>(Between(150.0, 220.0));
			C.From = C.To = FLinearColor(0.72f, 0.72f, 0.72f, 0.42f);
			C.FadeOut = 0.9f;
			C.FilmFrom = 0.1f;
			C.Roll = static_cast<float>(Between(0.0, 6.28));
			C.Soft = 40.f;
			Cards->Add(C);
		}
		return;
	}
	if (Kind == Wow::Throwables::Frag)
	{
		Frag(Where);
	}
}

void UWowFxSubsystem::Frag(const FVector& Where)
{
	UWorld* World = GetWorld();
	LastBlast = Where;
	LastBlastAt = World->GetTimeSeconds();
	FVector Camera;
	const double Far = Ear(Camera) ? FVector::Dist(Camera, Where) / 100.0 : 0.0;
	if (const APlayerController* PC = World->GetFirstPlayerController(); PC && PC->PlayerCameraManager)
	{
		if (UWowFxEye* Shakes = Cast<UWowFxEye>(PC->PlayerCameraManager->FindCameraModifierByClass(UWowFxEye::StaticClass())))
		{
			Shakes->Jolt(static_cast<float>(Wow::Fx::BlastShake(Far)));
		}
	}
	Light(Where + FVector(0.0, 0.0, 70.0), 7000.f, 0.13, 26.0, FLinearColor(1.f, 0.72f, 0.42f));
	Light(Where + FVector(0.0, 0.0, 160.0), 500.f, 0.75, 14.0, FLinearColor(1.f, 0.42f, 0.13f));
	if (!Set || !Cards)
	{
		return;
	}
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowBlastFx), false);
	FHitResult Ground;
	const bool bGround = World->LineTraceSingleByObjectType(Ground, Where + FVector(0.0, 0.0, 50.0), Where - FVector(0.0, 0.0, 250.0), Statics, Params);
	const FVector Foot = bGround ? Ground.ImpactPoint : Where;
	const FVector N = bGround ? Ground.ImpactNormal : FVector::UpVector;
	float Pale = 0.7f;
	const Wow::Fx::Impact Stuff = Wow::Fx::ImpactFor(bGround ? SurfaceAt(Ground, Pale) : Wow::Fx::Surface::Sand);
	const FLinearColor Earth(static_cast<float>(Stuff.Dust.R), static_cast<float>(Stuff.Dust.G), static_cast<float>(Stuff.Dust.B), 1.f);

	// The flash, a hand's breadth of a second.
	FWowCard G;
	G.Kind = EWowCard::Glow;
	G.At = Foot + N * 60.0;
	G.Life = static_cast<float>(Wow::Fx::BlastFlashTime);
	G.Wide = 380.f;
	G.WideTo = 620.f;
	G.From = G.To = FLinearColor(1.f, 0.76f, 0.44f, 1.f);
	G.Gain = 420.f;
	G.GainTo = 40.f;
	G.Soft = 60.f;
	Cards->Add(G);
	// Fire, soot and dust: the film.
	FWowCard B;
	B.Kind = EWowCard::Blast;
	B.Facing = EWowFacing::Stand;
	B.At = Foot - N * 10.0;
	B.Life = static_cast<float>(Wow::Fx::BlastTime);
	B.Wide = B.WideTo = static_cast<float>(Wow::Fx::BlastHigh * 100.0);
	B.Velocity = FVector::ZeroVector;
	B.Wind = 0.3f;
	B.Drag = 0.25f;
	B.From = Earth;
	B.From.A = 1.f;
	B.To = B.From;
	B.FadeOut = 0.62f;
	B.Pace = 0.6f;
	B.Gain = 1.f;
	B.GainTo = 1.f;
	B.Soft = 50.f;
	Cards->Add(B);
	// Spikes of earth thrown out with the splinters.
	for (int32 I = 0; I < 9; ++I)
	{
		FWowCard P;
		P.Kind = EWowCard::Struck;
		P.Facing = EWowFacing::Stand;
		P.Axis = Around(N, 68.0);
		P.At = Foot + P.Axis * 20.0;
		P.Velocity = P.Axis * 120.0;
		P.Drag = 1.6f;
		P.Gravity = 60.f;
		P.Life = static_cast<float>(Between(0.7, 1.4));
		P.Wide = static_cast<float>(Between(380.0, 700.0));
		P.WideTo = P.Wide * 1.2f;
		P.From = Earth * static_cast<float>(Between(0.45, 0.8));
		P.From.A = 0.95f;
		P.To = Earth;
		P.To.A = 0.8f;
		P.FadeOut = 0.8f;
		P.FilmFrom = 0.f;
		P.FilmTo = 0.492f;
		P.Pace = 0.53f;
		P.Soft = 20.f;
		Cards->Add(P);
	}
	// Dust rolling out along the ground.
	for (int32 I = 0; I < 13; ++I)
	{
		const double A = (I + Between(-0.4, 0.4)) / 13.0 * 2.0 * UE_DOUBLE_PI;
		const FVector Out = FVector::VectorPlaneProject(FVector(FMath::Cos(A), FMath::Sin(A), 0.0), N).GetSafeNormal();
		FWowCard C;
		C.At = Foot + Out * 60.0 + N * 35.0;
		C.Velocity = Out * Between(620.0, 1050.0);
		C.Drag = 2.5f;
		C.Wind = 0.8f;
		C.Gravity = -3.f;
		C.Life = static_cast<float>(Between(2.4, 4.2));
		C.Wide = 90.f;
		C.WideTo = static_cast<float>(Between(330.0, 520.0));
		C.Grow = 0.45f;
		C.Tall = 0.72f;
		C.From = Earth;
		C.From.A = 0.62f;
		C.To = C.From;
		C.FadeIn = 0.03f;
		C.FadeOut = 0.92f;
		C.FilmFrom = 0.08f;
		C.Roll = static_cast<float>(Between(-0.5, 0.5));
		C.Spin = static_cast<float>(Between(-0.25, 0.25));
		C.Soft = 60.f;
		Cards->Add(C);
	}
	// Its smoke goes off down the wind after the fire is out.
	for (int32 I = 0; I < 7; ++I)
	{
		FWowCard C;
		C.At = Foot + FVector(Between(-90.0, 90.0), Between(-90.0, 90.0), Between(150.0, 520.0));
		C.Velocity = FVector(0.0, 0.0, Between(40.0, 90.0));
		C.Drag = 0.5f;
		C.Wind = 0.9f;
		C.Gravity = -12.f;
		C.Delay = static_cast<float>(Between(0.7, 1.6));
		C.Life = static_cast<float>(Between(7.0, 11.0));
		C.Wide = static_cast<float>(Between(180.0, 280.0));
		C.WideTo = C.Wide * 3.f;
		C.Grow = 0.8f;
		C.From = FLinearColor(0.32f, 0.29f, 0.25f, 0.34f);
		C.To = FLinearColor(0.46f, 0.42f, 0.36f, 0.2f);
		C.FadeIn = 0.18f;
		C.FadeOut = 0.75f;
		C.FilmFrom = 0.12f;
		C.FilmTo = 0.9f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Spin = static_cast<float>(Between(-0.12, 0.12));
		C.Soft = 80.f;
		Cards->Add(C);
	}
	// Splinters: white hot for a blink.
	for (int32 I = 0; I < 34; ++I)
	{
		FWowCard S;
		S.Kind = EWowCard::Streak;
		S.Facing = EWowFacing::Flown;
		S.At = Foot + N * 30.0;
		const double Speed = Between(1200.0, 4200.0);
		S.Velocity = Around(N, 88.0) * Speed;
		S.Gravity = 700.f;
		S.Drag = 3.2f;
		S.Life = static_cast<float>(Between(0.12, 0.5));
		S.Wide = S.WideTo = static_cast<float>(Between(1.2, 2.4));
		S.Tall = static_cast<float>(Speed * 0.018 / S.Wide);
		S.From = FLinearColor(1.f, 0.75f, 0.4f, 1.f);
		S.To = FLinearColor(1.f, 0.35f, 0.1f, 1.f);
		S.FadeOut = 0.5f;
		S.Gain = 120.f;
		S.GainTo = 20.f;
		Cards->Add(S);
	}
	// Earth and stones thrown up, falling back.
	for (int32 I = 0; I < 46; ++I)
	{
		FWowCard C;
		C.Kind = EWowCard::Bits;
		C.Cell = static_cast<uint8>(Rng.Next() % 7);
		C.At = Foot + N * 15.0;
		C.Velocity = Around(N, 62.0) * Between(350.0, 1350.0);
		C.Gravity = 981.f;
		C.Drag = 0.35f;
		C.Life = static_cast<float>(Between(1.6, 4.0));
		const double Few = Rng.Unit();
		C.Wide = C.WideTo = static_cast<float>(1.0 + 6.0 * Few * Few * Few);
		C.From = Earth * static_cast<float>(Between(0.3, 0.65));
		C.From.A = 1.f;
		C.To = C.From;
		C.FadeOut = 0.1f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Spin = static_cast<float>(Between(-14.0, 14.0));
		C.Gain = C.GainTo = 0.05f;
		C.Soft = 0.5f;
		C.Land = EWowLand::Bounce;
		C.Floor = static_cast<float>(Foot.Z + C.Wide * 0.3);
		Cards->Add(C);
	}
	// The walls round it shed their dust.
	for (int32 I = 0; I < 10; ++I)
	{
		const double A = I / 10.0 * 2.0 * UE_DOUBLE_PI;
		FHitResult Wall;
		const FVector From = Foot + FVector(0.0, 0.0, Between(60.0, 260.0));
		if (!World->LineTraceSingleByObjectType(Wall, From, From + FVector(FMath::Cos(A), FMath::Sin(A), 0.12) * 700.0, Statics, Params) || Wall.ImpactNormal.Z > 0.5)
		{
			continue;
		}
		float Light = 0.7f;
		const Wow::Fx::Impact Of = Wow::Fx::ImpactFor(SurfaceAt(Wall, Light));
		FWowCard C;
		C.At = Wall.ImpactPoint + Wall.ImpactNormal * 25.0;
		C.Velocity = Wall.ImpactNormal * Between(60.0, 160.0);
		C.Drag = 1.8f;
		C.Wind = 0.6f;
		C.Gravity = 22.f;
		C.Delay = static_cast<float>(Wall.Distance / 34000.0);
		C.Life = static_cast<float>(Between(2.0, 3.6));
		C.Wide = 70.f;
		C.WideTo = static_cast<float>(Between(210.0, 330.0));
		C.From = C.To = FLinearColor(static_cast<float>(Of.Dust.R), static_cast<float>(Of.Dust.G), static_cast<float>(Of.Dust.B), 0.45f);
		C.FadeIn = 0.06f;
		C.FadeOut = 0.9f;
		C.FilmFrom = 0.1f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Soft = 45.f;
		Cards->Add(C);
	}
	// The mark on the ground under it: dark for half its time, then fading.
	if (bGround)
	{
		const float Life = static_cast<float>(Wow::Fx::ScorchTime);
		const FLinearColor Mark(1.f, 0.92f, 0.82f, 1.f);
		UDecalComponent* D = Decal(Set->Look("Scorch"), Foot, N, Wow::Fx::ScorchSize, 0.5, Mark, Life, Life * 0.5f, Rng.Unit() * 360.0);
		if (D)
		{
			D->SetSortOrder(2);
		}
		Keep(Scorches, ScorchRing, D);
	}
}

void UWowFxSubsystem::StepClouds(float DeltaTime)
{
	const double Now = GetWorld()->GetTimeSeconds();
	Clouds.RemoveAll([Now](const FCloud& C) { return Now - C.Born > Wow::Throwables::SmokeTime + CloudFades; });
	UStaticMesh* Box = Set->Shape("Box");
	UMaterialInterface* Look = Set->Look("Cloud");
	if (!Box || !Look)
	{
		return;
	}
	for (int32 I = 0; I < FMath::Max(Clouds.Num(), CloudBodies.Num()); ++I)
	{
		if (I >= Clouds.Num())
		{
			CloudBodies[I]->SetVisibility(false);
			continue;
		}
		if (I >= CloudBodies.Num())
		{
			UStaticMeshComponent* B = NewObject<UStaticMeshComponent>(Host);
			B->SetupAttachment(Host->GetRootComponent());
			B->SetMobility(EComponentMobility::Movable);
			B->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			B->SetCastShadow(false);
			B->SetStaticMesh(Box);
			B->RegisterComponent();
			CloudLooks.Add(B->CreateDynamicMaterialInstance(0, Look));
			CloudBodies.Add(B);
		}
		FCloud& C = Clouds[I];
		const double Age = Now - C.Born;
		// The rules' own sphere: what stands behind it no one sees, so that is what is opaque.
		const double R = Wow::Throwables::SmokeRadiusAt(FMath::Min(Age, Wow::Throwables::SmokeTime - 0.001)) * 100.0;
		const FVector Mid = C.At + FVector(0.0, 0.0, Wow::Throwables::SmokeHeight * 100.0);
		// The wind and its own heat move the smoke through the cloud, not the cloud.
		C.Slid += (C.Drift + FVector(0.0, 0.0, 22.0)) * DeltaTime;
		const float Thin = static_cast<float>(1.0 - FMath::Clamp((Age - Wow::Throwables::SmokeTime) / CloudFades, 0.0, 1.0));
		UStaticMeshComponent* B = CloudBodies[I];
		// Its thin skirt lies wider on the ground than what hides a man, and a tail of it goes off down the wind: how far, in radii.
		const FVector Way = C.Drift.GetSafeNormal2D(1e-6, FVector(0.6, 0.8, 0.0));
		const double Tail = FMath::GetMappedRangeValueClamped(FVector2D(20.0, 260.0), FVector2D(1.6, 4.2), C.Drift.Size2D()) * FMath::Clamp(Age / 7.0, 0.15, 1.0);
		// (The box the shader marches through: FxCloud has the same.)
		B->SetWorldLocation(Mid + (Way * Tail * 0.5 + FVector(0.0, 0.0, 0.55)) * R);
		B->SetWorldScale3D(FVector(2.3 + Tail * 0.5 * FMath::Abs(Way.X), 2.3 + Tail * 0.5 * FMath::Abs(Way.Y), 1.95) * R * 2.0 / 100.0);
		B->SetVisibility(true);
		if (UMaterialInstanceDynamic* M = CloudLooks[I])
		{
			M->SetVectorParameterValue(TEXT("Ball"), FLinearColor(static_cast<float>(Mid.X), static_cast<float>(Mid.Y), static_cast<float>(Mid.Z), static_cast<float>(R)));
			M->SetVectorParameterValue(TEXT("Drift"), FLinearColor(FVector(C.Slid)));
			M->SetVectorParameterValue(TEXT("Lee"), FLinearColor(static_cast<float>(Way.X), static_cast<float>(Way.Y), static_cast<float>(Tail), 0.f));
			M->SetScalarParameterValue(TEXT("Seed"), C.Seed);
			M->SetScalarParameterValue(TEXT("Thin"), Thin * Thin);
		}
		// Shreds of it go off down the wind.
		if (Cards && Age < Wow::Throwables::SmokeTime && Rng.Unit() < DeltaTime * 5.0)
		{
			const FVector Down = (C.Drift.GetSafeNormal2D() + Around(FVector::UpVector, 90.0) * 0.8).GetSafeNormal(1e-6, FVector::UpVector);
			FWowCard P;
			P.At = Mid + Down * R * 0.85;
			P.Velocity = Down * 60.0;
			P.Drag = 1.2f;
			P.Wind = 0.8f;
			P.Gravity = -14.f;
			P.Life = static_cast<float>(Between(2.0, 3.4));
			P.Wide = static_cast<float>(R * 0.5);
			P.WideTo = static_cast<float>(R * 1.3);
			P.From = P.To = FLinearColor(0.8f, 0.8f, 0.79f, 0.17f);
			P.FadeIn = 0.25f;
			P.FadeOut = 0.7f;
			P.FilmFrom = 0.55f;
			P.Roll = static_cast<float>(Between(0.0, 6.28));
			P.Soft = 60.f;
			Cards->Add(P);
		}
	}
}
