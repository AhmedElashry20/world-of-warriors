#include "World/WowPlane.h"

#include "Audio/WowSoundSet.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Components/BoxComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Player/WowChute.h"
#include "Player/WowFaceComponent.h"
#include "Player/WowLookComponent.h"
#include "Player/WowMovementComponent.h"
#include "World/WowOpSet.h"

using namespace Wow::Drop;

namespace
{
	// The engines (the plane's space, cm: forward, right, up), as Tools/make_plane.py builds them, and
	// the wing's half span that flexes.
	const FVector Hubs[4] = {FVector(465.0, -495.0, 345.0), FVector(465.0, 495.0, 345.0), FVector(435.0, -1000.0, 372.0), FVector(435.0, 1000.0, 372.0)};
	constexpr double HalfSpan = 2020.0;
	constexpr double RootHalf = 215.0;
	// The jump lights and the hold's lamps (cm).
	const FVector JumpLampAt(-520.0, 0.0, 225.0);
	constexpr float HoldGlow = 1.3f;      // candela
	constexpr double SoundSpeed = 340.0;  // m/s
	constexpr int32 CloudCount = 30;
	constexpr int32 DustCount = 26;
	constexpr double DustLives = 5.2;     // seconds a puff the propellers raise is seen
	constexpr double FarUnder = 5700.0;   // the far desert under the strip (cm)
	constexpr float HallGlow = 7.f;       // candela, each of the hall's lamps
	constexpr double LeafOpens = 112.0;   // degrees

	double Lift(double Y, double Tip)
	{
		const double K = FMath::Max(0.0, (FMath::Abs(Y) - RootHalf) / (HalfSpan - RootHalf));
		return Tip * K * K;
	}

	float Soft(double A, double B, double X)
	{
		return static_cast<float>(FMath::SmoothStep(A, B, X));
	}
}

const FName AWowPlane::ChiefTag(TEXT("Chief"));

AWowPlane::AWowPlane()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.TickGroup = TG_PrePhysics;
	bReplicates = true;
	bAlwaysRelevant = true;
	// (Its place comes from the times, not from replicated movement.)
	SetReplicateMovement(false);
	// (What the riders stand on, to the engine: it takes only a thing with a body for a floor, so this one
	// has one, which nothing ever meets.)
	Base = CreateDefaultSubobject<UBoxComponent>(TEXT("Base"));
	Base->SetMobility(EComponentMobility::Movable);
	Base->SetBoxExtent(FVector(10.0));
	Base->SetCollisionObjectType(ECC_WorldDynamic);
	Base->SetCollisionResponseToAllChannels(ECR_Ignore);
	Base->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
	Base->SetGenerateOverlapEvents(false);
	Base->SetCanEverAffectNavigation(false);
	RootComponent = Base;
}

void AWowPlane::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPlane, Sortie);
}

AWowPlane* AWowPlane::In(const UWorld* World)
{
	// (The last round's may still be on its way out of sight.)
	AWowPlane* Going = nullptr;
	if (World)
	{
		for (TActorIterator<AWowPlane> It(const_cast<UWorld*>(World)); It; ++It)
		{
			if (!It->IsActorBeingDestroyed())
			{
				if (It->Leg() != ELeg::Gone)
				{
					return *It;
				}
				Going = *It;
			}
		}
	}
	return Going;
}

// ---- Where it is ---------------------------------------------------------------------------

void AWowPlane::Prepare(const Flight& F, const FVector& StripAt, float StripYaw)
{
	Sortie = FWowSortie();
	Sortie.From = WowConvert::ToUnreal(F.From);
	Sortie.Velocity = WowConvert::DirToUnreal(F.Velocity) * 100.0;
	Sortie.Duration = static_cast<float>(F.Duration);
	Sortie.Turn = static_cast<float>(F.Turn);
	Sortie.Strip = StripAt;
	Sortie.StripYaw = StripYaw;
	StepClock(0.f);
	Sortie.BoardAt = Clock;
	Sortie.GoAt = Clock + Talk::GoAfter();
	Seats.Empty();
	Left.Empty();
	Orders.Empty();
	NextSeat = 0;
	SetActorTransform(PlaceNow());
}

double AWowPlane::Roll()
{
	Sortie.RollAt = Clock;
	return Clock + RollTime + Approach;
}

void AWowPlane::OnRep_Sortie()
{
	StepClock(0.f);
	SetActorTransform(PlaceNow());
}

void AWowPlane::StepClock(float DeltaSeconds)
{
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	const double Told = GS ? GS->GetServerWorldTimeSeconds() : (GetWorld() ? GetWorld()->GetTimeSeconds() : 0.0);
	Clock += DeltaSeconds;
	if (HasAuthority() || !bClock || FMath::Abs(Told - Clock) > 0.4)
	{
		Clock = Told;
		bClock = true;
		return;
	}
	Clock += (Told - Clock) * FMath::Min(1.0, 1.5 * DeltaSeconds);
}

Flight AWowPlane::FlightOf() const
{
	Flight F;
	F.From = WowConvert::ToRules(Sortie.From);
	F.Velocity = WowConvert::DirToRules(Sortie.Velocity / 100.0);
	F.Duration = Sortie.Duration;
	F.Turn = Sortie.Turn;
	return F;
}

double AWowPlane::Seconds() const
{
	return Sortie.RollAt > 0.0 ? Clock - Sortie.RollAt - RollTime - Approach : -1e6;
}

double AWowPlane::Share() const
{
	return Sortie.Duration > 0.f && Sortie.RollAt > 0.0 ? Seconds() / Sortie.Duration : -1.0;
}

