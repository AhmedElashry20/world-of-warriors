// Blood, and what a hurt man sees. Restrained: a short mist, dark drops that fall and leave their marks,
// a stain on the clothes, a pool that spreads slowly and dries. wow.Blood 0 draws none of it.
#include "Fx/WowFxSubsystem.h"

#include "Camera/PlayerCameraManager.h"
#include "Combat/WowMedView.h"
#include "Components/DecalComponent.h"
#include "Components/PostProcessComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/DirectionalLight.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxEye.h"
#include "Fx/WowFxSet.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Player/WowCharacter.h"
#include "Survival/WowVitalsComponent.h"

static TAutoConsoleVariable<int32> CVarWowBlood(TEXT("wow.Blood"), 1,
	TEXT("1: blood is drawn (mist, drops, stains, pools, at the view's edges when hurt). 0: none of it."), ECVF_Scalability);

namespace
{
	// The blood sheet's cells (Tools/make_fx.py): wall spatters, drops on the ground, pools, stains in
	// cloth, smears, fine mist.
	enum : int32 { Spatters = 0, Drops = 4, PoolCells = 8, ClothCells = 10, SmearCells = 12 };

	// What the blood materials read from the decal's colour (FxBlood in Shaders/WowFx.ush).
	FLinearColor BloodMark(int32 Cell, float Share, float Dry, float Plain)
	{
		return FLinearColor((Cell + 0.5f) / 16.f, Share, Dry, Plain);
	}
}

bool UWowFxSubsystem::Bleeds() const
{
	return CVarWowBlood.GetValueOnGameThread() != 0;
}

void UWowFxSubsystem::Hit(const AWowCharacter* Who, const FVector& Where, const FVector& Direction, float Amount, bool bKilled)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || !Set || !Cards)
	{
		return;
	}
	const double Now = World->GetTimeSeconds();
	const FVector Way = Direction.GetSafeNormal(1e-6, FVector::ForwardVector);
	if (Who)
	{
		FSoldierNow& Him = Soldiers.FindOrAdd(Who);
		// Told by the volley and by the soldier himself: once is enough. (Two rounds are never this near
		// each other in both time and place; a shotgun's pellets are drawn apart by their places.)
		if (Now - Him.LastHit < 0.35 && FVector::Dist(Him.LastHitAt, Where) < 3.0)
		{
			return;
		}
		Him.LastHit = Now;
		Him.LastHitAt = Where;
	}
	const AWowCharacter* Me = Mine();
	const bool bMe = Who && Who == Me;
	if (bMe)
	{
		// From which side, in his own view.
		const FRotator Looks = Me->GetControlRotation();
		const FVector From = -Way;
		HurtNow.Struck(Amount, FVector::DotProduct(From, FRotationMatrix(FRotator(0.0, Looks.Yaw, 0.0)).GetUnitAxis(EAxis::Y)),
			FVector::DotProduct(From, FRotator(0.0, Looks.Yaw, 0.0).Vector()));
	}
	FVector Camera;
	const double Far = Ear(Camera) ? FVector::Dist(Camera, Where) / 100.0 : 0.0;
	if (Far > MarksWithin)
	{
		return;
	}
	PlayAt(TCHAR_TO_UTF8(*FString::Printf(TEXT("impact_flesh_%d"), static_cast<int32>(Rng.Next() % 2) + 1)), Where, -2.0);
	// The bullet beats dust out of the clothes, blood or none.
	FWowCard Lint;
	Lint.At = Where - Way * 4.0;
	Lint.Velocity = -Way * 90.0;
	Lint.Drag = 5.f;
	Lint.Wind = 0.6f;
	Lint.Life = 0.8f;
	Lint.Wide = 12.f;
	Lint.WideTo = 52.f;
	Lint.From = Lint.To = FLinearColor(0.42f, 0.37f, 0.3f, 0.2f);
	Lint.FadeOut = 0.9f;
	Lint.FilmFrom = 0.15f;
	Lint.Roll = static_cast<float>(Between(0.0, 6.28));
	if (!bMe)
	{
		Cards->Add(Lint);
	}
	if (!Bleeds())
	{
		return;
	}
	const Wow::Fx::Wound W = Wow::Fx::WoundFor(Amount, bKilled);
	// Out of his own chest it would be drawn in his own eye: only what falls to the ground.
	const float Seen = bMe ? 0.f : 1.f;
	if (!bMe)
	{
		// What is too fine to follow drop by drop is a film: out along the bullet's way, and less of it back
		// out of the entry. Seen along its way it is another: a burst round the hole.
		const double Facing = Ear(Camera) ? FMath::Abs(Way.Dot((Camera - Where).GetSafeNormal())) : 0.0;
		const bool bAlong = Facing > 0.8;
		for (int32 K = 0; K < 3; ++K)
		{
			const bool bBack = K == 2;
			const FVector Out = Around(bBack ? -Way : Way, bBack ? 16.0 : 9.0);
			FWowCard M;
			M.Kind = EWowCard::Gush;
			M.Facing = bAlong ? EWowFacing::Eye : EWowFacing::Stand;
			M.Axis = Out;
			M.At = Where + Way * (bBack ? -3.0 : 15.0 - 4.0 * K);
			M.Velocity = Out * (bBack ? 30.0 : 90.0);
			M.Drag = 5.f;
			M.Wind = 0.35f;
			M.Gravity = 130.f;
			M.Life = static_cast<float>(W.MistLife * (bBack ? 0.7 : Between(0.95, 1.2)));
			M.Wide = M.WideTo = static_cast<float>(W.Mist * 100.0 * (bBack ? 0.75 : K == 0 ? Between(1.7, 2.1) : Between(1.0, 1.4)));
			M.From = FLinearColor(0.085f, 0.0022f, 0.0018f, 1.f);
			M.To = FLinearColor(0.07f, 0.0018f, 0.0015f, 1.f);
			M.FadeOut = 0.45f;
			M.FilmFrom = bAlong ? 0.52f : 0.02f;
			M.FilmTo = M.FilmFrom + 0.46f;
			M.Pace = 0.65f;
			M.Roll = bAlong ? static_cast<float>(Between(0.0, 6.28)) : 0.f;
			M.Soft = 4.f;
			Cards->Add(M);
		}
	}
	// The drops: heavier, thrown on along the way and a few back; they fall and stain.
	for (int32 K = 0; K < W.Drops + W.BackDrops; ++K)
	{
		const bool bBack = K >= W.Drops;
		FWowCard D;
		D.Kind = EWowCard::Bits;
		D.Facing = EWowFacing::Flown;
		D.Cell = static_cast<uint8>(13 + Rng.Next() % 3);
		D.At = Where + Way * (bBack ? -6.0 : 22.0 * Seen);
		D.Velocity = Around(bBack ? -Way : (Way + FVector(0.0, 0.0, 0.12)).GetSafeNormal(), bBack ? 40.0 : 30.0) * (W.Speed * 100.0 * Between(0.25, 1.0) * (bBack ? 0.5 : 1.0));
		D.Gravity = 981.f;
		D.Drag = 0.6f;
		D.Life = 3.f;
		const double Big = Rng.Unit();
		D.Wide = D.WideTo = static_cast<float>(0.32 + 0.85 * Big * Big);
		D.Tall = 1.7f;
		D.From = D.To = FLinearColor(0.075f, 0.0022f, 0.0018f, 1.f);
		D.FadeOut = 0.f;
		D.Gain = D.GainTo = 1.f;
		D.Soft = 0.4f;
		D.Land = EWowLand::Stain;
		Cards->Add(D);
	}
	// A wall close behind him takes the spatter.
	if (W.Spatter > 0.0)
	{
		FHitResult Wall;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowSpatter), false, Who);
		const FVector Out = (Way + FVector(0.0, 0.0, -0.08)).GetSafeNormal();
		if (World->LineTraceSingleByObjectType(Wall, Where, Where + Out * (Wow::Fx::SpatterWithin * 100.0),
				FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
		{
			const double Off = FVector::Dist(Where, Wall.ImpactPoint) / 100.0;
			const double Size = W.Spatter * (0.95 + 0.5 * Off);
			const int32 Cell = Spatters + static_cast<int32>(Rng.Next() % 4);
			const float Plain = static_cast<float>(FMath::Lerp(1.0, 0.7, Off / Wow::Fx::SpatterWithin));
			const bool bWall = FMath::Abs(Wall.ImpactNormal.Z) < 0.6;
			UDecalComponent* D = Decal(Set->Look("Blood"), Wall.ImpactPoint, Wall.ImpactNormal, Size, 0.12, BloodMark(Cell, 0.3f, 0.f, Plain), 120.f, 90.f,
				bWall ? Between(-14.0, 14.0) : Between(0.0, 360.0));
			Keep(Stains, StainRing, D);
			if (D)
			{
				D->SetSortOrder(5);
				Marks.Add({D, BloodMark(Cell, 1.f, 0.f, Plain), Now, 5.0, 0.95f, false});
			}
		}
	}
	if (Who && !bMe)
	{
		OnBodyOf(Who, Where, Way, Amount, true);
		// (Through him: a rifle's round at least.)
		if (Amount > 22.f)
		{
			OnBodyOf(Who, Where + Way * 24.0, -Way, Amount * 1.3f, false);
		}
	}
}