AWowPlane::ELeg AWowPlane::Leg() const
{
	if (Sortie.RollAt <= 0.0)
	{
		return ELeg::Board;
	}
	const double S = Seconds();
	return S < -Approach ? ELeg::Roll : (S < Sortie.Duration + FlyOff ? ELeg::Fly : ELeg::Gone);
}

Hold::State AWowPlane::Hold() const
{
	Hold::State S;
	if (Sortie.RollAt <= 0.0)
	{
		S.Ramp = Hold::RampDown;
		S.bApron = true;
		return S;
	}
	const double T = Seconds();
	if (T < -Approach)
	{
		// Up it comes as they roll.
		S.Ramp = FMath::Lerp(Hold::RampDown, Hold::RampShut, static_cast<double>(Soft(0.0, 2.6, Clock - Sortie.RollAt)));
		return S;
	}
	const double Open = DoorAt(T, Sortie.Duration);
	S.Ramp = FMath::Lerp(Hold::RampShut, 0.0, Open);
	S.bOut = T >= 0.0 && T <= Sortie.Duration + 0.5;
	return S;
}

FTransform AWowPlane::PlaceNow() const
{
	if (Sortie.RollAt <= 0.0 || Seconds() < -Approach)
	{
		const double T = Sortie.RollAt > 0.0 ? Clock - Sortie.RollAt : 0.0;
		const FRotator Way(0.0, Sortie.StripYaw, 0.0);
		// (On its wheels it rocks a little with the engines, more as it gathers speed.)
		// (Who stands in the hall is told his place from the plane's own space: at idle next to nothing.)
		const double Rock = T > 0.0 ? FMath::Lerp(0.004, 0.12, FMath::Min(T / 3.0, 1.0)) : 0.004;
		const FRotator Turned(FMath::RadiansToDegrees(RollPitch(T)) + Rock * FMath::Sin(Clock * 6.1), Sortie.StripYaw, Rock * FMath::Sin(Clock * 4.3 + 1.0));
		return FTransform(Turned, Sortie.Strip + Way.Vector() * (RollMetres(T) * 100.0) + FVector(0.0, 0.0, RollClimb(T) * 100.0 + (T > 0.0 ? FMath::Sin(Clock * 17.0) * 0.8 : 0.0)));
	}
	const PlanePose P = FlightOf().PoseAt(Seconds());
	return FTransform(FRotator(FMath::RadiansToDegrees(P.Pitch), WowConvert::YawToUnreal(P.Yaw), FMath::RadiansToDegrees(P.Roll)), WowConvert::ToUnreal(P.At));
}

FVector AWowPlane::GoingAt() const
{
	if (Leg() == ELeg::Fly)
	{
		return WowConvert::DirToUnreal(FlightOf().PoseAt(Seconds()).Velocity) * 100.0;
	}
	return FVector::ZeroVector;
}

Wow::Vec3 AWowPlane::ToHold(const FVector& World) const
{
	return WowConvert::ToRules(GetActorTransform().InverseTransformPositionNoScale(World));
}

FVector AWowPlane::FromHold(const Wow::Vec3& Local) const
{
	return GetActorTransform().TransformPositionNoScale(WowConvert::ToUnreal(Local));
}

// ---- Who is aboard -------------------------------------------------------------------------

int32 AWowPlane::SeatOf(const AWowCharacter* Who)
{
	if (const int32* Has = Seats.Find(Who))
	{
		return *Has;
	}
	// From the ramp forward, so the hold fills where the light is, both sides alike.
	const int32 Row = NextSeat / 2;
	const int32 Side = NextSeat % 2;
	const int32 From = FMath::Max(0, Hold::SeatsASide - 3 - Row);
	++NextSeat;
	return Seats.Add(Who, From * 2 + Side);
}

int32 AWowPlane::OrderOf(const AWowCharacter* Who)
{
	const int32* Has = Orders.Find(Who);
	return Has ? *Has : Orders.Add(Who, Orders.Num());
}

bool AWowPlane::AllAboard(bool bPlayers) const
{
	bool bAny = false;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		if (!It->IsAlive() || !It->GetController() || (bPlayers && !It->IsPlayerControlled()))
		{
			continue;
		}
		bAny = true;
		if (It->DropPhase() == Phase::Plane && ToHold(It->GetActorLocation()).Z > Hold::Hinge - 0.4)
		{
			return false;
		}
	}
	return bAny;
}

void AWowPlane::MoveOut()
{
	Sortie.GoAt = FMath::Min(Sortie.GoAt, Clock);
}

Talk::Line AWowPlane::Says(double& Into) const
{
	Into = 0.0;
	// (Not told by BoardAt: a match's first round boards at nought.)
	return Sortie.Duration > 0.f ? Talk::LineAt(Clock - Sortie.BoardAt, Sortie.GoAt - Sortie.BoardAt, Into) : Talk::Nothing;
}

int32 AWowPlane::Job() const
{
	// (Told by the flight itself, so every machine hears the same.)
	return static_cast<int32>((FMath::Abs(FMath::RoundToInt64(Sortie.From.X / 100.0)) + FMath::Abs(FMath::RoundToInt64(Sortie.From.Y / 100.0))) % Talk::Jobs);
}

FVector AWowPlane::OnStrip(const Wow::Vec3& Local) const
{
	return Sortie.Strip + FRotator(0.0, Sortie.StripYaw, 0.0).RotateVector(WowConvert::ToUnreal(Local));
}

double AWowPlane::BotFaces(const AWowCharacter* Bot) const
{
	const double Ahead = GetActorRotation().Yaw;
	if (Leg() == ELeg::Board && !IsTold() && ToHold(Bot->GetActorLocation()).Z < Hold::HallFront - 0.5)
	{
		return (OnStrip(Hold::Chief()) - Bot->GetActorLocation()).Rotation().Yaw;
	}
	return Ahead + (Leg() == ELeg::Fly ? 180.0 : 0.0);
}

double AWowPlane::JumpShareOf(int32 Seat) const
{
	return BotJumpShare(static_cast<uint64>(Seat) * 977u + static_cast<uint64>(FMath::Abs(Sortie.From.X)));
}

double AWowPlane::GoesAt(const AWowCharacter* Bot, int32 Seat) const
{
	const AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	const AWowCharacter* Lead = Mode && Bot ? Mode->BotLead(Bot->GetController()) : nullptr;
	Wow::Vec2 Want;
	if (!Lead && Mode && Bot && Sortie.Duration > 0.f && Mode->BotLands(Bot->GetController(), Want))
	{
		// Where the way passes nearest to the place he goes for, a little before it; his four one after the other.
		const double Fast = FMath::Max(100.0, Sortie.Velocity.Size2D());
		const double Near = FVector::DotProduct(WowConvert::GroundToUnreal(Want, Sortie.From.Z) - Sortie.From, Sortie.Velocity.GetSafeNormal2D());
		return FMath::Clamp((Near - 7000.0) / Fast / Sortie.Duration, 0.03, 0.9) + 0.3 * (Seat % 4) / Sortie.Duration;
	}
	if (!Lead)
	{
		return JumpShareOf(Seat);
	}
	// A player's own men jump after him, one at a time; he stays to the end, and so do they.
	const double* Gone = Left.Find(Lead);
	return Gone ? *Gone + (0.5 + 0.35 * (Seat % 4)) / FMath::Max(1.0, Sortie.Duration) : 0.985;
}

FVector AWowPlane::BotWish(AWowCharacter* Bot, bool& bLeap, bool& bHurry)
{
	bLeap = bHurry = false;
	const float Half = Bot->GetSimpleCollisionHalfHeight();
	const Wow::Vec3 At = ToHold(Bot->GetActorLocation() - FVector(0.0, 0.0, Half));
	const int32 Mine = SeatOf(Bot);
	const Wow::Vec3 Seat = Hold::Seat(Mine);
	const double T = Seconds();
	Wow::Vec3 To = Seat;
	double Fast = 1.0;
	const int32 Order = OrderOf(Bot);
	const bool bGoes = Leg() == ELeg::Board && Clock > Sortie.GoAt + 0.6 + 0.35 * (Order / 2);
	if (Leg() == ELeg::Board && At.Z > Hold::HallFront - 0.5)
	{
		// Out of the hall by its door, the front row first.
		if (Clock - Sortie.BoardAt < 1.5 + 0.45 * (Order / 4) + 0.12 * (Order % 4))
		{
			return FVector::ZeroVector;
		}
		const bool bBeside = std::fabs(At.X) > Hold::DoorHalf - 0.45;
		To = {Order % 2 == 0 ? -0.5 : 0.5, 0.0, Hold::HallFront + (bBeside && At.Z > Hold::HallFront + 0.8 ? 0.7 : -1.4)};
		bHurry = true;
	}
	else if (Leg() == ELeg::Board && !bGoes && At.Z > Hold::Hinge)
	{
		// Round the commander, to hear him.
		To = Hold::Muster(Order);
		bHurry = std::hypot(To.X - At.X, To.Z - At.Z) > 1.6;
	}
	else if (T > -DoorLead + 0.6 + 0.07 * (Mine % 9))
	{
		// On their feet as the ramp goes down: in file by who leaves first, two abreast.
		int32 Ahead = 0;
		for (const TPair<TWeakObjectPtr<const AWowCharacter>, int32>& Other : Seats)
		{
			const AWowCharacter* O = Other.Key.Get();
			if (O && O != Bot && O->DropPhase() == Phase::Plane && !O->IsPlayerControlled() && GoesAt(O, Other.Value) < GoesAt(Bot, Mine))
			{
				++Ahead;
			}
		}
		To = {Mine % 2 == 0 ? -0.38 : 0.38, 0.0, Hold::Hinge - 0.7 - 0.55 * Ahead};
		if (Share() >= GoesAt(Bot, Mine))
		{
			bLeap = true;
			return FVector::ZeroVector;
		}
	}
	else if (At.Z > Hold::Hinge - 0.2)
	{
		// Round the commander and to the ramp's middle, and up it.
		const double Foot = Hold::Hinge + Hold::RampLong;
		To = {Mine % 2 == 0 ? -0.45 : 0.45, 0.0, At.Z > Foot + 0.4 && std::fabs(At.X) > 0.9 ? Foot + 0.3 : Hold::Hinge - 1.0};
		if (const Wow::Vec3 Him = Hold::Chief(); At.Z > Him.Z - 0.3)
		{
			To = {(At.X < 0.0 ? -1.0 : 1.0) * FMath::Clamp(std::fabs(At.X), 1.2, 1.9), 0.0, Him.Z - 0.9};
		}
		bHurry = At.Z > Foot + 0.5;
	}
	else if (std::fabs(At.Z - Seat.Z) > 0.22)
	{
		To = {Mine % 2 == 0 ? -0.4 : 0.4, 0.0, Seat.Z};
	}
	else
	{
		Fast = 0.6;
	}
	const FVector Way(-(To.Z - At.Z), To.X - At.X, 0.0);
	const double Far = Way.Size();
	if (Far < 0.06)
	{
		return FVector::ZeroVector;
	}
	const FRotator Facing(0.0, GetActorRotation().Yaw, 0.0);
	return Facing.RotateVector(Way / Far) * (Fast * FMath::Clamp(Far / 0.35, 0.15, 1.0));
}

// ---- Each frame ----------------------------------------------------------------------------