void UWowFxSubsystem::OnBodyOf(const AWowCharacter* Who, const FVector& Where, const FVector& Direction, float Amount, bool bEntry)
{
	USkeletalMeshComponent* Body = Who ? Who->GetMesh() : nullptr;
	UMaterialInterface* Look = Set->Look("BloodCloth");
	if (!Body || !Body->GetSkeletalMeshAsset() || !Look)
	{
		return;
	}
	// On the bone nearest the wound, so that it goes where the cloth goes; as thin as the limb, so
	// that it does not paint the ground beside him.
	FVector BoneAt;
	const FName Bone = Body->FindClosestBone(Where, &BoneAt, 0.f, false);
	if (Bone.IsNone())
	{
		return;
	}
	// (The server's hit is on the rules' own figure: brought to where the cloth is.)
	const FVector Off = Where - BoneAt;
	const FVector At = BoneAt + FVector::VectorPlaneProject(Off, Direction).GetClampedToMaxSize(9.0);
	const float Size = FMath::Clamp(11.f + 0.24f * Amount, 11.f, 24.f) * static_cast<float>(Between(0.85, 1.15));
	UDecalComponent* D = NewObject<UDecalComponent>(Host);
	D->bAllowAnyoneToDestroyMe = true;
	D->SetDecalMaterial(Look);
	D->DecalSize = FVector(15.0, Size * 0.5, Size * 0.5);
	D->SetUsingAbsoluteScale(true);
	D->SetupAttachment(Body, Bone);
	D->RegisterComponent();
	FRotator Facing = Direction.Rotation();
	Facing.Roll = Between(-25.0, 25.0);
	D->SetWorldLocationAndRotation(At - Direction * 3.0, Facing);
	D->SetFadeScreenSize(0.001f);
	D->SetSortOrder(6);
	const int32 Cell = ClothCells + static_cast<int32>(Rng.Next() % 2);
	D->SetDecalColor(BloodMark(Cell, 0.3f, 0.f, 1.f));
	Body->SetReceivesDecals(true);
	Keep(Clothes, ClothRing, D);
	// It soaks out through the cloth for some seconds.
	Marks.Add({D, BloodMark(Cell, 1.f, 0.f, 1.f), GetWorld()->GetTimeSeconds(), bEntry ? 7.0 : 5.0, bEntry ? 0.72f : 0.92f, false});
}

void UWowFxSubsystem::Stain(const FVector& At, const FVector& Normal, const FVector& Flew, float Size)
{
	if (!Set || !Bleeds())
	{
		return;
	}
	// A drop's mark: several times its own size, more the harder it struck.
	const double Hard = FMath::Clamp(Flew.Size() / 600.0, 0.3, 1.4);
	const double Wide = Size * 0.01 * Between(5.0, 8.0) * (0.7 + 0.5 * Hard);
	const int32 Cell = Drops + static_cast<int32>(Rng.Next() % 4);
	UDecalComponent* D = Decal(Set->Look("Blood"), At, Normal, FMath::Clamp(Wide, 0.018, 0.12), 0.05, BloodMark(Cell, 0.9f, 0.f, 1.f), 100.f, 70.f, Rng.Unit() * 360.0);
	if (D)
	{
		D->SetSortOrder(4);
		D->SetFadeScreenSize(0.004f);
	}
	Keep(Stains, StainRing, D);
	if (D)
	{
		Marks.Add({D, BloodMark(Cell, 1.f, 0.f, 1.f), GetWorld()->GetTimeSeconds(), 0.0, 0.95f, false});
	}
}

void UWowFxSubsystem::StepDown(const AWowCharacter* Who, FSoldierNow& Him, float DeltaTime)
{
	if (!Who->IsKnocked())
	{
		Him.DownFor = 0.0;
		Him.bDownPool = false;
		Him.Trail = FVector::ZeroVector;
		return;
	}
	Him.DownFor += DeltaTime;
	// (Once he is down on it.)
	if (Him.DownFor < 0.9 || !Bleeds() || !Set->Look("Blood"))
	{
		return;
	}
	const FVector Under = UWowMedView::WoundOf(Who);
	const bool bFirst = Him.Trail.IsZero();
	const FVector Way = (Under - Him.Trail).GetSafeNormal2D();
	const double Gone = bFirst ? 0.0 : FVector::Dist2D(Under, Him.Trail);
	const bool bStill = Who->GetVelocity().Size2D() < 12.0;
	const bool bGathers = bStill && !Him.bDownPool && Him.DownFor > 1.3;
	if (bFirst || Gone > 400.0)
	{
		Him.Trail = Under;
	}
	if (!bGathers && (bFirst || Gone < 26.0 || Gone > 400.0))
	{
		return;
	}
	FHitResult Hit;
	const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowDown), false, Who);
	if (!GetWorld()->LineTraceSingleByObjectType(Hit, Under + FVector(0.0, 0.0, 30.0), Under - FVector(0.0, 0.0, 150.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
	{
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	if (bGathers)
	{
		// Where he stays it gathers, less than under a dead man.
		Him.bDownPool = true;
		const int32 Cell = PoolCells + static_cast<int32>(Rng.Next() % 2);
		UDecalComponent* D = Decal(Set->Look("Blood"), Hit.ImpactPoint, Hit.ImpactNormal, Wow::Fx::DownPoolSize * Between(0.9, 1.1), 0.16,
			BloodMark(Cell, 0.02f, 0.f, 1.f), 0.f, 0.f, Rng.Unit() * 360.0);
		if (D)
		{
			D->SetSortOrder(4);
			Marks.Add({D, BloodMark(Cell, 1.f, 0.f, 1.f), Now, Wow::Fx::PoolTime * 0.5, 0.93f, true});
		}
		Keep(Pools, PoolRing, D);
		return;
	}
	// Dragged after him as he goes.
	Him.Trail = Under;
	Him.bDownPool = false;
	const int32 Cell = SmearCells + static_cast<int32>(Rng.Next() % 2);
	// (Thin: streaks with the ground between them.)
	const float Thick = static_cast<float>(Between(0.56, 0.70));
	const FLinearColor Mark = BloodMark(Cell, Thick, 0.f, static_cast<float>(Between(0.8, 1.0)));
	UDecalComponent* D = Decal(Set->Look("Blood"), Hit.ImpactPoint - Way * (Gone * 0.5), Hit.ImpactNormal, Between(0.42, 0.52), 0.12, Mark, 100.f, 70.f, 0.0);
	if (D)
	{
		D->SetWorldRotation(FRotationMatrix::MakeFromXY(-Hit.ImpactNormal, Way).Rotator());
		D->SetSortOrder(4);
		Marks.Add({D, Mark, Now, 0.0, Thick, false});
	}
	Keep(Stains, StainRing, D);
}

void UWowFxSubsystem::StepWounded(float DeltaTime)
{
	UWorld* World = GetWorld();
	const double Now = World->GetTimeSeconds();
	FVector Camera;
	const bool bCamera = Ear(Camera);
	for (auto It = Soldiers.CreateIterator(); It; ++It)
	{
		if (!It->Key.IsValid())
		{
			It.RemoveCurrent();
		}
	}
	const AWowCharacter* Me = Mine();
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const AWowCharacter* C = *It;
		FSoldierNow& Him = Soldiers.FindOrAdd(C);
		const UWowVitalsComponent* V = C->GetVitals();
		const float Most = V ? FMath::Max(1.f, V->GetMaxHealth()) : 100.f;
		const float Health = V ? V->GetHealth() : 100.f;
		// Hurt by what no bullet's word came of (a blast, a fall, hunger's end).
		if (C == Me && Him.Health >= 0.f && Health < Him.Health - 2.f && Now - Him.LastHit > 0.3)
		{
			double Right = 0.0, Ahead = 0.0;
			if (Now - LastBlastAt < 0.6)
			{
				const FRotator Looks(0.0, C->GetControlRotation().Yaw, 0.0);
				const FVector From = (LastBlast - C->GetActorLocation()).GetSafeNormal2D();
				Right = From.Dot(FRotationMatrix(Looks).GetUnitAxis(EAxis::Y));
				Ahead = From.Dot(Looks.Vector());
			}
			HurtNow.Struck(Him.Health - Health, Right, Ahead);
		}
		Him.Health = Health;
		if (!C->IsAlive())
		{
			Him.bDead = true;
			Him.DeadFor += DeltaTime;
			// The pool, once he lies still: from under where he bled.
			if (!Him.bPooled && Him.DeadFor > 1.4 && Bleeds() && Set->Look("Blood") && C->GetMesh()
				&& (Him.DeadFor > 3.5 || C->GetMesh()->GetComponentVelocity().Size() < 25.0))
			{
				Him.bPooled = true;
				FVector From = C->GetMesh()->Bounds.Origin;
				for (const TCHAR* Bone : {TEXT("spine_02"), TEXT("spine2"), TEXT("Spine2"), TEXT("Spine1"), TEXT("spine_01"), TEXT("pelvis"), TEXT("Hips")})
				{
					if (C->GetMesh()->GetBoneIndex(FName(Bone)) != INDEX_NONE)
					{
						From = C->GetMesh()->GetBoneLocation(FName(Bone));
						break;
					}
				}
				FHitResult Hit;
				FCollisionQueryParams Params(SCENE_QUERY_STAT(WowPool), false, C);
				if (World->LineTraceSingleByObjectType(Hit, From + FVector(0.0, 0.0, 30.0), From - FVector(0.0, 0.0, 200.0),
						FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
				{
					const int32 Cell = PoolCells + static_cast<int32>(Rng.Next() % 2);
					UDecalComponent* D = Decal(Set->Look("Blood"), Hit.ImpactPoint, Hit.ImpactNormal, Wow::Fx::PoolSize * Between(0.85, 1.15), 0.16,
						BloodMark(Cell, 0.02f, 0.f, 1.f), 0.f, 0.f, Rng.Unit() * 360.0);
					if (D)
					{
						D->SetSortOrder(4);
						Marks.Add({D, BloodMark(Cell, 1.f, 0.f, 1.f), Now, Wow::Fx::PoolTime, 0.93f, true});
					}
					Keep(Pools, PoolRing, D);
				}
			}
			continue;
		}
		if (Him.bDead)
		{
			Him = FSoldierNow();  // (up again: a new body in the same skin)
			Him.Health = Health;
		}
		if (bCamera && FVector::Dist(Camera, C->GetActorLocation()) < MarksWithin * 100.0)
		{
			StepDown(C, Him, DeltaTime);
		}
		// A wounded man drips.
		const double Every = C->IsKnocked() ? 0.0 : Wow::Fx::DripEvery(Health / Most, C->GetVelocity().Size() / 100.0);
		if (Every <= 0.0 || !Bleeds() || !Cards || !bCamera || FVector::Dist(Camera, C->GetActorLocation()) > 4000.0)
		{
			continue;
		}
		Him.DripLeft -= DeltaTime;
		if (Him.DripLeft > 0.0)
		{
			continue;
		}
		Him.DripLeft = Every * Between(0.6, 1.4);
		const FVector Side = C->GetActorRightVector() * Between(-16.0, 16.0) + C->GetActorForwardVector() * Between(2.0, 14.0);
		FWowCard D;
		D.Kind = EWowCard::Bits;
		D.Facing = EWowFacing::Flown;
		D.Cell = 14;
		D.At = C->GetActorLocation() + Side + FVector(0.0, 0.0, Between(-30.0, 10.0));
		D.Velocity = C->GetVelocity() * 0.8 - FVector(0.0, 0.0, 30.0);
		D.Gravity = 981.f;
		D.Life = 2.f;
		D.Wide = D.WideTo = static_cast<float>(Between(0.45, 0.85));
		D.Tall = 1.6f;
		D.From = D.To = FLinearColor(0.075f, 0.0022f, 0.0018f, 1.f);
		D.FadeOut = 0.f;
		D.Gain = D.GainTo = 1.f;
		D.Soft = 0.4f;
		D.Land = EWowLand::Stain;
		Cards->Add(D);
	}
}

void UWowFxSubsystem::StepMarks(float DeltaTime)
{
	// Ten times a second: blood is slow.
	MarksLeft -= DeltaTime;
	if (MarksLeft > 0.0)
	{
		return;
	}
	MarksLeft = 0.1;
	const double Now = GetWorld()->GetTimeSeconds();
	for (int32 I = Marks.Num() - 1; I >= 0; --I)
	{
		FMark& M = Marks[I];
		UDecalComponent* D = M.On.Get();
		if (!D)
		{
			Marks.RemoveAtSwap(I);
			continue;
		}
		const double Age = Now - M.Born;
		const double Share = M.bPool ? Wow::Fx::PoolShare(Age) : M.Spreads > 0.0 ? 0.3 + 0.7 * (1.0 - FMath::Square(1.0 - FMath::Clamp(Age / M.Spreads, 0.0, 1.0))) : 1.0;
		const double Dry = Wow::Fx::Dryness(Age * (M.bPool ? 1.0 : 1.9));
		FLinearColor C = M.Look;
		C.G = static_cast<float>(Share) * M.Most;
		C.B = static_cast<float>(Dry);
		if (M.bPool && Age > 150.0)
		{
			C.A = static_cast<float>(FMath::Clamp(1.0 - (Age - 150.0) / 30.0, 0.0, 1.0));
			if (C.A <= 0.f)
			{
				D->DestroyComponent();
				Marks.RemoveAtSwap(I);
				continue;
			}
		}
		D->SetDecalColor(C);
		if (Dry >= 1.0 && Share >= 1.0 && !M.bPool)
		{
			Marks.RemoveAtSwap(I);
		}
	}
}

void UWowFxSubsystem::StepView(float DeltaTime)
{
	UWorld* World = GetWorld();
	APlayerController* PC = World->GetFirstPlayerController();
	const AWowCharacter* Me = Mine();
	if (!PC || !PC->PlayerCameraManager || !Host)
	{
		return;
	}
	UWowFxEye* Shakes = Cast<UWowFxEye>(PC->PlayerCameraManager->FindCameraModifierByClass(UWowFxEye::StaticClass()));
	if (!Shakes)
	{
		Shakes = Cast<UWowFxEye>(PC->PlayerCameraManager->AddNewCameraModifier(UWowFxEye::StaticClass()));
	}
	if (HurtWho.Get() != Me)
	{
		// Another body: a clear eye. (While there is none, what the dead man saw stays.)
		if (Me)
		{
			HurtNow.Clear();
		}
		HurtWho = Me;
	}
	const bool bInBody = Me && PC->GetViewTarget() == Me;
	const UWowVitalsComponent* V = Me ? Me->GetVitals() : nullptr;
	const double Health = V ? V->GetHealth() / FMath::Max(1.f, V->GetMaxHealth()) : 1.0;
	HurtNow.Step(DeltaTime, Health, Me && !Me->IsAlive());
	if (Shakes)
	{
		Shakes->Fall(bInBody && !Me->IsAlive() ? Me : nullptr);
	}
	if (HurtNow.bBeat && bInBody)
	{
		if (USoundBase* Beat = Set->Sound("heartbeat"))
		{
			UGameplayStatics::PlaySound2D(World, Beat, static_cast<float>(0.35 + 0.65 * HurtNow.Beat), 1.f, 0.f, nullptr, nullptr, false);
		}
	}
	const double Wet = bInBody ? FMath::Clamp(ShownRain, 0.0, 1.0) * EyeOpen : 0.0;
	// The air over hot ground swims at noon, far off and low.
	const double Heat = SunLight.IsValid() && NightShare() <= 0.f
		? FMath::Clamp((-SunLight->GetActorForwardVector().Z - 0.72) / 0.2, 0.0, 1.0) * (1.0 - FMath::Clamp(FMath::Max(ShownWet, ShownDust) * 3.0, 0.0, 1.0)) : 0.0;
	const bool bShow = bInBody && (HurtNow.Any() || Wet > 0.02 || Heat > 0.05);
	if (!ViewPost)
	{
		UMaterialInterface* Look = Set->Look("View");
		if (!bShow || !Look)
		{
			return;
		}
		ViewLook = UMaterialInstanceDynamic::Create(Look, Host);
		ViewPost = NewObject<UPostProcessComponent>(Host);
		ViewPost->SetupAttachment(Host->GetRootComponent());
		ViewPost->bUnbound = true;
		ViewPost->Priority = 5.f;
		ViewPost->Settings.AddBlendable(ViewLook, 1.f);
		ViewPost->RegisterComponent();
	}
	// (Off altogether while there is nothing to see: it costs nothing then.)
	ViewPost->bEnabled = bShow;
	if (!bShow)
	{
		return;
	}
	const float Red = Bleeds() ? 1.f : 0.f;
	ViewLook->SetVectorParameterValue(TEXT("Hurt"), FLinearColor(static_cast<float>(HurtNow.Left), static_cast<float>(HurtNow.RightSide), static_cast<float>(HurtNow.Top), static_cast<float>(HurtNow.Bottom)));
	ViewLook->SetVectorParameterValue(TEXT("State"), FLinearColor(static_cast<float>(HurtNow.Grey), static_cast<float>(HurtNow.Blur), static_cast<float>(HurtNow.Beat), static_cast<float>(HurtNow.Dark)));
	ViewLook->SetVectorParameterValue(TEXT("Lens"), FLinearColor(static_cast<float>(Wet), static_cast<float>(FMath::Fmod(World->GetTimeSeconds(), 600.0)), Red, static_cast<float>(Heat)));
}