void AWowPlane::BeginPlay()
{
	Super::BeginPlay();
	StepClock(0.f);
}

void AWowPlane::EndPlay(const EEndPlayReason::Type Reason)
{
	if (bCountryAway)
	{
		ShowCountry(true);
	}
	if (IsValid(Chief))
	{
		Chief->Destroy();
	}
	if (Fade > 0.f)
	{
		Fade = 0.f;
		if (APlayerController* PC = GetWorld() ? GetWorld()->GetFirstPlayerController() : nullptr; PC && PC->PlayerCameraManager)
		{
			PC->PlayerCameraManager->SetManualCameraFade(0.f, FLinearColor::Black, false);
		}
	}
	Super::EndPlay(Reason);
}

void AWowPlane::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	StepClock(DeltaSeconds);
	if (Sortie.BoardAt <= 0.0 && Sortie.Duration <= 0.f)
	{
		return;
	}
	SetActorTransform(PlaceNow());
	if (HasAuthority() && Share() > 0.0)
	{
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			if (It->IsPlayerControlled() && It->DropPhase() != Phase::Plane && !Left.Contains(*It))
			{
				Left.Add(*It, Share());
			}
		}
	}
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	if (!bBuilt)
	{
		Build();
	}
	Look(DeltaSeconds);
	StepHall();
	StepChief();
	Listen(DeltaSeconds);
	StepFade(DeltaSeconds);
}

// ---- What is seen --------------------------------------------------------------------------

UStaticMeshComponent* AWowPlane::Part(const TCHAR* Mesh, USceneComponent* On, const FVector& At)
{
	UStaticMesh* M = Set ? Set->Mesh(Mesh) : nullptr;
	if (!M)
	{
		return nullptr;
	}
	UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(this);
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(M);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCanEverAffectNavigation(false);
	C->SetupAttachment(On);
	C->SetRelativeLocation(At);
	C->RegisterComponent();
	return C;
}

void AWowPlane::Build()
{
	bBuilt = true;
	Set = UWowOpSet::Get();
	if (!Set)
	{
		return;
	}
	UStaticMeshComponent* Hull = Part(TEXT("hull"), Base);
	UStaticMeshComponent* Room = Part(TEXT("hold"), Base);
	Ramp = Part(TEXT("ramp"), Base, FVector(-Hold::Hinge * 100.0, 0.0, 0.0));
	// (Hung at its far end, under the tail.)
	Door = Part(TEXT("door"), Base, FVector(-1150.0, 0.0, 262.0));
	Gear = Part(TEXT("gear"), Base);
	for (const FVector& Hub : Hubs)
	{
		if (UStaticMeshComponent* P = Part(TEXT("prop"), Base, Hub))
		{
			Props.Add(P);
		}
		if (UStaticMeshComponent* D = Part(TEXT("disc"), Base, Hub))
		{
			D->SetCastShadow(false);
			Discs.Add(D);
		}
		if (UStaticMeshComponent* H = Part(TEXT("heat"), Base, Hub + FVector(-330.0, 0.0, -40.0)))
		{
			H->SetCastShadow(false);
			Heat.Add(H);
		}
	}
	for (const TCHAR* Name : {TEXT("flap_l"), TEXT("flap_r")})
	{
		if (UStaticMeshComponent* F = Part(Name, Base, FVector(-175.0, 0.0, 330.0)))
		{
			Flaps.Add(F);
		}
	}
	Strip = Part(TEXT("strip"), Base);
	if (Strip)
	{
		Strip->SetUsingAbsoluteLocation(true);
		Strip->SetUsingAbsoluteRotation(true);
		Strip->SetWorldLocationAndRotation(Sortie.Strip - FVector(0.0, 0.0, Hold::Sill * 100.0), FRotator(0.0, Sortie.StripYaw, 0.0));
	}
	Hall = Part(TEXT("hall"), Base);
	if (Hall)
	{
		Hall->SetUsingAbsoluteLocation(true);
		Hall->SetUsingAbsoluteRotation(true);
		Hall->SetWorldLocationAndRotation(OnStrip({0.0, -Hold::Sill, 0.0}), FRotator(0.0, Sortie.StripYaw, 0.0));
		for (const double Side : {-1.0, 1.0})
		{
			if (UStaticMeshComponent* L = Part(TEXT("hall_leaf"), Hall, WowConvert::ToUnreal(Wow::Vec3{Side * Hold::DoorHalf, 0.0, Hold::HallFront})))
			{
				Leaves.Add(L);
			}
		}
	}
	// The skin that flexes and the lamps that blink have materials of their own.
	const auto Own = [](UStaticMeshComponent* C, const TCHAR* Slot) -> UMaterialInstanceDynamic*
	{
		const int32 I = C ? C->GetMaterialIndex(FName(Slot)) : INDEX_NONE;
		return I != INDEX_NONE ? C->CreateDynamicMaterialInstance(I) : nullptr;
	};
	for (UStaticMeshComponent* C : TArray<UStaticMeshComponent*>{Hull, Flaps.IsValidIndex(0) ? Flaps[0] : nullptr, Flaps.IsValidIndex(1) ? Flaps[1] : nullptr})
	{
		for (const TCHAR* Slot : {TEXT("paint"), TEXT("metal"), TEXT("dark"), TEXT("nav_red"), TEXT("nav_green"), TEXT("strobe")})
		{
			if (UMaterialInstanceDynamic* M = Own(C, Slot))
			{
				Skins.Add(M);
				if (FCString::Strcmp(Slot, TEXT("strobe")) == 0)
				{
					Strobes = M;
				}
			}
		}
	}
	RedLamp = Own(Room, TEXT("lamp_red"));
	GreenLamp = Own(Room, TEXT("lamp_green"));
	const auto Bulb = [this](const FVector& At, const FLinearColor& Colour, float Candela, float Reach)
	{
		UPointLightComponent* L = NewObject<UPointLightComponent>(this);
		L->SetMobility(EComponentMobility::Movable);
		L->SetupAttachment(Base);
		L->SetRelativeLocation(At);
		L->IntensityUnits = ELightUnits::Candelas;
		L->SetIntensity(Candela);
		L->SetLightColor(Colour);
		L->SetAttenuationRadius(Reach);
		L->SetSourceRadius(6.f);
		L->SetCastShadows(false);
		L->RegisterComponent();
		return L;
	};
	// Dim tungsten along the roof, and the jump lamp over the ramp.
	for (const double X : {480.0, 130.0, -220.0})
	{
		HoldLights.Add(Bulb(FVector(X, 0.0, 218.0), FLinearColor(1.f, 0.72f, 0.46f), HoldGlow, 520.f));
	}
	if (Hall)
	{
		// The tubes over them, and the lamp over the door.
		for (const Wow::Vec3& At : {Wow::Vec3{0.0, 2.7, 30.2}, Wow::Vec3{0.0, 2.7, 36.4}, Wow::Vec3{0.0, 2.75, 26.5}})
		{
			UPointLightComponent* L = Bulb(FVector::ZeroVector, FLinearColor(1.f, 0.88f, 0.72f), At.Z < Hold::HallFront ? 0.6f * HallGlow : HallGlow, 1100.f);
			L->AttachToComponent(Hall, FAttachmentTransformRules::KeepRelativeTransform);
			L->SetRelativeLocation(WowConvert::ToUnreal(At));
			L->SetSourceRadius(20.f);
			HallLights.Add(L);
		}
	}
	JumpLight = Bulb(JumpLampAt - FVector(-20.0, 0.0, 10.0), FLinearColor(1.f, 0.06f, 0.03f), 0.f, 700.f);
	Beacon = Bulb(FVector(-1230.0, 0.0, 1010.0), FLinearColor(1.f, 0.05f, 0.03f), 0.f, 900.f);

	// The desert on to the horizon: what the map has round its city ends within sight from up there. A
	// little under the map's own ground, which hides it from the streets. A map with hills and a sea of its
	// own keeps them from the air, and only the strip lies in the open desert.
	for (TActorIterator<AStaticMeshActor> It(GetWorld()); It; ++It)
	{
		UStaticMeshComponent* C = It->GetStaticMeshComponent();
		const FVector E = C ? C->Bounds.BoxExtent : FVector::ZeroVector;
		const double Broad = FMath::Max(E.X, E.Y);
		if (Broad > 500000.0 && E.Z > 2000.0 && E.Z < 0.25 * Broad && C->IsVisible())
		{
			Country.Add(C);
		}
	}
	Desert = Part(TEXT("far"), Base);
	if (Desert)
	{
		Desert->SetUsingAbsoluteLocation(true);
		Desert->SetUsingAbsoluteRotation(true);
		Desert->SetWorldLocationAndRotation(FVector(FVector2D(Sortie.From), Sortie.Strip.Z - FarUnder), FRotator::ZeroRotator);
		Desert->SetCastShadow(false);
		Desert->SetAffectDistanceFieldLighting(false);
		Desert->SetAffectDynamicIndirectLighting(false);
	}
	// Cloud along its way, at places of its own: the plane and whoever falls go through it. (Each a
	// component: seen through one another they have to be drawn far to near.)
	Wow::Math::Random R(Wow::Math::Mix(static_cast<uint64>(FMath::Abs(Sortie.From.X) + FMath::Abs(Sortie.From.Y))));
	const FVector Along = Sortie.Velocity.GetSafeNormal2D();
	const FVector Across(-Along.Y, Along.X, 0.0);
	const double Long = Sortie.Velocity.Size() * Sortie.Duration;
	for (int32 I = 0; I < CloudCount; ++I)
	{
		// (Every third by the line itself, the rest well out to the sides and over it.)
		const bool bNear = I % 3 == 0;
		const double Side = bNear ? R.Range(-7000.0, 7000.0) : R.Range(12000.0, 75000.0) * (R.Unit() < 0.5 ? -1.0 : 1.0);
		const double High = bNear ? R.Range(-9000.0, 2500.0) : R.Range(-7000.0, 16000.0);
		const double Wide = bNear ? R.Range(20.0, 46.0) : R.Range(60.0, 170.0);
		UStaticMeshComponent* C = Part(TEXT("cloud"), Base);
		if (!C)
		{
			break;
		}
		C->SetUsingAbsoluteLocation(true);
		C->SetUsingAbsoluteRotation(true);
		C->SetCastShadow(false);
		C->SetWorldLocationAndRotation(Sortie.From + Along * R.Range(-60000.0, Long + 45000.0) + Across * Side + FVector(0.0, 0.0, High), FRotator(0.0, R.Range(0.0, 360.0), 0.0));
		C->SetWorldScale3D(FVector(Wide, Wide * R.Range(0.55, 0.9), Wide * R.Range(0.28, 0.42)));
		C->SetCustomPrimitiveDataVector4(4, FVector4(R.Range(0.0, 60.0), R.Range(0.0, 60.0), R.Range(0.0, 60.0), 0.0));
	}
	// What the propellers blow off the strip: the same puffs, of dust.
	for (int32 I = 0; I < DustCount; ++I)
	{
		UStaticMeshComponent* C = Part(TEXT("cloud"), Base);
		if (!C)
		{
			break;
		}
		C->SetUsingAbsoluteLocation(true);
		C->SetUsingAbsoluteRotation(true);
		C->SetUsingAbsoluteScale(true);
		C->SetCastShadow(false);
		C->SetCustomPrimitiveDataVector4(4, FVector4(R.Range(0.0, 60.0), R.Range(0.0, 60.0), R.Range(0.0, 60.0), 0.0));
		Dust.Add(C);
	}
	// Heard everywhere: near, the four engines; far off, a drone under the wind.
	const UWowSoundSet* Sounds = GetDefault<UWowAudioSettings>()->SoundSet.LoadSynchronous();
	const auto Voice = [this, Sounds](const TCHAR* Name, const FVector& At, float Near, float Far)
	{
		UAudioComponent* A = nullptr;
		if (USoundBase* Sound = Sounds ? Sounds->Find(FName(Name)) : nullptr)
		{
			A = NewObject<UAudioComponent>(this);
			A->bAutoActivate = false;
			A->SetupAttachment(Base);
			A->SetRelativeLocation(At);
			A->SetSound(Sound);
			A->bAllowSpatialization = true;
			A->bOverrideAttenuation = true;
			A->AttenuationOverrides.bAttenuate = true;
			A->AttenuationOverrides.bSpatialize = true;
			A->AttenuationOverrides.DistanceAlgorithm = EAttenuationDistanceModel::NaturalSound;
			A->AttenuationOverrides.dBAttenuationAtMax = -46.f;
			A->AttenuationOverrides.AttenuationShapeExtents = FVector(Near);
			A->AttenuationOverrides.FalloffDistance = Far;
			A->RegisterComponent();
			A->Play();
		}
		return A;
	};
	Drone = Voice(TEXT("plane_drone"), FVector(300.0, 0.0, 300.0), 1600.f, 160000.f);
	Rush = Voice(TEXT("sky_wind"), FVector(-Hold::Hinge * 100.0 - 200.0, 0.0, 120.0), 150.f, 1800.f);
}

void AWowPlane::Look(float DeltaSeconds)
{
	const ELeg Now = Leg();
	const double S = Seconds();
	const bool bGround = Now == ELeg::Board || Now == ELeg::Roll;
	// (Whoever is still high up goes on seeing the desert and the clouds, and it far off.)
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	const bool bHigh = PC && PC->PlayerCameraManager && PC->PlayerCameraManager->GetCameraLocation().Z > Sortie.Strip.Z + 3000.0;
	SetActorHiddenInGame(Now == ELeg::Gone && !bHigh);
	if (Desert)
	{
		Desert->SetVisibility(bGround || (bHigh && Country.IsEmpty()));
	}
	BlowDust(bGround);
	if (bGround != bCountryAway)
	{
		ShowCountry(!bGround);
	}
	if (Strip)
	{
		Strip->SetVisibility(bGround);
	}
	if (Gear)
	{
		Gear->SetVisibility(bGround);
	}
	const Hold::State H = Hold();
	if (Ramp)
	{
		Ramp->SetRelativeRotation(FRotator(-FMath::RadiansToDegrees(H.Ramp), 0.0, 0.0));
	}
	// The upper door swings up under the tail as the ramp comes down.
	const double Open = FMath::Clamp((Hold::RampShut - H.Ramp) / Hold::RampShut, 0.0, 1.0);
	if (Door)
	{
		Door->SetRelativeRotation(FRotator(FMath::Lerp(-20.0, 3.0, FMath::Min(Open * 1.15, 1.0)), 0.0, 0.0));
	}
	// The engines: idling on the apron, wound up for the roll, steady in the air.
	const double Rolling = Sortie.RollAt > 0.0 ? Clock - Sortie.RollAt : 0.0;
	const float Want = Now == ELeg::Board ? 5.5f : (Now == ELeg::Roll ? FMath::Lerp(5.5f, 17.f, Soft(0.0, 2.2, Rolling)) : 15.5f);
	PropRate = PropRate <= 0.f ? Want : FMath::FInterpTo(PropRate, Want, DeltaSeconds, 2.f);
	Spin = FMath::Fmod(Spin + PropRate * 360.f * DeltaSeconds, 360.f);
	const float Blur = Soft(4.0, 9.0, PropRate);
	// The wings: down a little on the ground, bent up by the air, shivering in it.
	const double Load = bGround ? FMath::Lerp(-14.0, 26.0, static_cast<double>(Soft(3.0, RollTime - 1.0, Rolling))) : 44.0 + 9.0 * FMath::Sin(S * 2.2) + 5.0 * FMath::Sin(S * 5.7 + 1.0) + 130.0 * FMath::Square(FMath::DegreesToRadians(GetActorRotation().Roll));
	Flex = static_cast<float>(Load);
	for (int32 I = 0; I < 4; ++I)
	{
		const FVector At = Hubs[I] + FVector(0.0, 0.0, Lift(Hubs[I].Y, Flex));
		// (The blades are seen going round below about nine turns a second; over that, their blur.)
		const float Turn = Spin + 23.f * I;
		if (Props.IsValidIndex(I))
		{
			Props[I]->SetRelativeLocationAndRotation(At, FRotator(0.0, 0.0, Turn));
			Props[I]->SetVisibility(PropRate < 9.5f);
		}
		if (Discs.IsValidIndex(I))
		{
			Discs[I]->SetRelativeLocationAndRotation(At, FRotator(0.0, 0.0, Turn * 0.11f));
			Discs[I]->SetVisibility(Blur > 0.01f);
		}
		if (Heat.IsValidIndex(I))
		{
			Heat[I]->SetRelativeLocation(At + FVector(-330.0, 0.0, -40.0));
		}
	}
	for (UMaterialInstanceDynamic* M : Skins)
	{
		M->SetScalarParameterValue(TEXT("Flex"), Flex);
	}
	// Flaps down for the roll and coming slow onto the line, in a little over the area.
	const double Down = bGround ? 22.0 : FMath::Lerp(22.0, 9.0, static_cast<double>(Soft(-Approach + 3.0, -Approach + 9.0, S)));
	for (UStaticMeshComponent* F : Flaps)
	{
		F->SetRelativeRotation(FRotator(Down, 0.0, 0.0));
	}
	// The lamps: a double white flash, the red beacon turning, the jump lights.
	const double Beat = FMath::Fmod(Clock, 1.25);
	if (Strobes)
	{
		Strobes->SetScalarParameterValue(TEXT("On"), (Beat < 0.05 || (Beat > 0.14 && Beat < 0.19)) ? 1.f : 0.f);
	}
	if (Beacon)
	{
		Beacon->SetIntensity(static_cast<float>(60.0 * FMath::Pow(FMath::Max(0.0, FMath::Sin(Clock * 5.0)), 6.0)));
	}
	const bool bRed = Now == ELeg::Fly && S > -DoorLead - 2.0 && S < 0.0;
	const bool bGreen = Now == ELeg::Fly && S >= 0.0 && S <= Sortie.Duration;
	if (RedLamp)
	{
		RedLamp->SetScalarParameterValue(TEXT("On"), bRed ? 1.f : 0.f);
	}
	if (GreenLamp)
	{
		GreenLamp->SetScalarParameterValue(TEXT("On"), bGreen ? 1.f : 0.f);
	}
	if (JumpLight)
	{
		// (Coloured glass over a warm bulb: some of every colour still comes through.)
		JumpLight->SetLightColor(bGreen ? FLinearColor(0.16f, 1.f, 0.30f) : FLinearColor(1.f, 0.13f, 0.07f));
		JumpLight->SetIntensity(bRed ? 2.6f : (bGreen ? 1.5f : 0.f));
	}
	for (int32 I = 0; I < HoldLights.Num(); ++I)
	{
		// (Down to a glow once the jump lights are on.)
		HoldLights[I]->SetIntensity((bRed || bGreen ? 0.55f : 1.f) * HoldGlow * (1.f + 0.05f * FMath::Sin(Clock * 31.0 + I * 2.0)));
	}
}

void AWowPlane::StepHall()
{
	if (!Hall)
	{
		return;
	}
	const ELeg Now = Leg();
	const bool bShow = Now == ELeg::Board || Now == ELeg::Roll;
	if (Hall->IsVisible() != bShow)
	{
		Hall->SetVisibility(bShow, true);
	}
	// The door is thrown open as the round begins.
	const double Open = LeafOpens * Soft(0.5, 1.7, Clock - Sortie.BoardAt);
	for (int32 I = 0; I < Leaves.Num(); ++I)
	{
		Leaves[I]->SetRelativeRotation(FRotator(0.0, I == 0 ? -Open : 180.0 + Open, 0.0));
	}
}

void AWowPlane::StepChief()
{
	const bool bHere = Leg() == ELeg::Board || (Leg() == ELeg::Roll && Clock - Sortie.RollAt < 6.0);
	if (!bHere || (bChiefCame && !IsValid(Chief)))
	{
		if (IsValid(Chief))
		{
			Chief->Destroy();
		}
		Chief = nullptr;
		return;
	}
	if (!bChiefCame)
	{
		if (!Set || !Set->Clip(TEXT("chief_rest")))
		{
			return;
		}
		// (This machine's own: he says nothing another would have to be told of.)
		bChiefCame = true;
		const FVector Feet = OnStrip(Hold::Chief());
		const FTransform At(FRotator(0.0, Sortie.StripYaw + 180.0, 0.0), Feet + FVector(0.0, 0.0, 92.0));
		Chief = GetWorld()->SpawnActorDeferred<AWowCharacter>(AWowCharacter::StaticClass(), At, this, nullptr, ESpawnActorCollisionHandlingMethod::AlwaysSpawn);
		if (!Chief)
		{
			return;
		}
		Chief->SetReplicates(false);
		Chief->Tags.Add(ChiefTag);
		Chief->FinishSpawning(At);
		Chief->GetCharacterMovement()->DisableMovement();
		// (His height first: a body nothing meets has none.)
		Chief->SetActorLocation(Feet + FVector(0.0, 0.0, Chief->GetSimpleCollisionHalfHeight()));
		Chief->SetActorEnableCollision(false);
		if (Chief->GetLook())
		{
			Chief->GetLook()->bAtEase = true;
		}
		if (UWowFaceComponent* Face = Chief->FindComponentByClass<UWowFaceComponent>())
		{
			Face->ChooseShemagh(EWowShemagh::Neck, 0);
		}
	}
	double Into = 0.0;
	const Talk::Line Now = Says(Into);
	static const TCHAR* const Gestures[] = {TEXT("chief_call"), TEXT("chief_show"), TEXT("chief_talk"), TEXT("chief_talk"), TEXT("chief_ring"), TEXT("chief_go")};
	if (Chief->GetChute())
	{
		Chief->GetChute()->Tell(FName(Now == Talk::Nothing ? TEXT("chief_rest") : Gestures[Now]));
	}
	if (UWowFaceComponent* Face = Chief->FindComponentByClass<UWowFaceComponent>())
	{
		Face->bSpeaks = Now != Talk::Nothing && Into > 0.1 && Into < Talk::Takes(Now) - 0.35;
	}
}

void AWowPlane::BlowDust(bool bGround)
{
	const FRotator Way(0.0, Sortie.StripYaw, 0.0);
	const FVector Floor = Sortie.Strip - FVector(0.0, 0.0, Hold::Sill * 100.0);
	for (int32 I = 0; I < Dust.Num(); ++I)
	{
		UStaticMeshComponent* C = Dust[I];
		// Each is raised again and again, in its turn: thin at idle, a rolling bank of it as they wind up.
		const double Turn = (Clock + DustLives * I / DustCount) / DustLives;
		const double Age = FMath::Frac(Turn) * DustLives;
		const double Raised = Clock - Age;
		const double Rolling = Sortie.RollAt > 0.0 ? Raised - Sortie.RollAt : -1.0;
		const double Power = Rolling > 0.0 ? FMath::Lerp(0.18, 1.0, static_cast<double>(Soft(0.0, 1.6, Rolling))) * (1.0 - Soft(0.0, 3.0, RollClimb(Rolling))) : 0.18;
		const bool bShow = bGround && Power > 0.02;
		C->SetVisibility(bShow);
		if (!bShow)
		{
			continue;
		}
		const double Side = (I % 2 == 0 ? -1.0 : 1.0) * (I % 4 < 2 ? 1000.0 : 520.0) + 120.0 * FMath::Sin(FMath::FloorToDouble(Turn) * 2.4 + I * 1.7);
		const double Back = 350.0 + (500.0 + 900.0 * Power) * (1.0 - FMath::Exp(-0.7 * Age)) / 0.7;
		const double Size = (1.6 + 1.1 * Age) * (0.8 + 0.9 * Power);
		C->SetWorldLocationAndRotation(Floor + Way.RotateVector(FVector((Rolling > 0.0 ? RollMetres(Rolling) * 100.0 : 0.0) - Back, Side * (1.0 + 0.10 * Age), 40.0 + 26.0 * Size)), FRotator(0.0, Sortie.StripYaw + 50.0 * I, 0.0));
		C->SetWorldScale3D(FVector(Size * 1.25, Size * 1.1, Size * 0.62));
		const double Seen = Soft(0.0, 0.7, Age) * (1.0 - Soft(DustLives * 0.35, DustLives, Age));
		C->SetCustomPrimitiveDataVector4(0, FVector4(0.86, 0.66, 0.45, FMath::Min(0.8, 1.05 * Power) * Seen));
	}
}

void AWowPlane::ShowCountry(bool bShow)
{
	bCountryAway = !bShow;
	for (const TWeakObjectPtr<UStaticMeshComponent>& C : Country)
	{
		if (C.IsValid())
		{
			C->SetHiddenInGame(!bShow);
		}
	}
}

void AWowPlane::Listen(float DeltaSeconds)
{
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	if (!PC || !PC->PlayerCameraManager)
	{
		return;
	}
	const FVector Ear = PC->PlayerCameraManager->GetCameraLocation();
	const AWowCharacter* Me = PC->GetPawn<AWowCharacter>();
	const bool bAboard = Me && Me->DropPhase() == Phase::Plane && ToHold(Me->GetActorLocation()).Z < Hold::Hinge + Hold::RampLong;
	const Hold::State H = Hold();
	const float Open = static_cast<float>(FMath::Clamp((Hold::RampShut - H.Ramp) / Hold::RampShut, 0.0, 1.0));
	// The drone's pitch by how fast it and the ear close (nothing in the engine does it): none aboard.
	const FVector To = GetActorLocation() - Ear;
	double Closing = 0.0;
	if (bEar && DeltaSeconds > 0.f && !bAboard)
	{
		const FVector EarGoing = (Ear - EarWas) / DeltaSeconds;
		if (EarGoing.Size() < 12000.0)  // (not a cut of the view)
		{
			Closing = FVector::DotProduct(EarGoing - GoingAt(), To.GetSafeNormal()) / 100.0;
		}
	}
	EarWas = Ear;
	bEar = true;
	const float Heard = static_cast<float>(FMath::Clamp((SoundSpeed + Closing) / SoundSpeed, 0.8, 1.25));
	Pitched = FMath::FInterpTo(Pitched, Heard, DeltaSeconds, 5.f);
	if (Drone)
	{
		const float Power = FMath::GetMappedRangeValueClamped(FVector2f(5.f, 17.f), FVector2f(0.72f, 1.04f), PropRate);
		Drone->SetPitchMultiplier(Pitched * Power);
		// In the shut hold the walls take the edge off it.
		Drone->SetVolumeMultiplier((Leg() == ELeg::Gone ? 0.001f : 1.f) * (bAboard ? FMath::Lerp(0.55f, 0.85f, Open) : 1.35f));
		Drone->SetLowPassFilterEnabled(bAboard);
		Drone->SetLowPassFilterFrequency(FMath::Lerp(900.f, 7000.f, Open));
	}
	if (Rush)
	{
		const bool bAir = Leg() == ELeg::Fly;
		Rush->SetVolumeMultiplier(bAir ? FMath::Max(0.001f, 1.2f * Open) : 0.001f);
		Rush->SetPitchMultiplier(0.95f + 0.05f * FMath::Sin(static_cast<float>(Clock) * 1.7f));
	}
}

void AWowPlane::StepFade(float DeltaSeconds)
{
	APlayerController* PC = GetWorld()->GetFirstPlayerController();
	const AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
	if (!PC || !PC->PlayerCameraManager)
	{
		return;
	}
	// Black over the cut from the strip to the air.
	const double Cut = Seconds() + Approach;
	float To = 0.f;
	if (Sortie.RollAt > 0.0 && Me && Me->DropPhase() == Phase::Plane)
	{
		To = Cut < 0.0 ? Soft(-0.8, -0.1, Cut) : 1.f - Soft(0.25, 1.3, Cut);
	}
	if (To != Fade)
	{
		Fade = To;
		PC->PlayerCameraManager->SetManualCameraFade(Fade, FLinearColor::Black, false);
	}
}
