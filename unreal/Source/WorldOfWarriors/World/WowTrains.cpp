#include "World/WowTrains.h"

#include "Algo/BinarySearch.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Sound/SoundAttenuation.h"
#include "Sound/SoundBase.h"

namespace
{
	TAutoConsoleVariable<int32> CVarTrains(TEXT("wow.Trains"), 1, TEXT("Trains on the raised lines (0: none)"));

	constexpr double Pull = 95.0;            // cm/s2, as it leaves a stop and as it comes to one
	constexpr double StopFor = 22.0;         // s
	constexpr double TrainHeard = 24000.0;   // cm
	constexpr double Bogie = 0.34;           // of a carriage's length from its middle
	const FVector OffTheLine(0.0, 0.0, -100000.0);
}

AWowTrains::AWowTrains()
{
	PrimaryActorTick.bCanEverTick = true;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	RootComponent->SetMobility(EComponentMobility::Movable);
	SetCanBeDamaged(false);
}

UInstancedStaticMeshComponent* AWowTrains::MakeRow(UStaticMesh* Mesh)
{
	for (UInstancedStaticMeshComponent* Row : Rows)
	{
		if (Row->GetStaticMesh() == Mesh)
		{
			return Row;
		}
	}
	UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(this);
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(Mesh);
	C->SetupAttachment(RootComponent);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCanEverAffectNavigation(false);
	C->bAffectDistanceFieldLighting = false;
	C->SetNumCustomDataFloats(4);
	C->RegisterComponent();
	Rows.Add(C);
	return C;
}

void AWowTrains::MakeTable(const FWowTrainLine& Line)
{
	FTable& T = Tables.AddDefaulted_GetRef();
	for (int32 K = 0; K < Line.Line.Num(); ++K)
	{
		T.Whole += K > 0 ? FVector::Dist(Line.Line[K - 1], Line.Line[K]) : 0.0;
		T.Run.Add(T.Whole);
	}
	const double TrainLong = Line.Carriages * Line.CarriageLong;
	if (Line.Line.Num() < 2 || T.Whole < TrainLong * 1.5 || !Line.End || !Line.Middle || Line.Speed < 10.f || Line.Carriages < 2)
	{
		return;
	}
	TArray<double> Stops;
	for (const float S : Line.Stops)
	{
		if (S >= 0.f && S <= T.Whole)
		{
			// (At the last station of a line it stops with all of it on the rail.)
			Stops.Add(Line.bRing ? static_cast<double>(S) : FMath::Clamp<double>(S, TrainLong * 0.5, T.Whole - TrainLong * 0.5));
		}
	}
	Stops.Sort();
	// From where to where, one after another; a line's trains come from beyond its start and go on past its end.
	const auto Leg = [&T, &Line](double From, double To, bool bFromRest, bool bToRest)
	{
		const double Far = To - From;
		if (Far < 1.0)
		{
			return;
		}
		const int32 Slow = (bFromRest ? 1 : 0) + (bToRest ? 1 : 0);
		const double Speed = Slow ? FMath::Min<double>(Line.Speed, FMath::Sqrt(2.0 * Pull * Far / Slow)) : Line.Speed;
		const double Long = Far / Speed + Slow * Speed / (2.0 * Pull);
		T.Legs.Add({From, Far, T.Period, Long, Speed, bFromRest, bToRest});
		T.Period += Long + (bToRest ? StopFor : 0.0);
	};
	if (Stops.Num() == 0)
	{
		Leg(Line.bRing ? 0.0 : -TrainLong, Line.bRing ? T.Whole : T.Whole + TrainLong, false, false);
	}
	else if (Line.bRing)
	{
		for (int32 K = 0; K < Stops.Num(); ++K)
		{
			Leg(Stops[K], K + 1 < Stops.Num() ? Stops[K + 1] : Stops[0] + T.Whole, true, true);
		}
	}
	else
	{
		Leg(-TrainLong, Stops[0], false, true);
		for (int32 K = 0; K + 1 < Stops.Num(); ++K)
		{
			Leg(Stops[K], Stops[K + 1], true, true);
		}
		Leg(Stops.Last(), T.Whole + TrainLong, true, false);
	}
	T.Trains = FMath::Clamp(FMath::RoundToInt32(T.Period / FMath::Max(10.f, Line.Every)), 1, 8);
	if (Line.bRing)
	{
		// (Never one on another's heels.)
		T.Trains = FMath::Clamp(T.Trains, 1, FMath::Max(1, FMath::FloorToInt32(T.Whole / (TrainLong * 3.0))));
	}
	T.Ends = MakeRow(Line.End);
	T.Middles = MakeRow(Line.Middle);
	const float White[4] = {1.f, 1.f, 1.f, 1.f};
	T.FirstEnd = T.Ends->GetInstanceCount();
	for (int32 K = 0; K < T.Trains * 2; ++K)
	{
		T.Ends->SetCustomData(T.Ends->AddInstance(FTransform(OffTheLine), true), MakeArrayView(White, 4));
	}
	T.FirstMiddle = T.Middles->GetInstanceCount();
	for (int32 K = 0; K < T.Trains * (Line.Carriages - 2); ++K)
	{
		T.Middles->SetCustomData(T.Middles->AddInstance(FTransform(OffTheLine), true), MakeArrayView(White, 4));
	}
}

void AWowTrains::BeginPlay()
{
	Super::BeginPlay();
	if (GetNetMode() == NM_DedicatedServer || CVarTrains.GetValueOnGameThread() == 0)
	{
		SetActorTickEnabled(false);
		return;
	}
	for (const FWowTrainLine& Line : Lines)
	{
		MakeTable(Line);
	}
	if (Rolling && Rows.Num())
	{
		Sound = NewObject<UAudioComponent>(this);
		Sound->SetupAttachment(RootComponent);
		Sound->bAutoActivate = false;
		Sound->SetSound(Rolling);
		Sound->bOverrideAttenuation = true;
		Sound->AttenuationOverrides.bAttenuate = true;
		Sound->AttenuationOverrides.bSpatialize = true;
		Sound->AttenuationOverrides.AttenuationShapeExtents = FVector(1200.0, 0.0, 0.0);
		Sound->AttenuationOverrides.FalloffDistance = static_cast<float>(TrainHeard);
		Sound->AttenuationOverrides.DistanceAlgorithm = EAttenuationDistanceModel::NaturalSound;
		Sound->AttenuationOverrides.dBAttenuationAtMax = -52.f;
		Sound->AttenuationOverrides.bAttenuateWithLPF = true;
		Sound->AttenuationOverrides.LPFRadiusMin = 3000.f;
		Sound->AttenuationOverrides.LPFRadiusMax = static_cast<float>(TrainHeard);
		Sound->AttenuationOverrides.LPFFrequencyAtMax = 900.f;
		Sound->RegisterComponent();
	}
}

double AWowTrains::WhereAt(int32 Line, int32 Train, double Now, double* OutSpeed) const
{
	const FTable& T = Tables[Line];
	double At = FMath::Fmod(FMath::Max(0.0, Now) + T.Period * Train / T.Trains, T.Period);
	const FLeg* Leg = &T.Legs[0];
	for (const FLeg& L : T.Legs)
	{
		if (L.Start <= At)
		{
			Leg = &L;
		}
	}
	At -= Leg->Start;
	const double Ease = Leg->Speed / Pull;
	double Gone, Speed;
	if (At >= Leg->Long)
	{
		Gone = Leg->Far;
		Speed = 0.0;
	}
	else if (Leg->bFromRest && At < Ease)
	{
		Gone = 0.5 * Pull * At * At;
		Speed = Pull * At;
	}
	else if (Leg->bToRest && At > Leg->Long - Ease)
	{
		const double Left = Leg->Long - At;
		Gone = Leg->Far - 0.5 * Pull * Left * Left;
		Speed = Pull * Left;
	}
	else
	{
		Gone = Leg->Speed * (At - (Leg->bFromRest ? Ease * 0.5 : 0.0));
		Speed = Leg->Speed;
	}
	if (OutSpeed)
	{
		*OutSpeed = Speed;
	}
	return Leg->From + Gone;
}

FVector AWowTrains::PointAt(int32 Line, double Along) const
{
	const TArray<FVector>& P = Lines[Line].Line;
	const FTable& T = Tables[Line];
	if (Lines[Line].bRing)
	{
		Along = FMath::Fmod(FMath::Fmod(Along, T.Whole) + T.Whole, T.Whole);
	}
	const int32 K = FMath::Clamp(Algo::UpperBound(T.Run, Along), 1, P.Num() - 1);
	// (Past an end it goes straight on.)
	const double Share = (Along - T.Run[K - 1]) / FMath::Max(1.0, T.Run[K] - T.Run[K - 1]);
	return P[K - 1] + (P[K] - P[K - 1]) * Share;
}

void AWowTrains::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	const FVector Eye = PC && PC->PlayerCameraManager ? PC->PlayerCameraManager->GetCameraLocation() : FVector::ZeroVector;
	const AGameStateBase* State = GetWorld()->GetGameState();
	const double Now = State ? State->GetServerWorldTimeSeconds() : GetWorld()->GetTimeSeconds();
	double Nearest = TrainHeard, NearSpeed = 0.0;
	FVector NearAt = FVector::ZeroVector;
	for (int32 L = 0; L < Tables.Num(); ++L)
	{
		const FTable& T = Tables[L];
		const FWowTrainLine& Line = Lines[L];
		for (int32 Train = 0; Train < T.Trains; ++Train)
		{
			double Speed = 0.0;
			const double Middle = WhereAt(L, Train, Now, &Speed);
			for (int32 K = 0; K < Line.Carriages; ++K)
			{
				const double At = Middle + ((Line.Carriages - 1) * 0.5 - K) * Line.CarriageLong;
				const bool bLast = K == Line.Carriages - 1;
				const bool bSeen = Line.bRing || (At > Line.CarriageLong * 0.5 && At < T.Whole - Line.CarriageLong * 0.5);
				FTransform Where(OffTheLine);
				if (bSeen)
				{
					// It stands on its two bogies, so it cuts the bends as a carriage does.
					const FVector Fore = PointAt(L, At + Line.CarriageLong * Bogie), Back = PointAt(L, At - Line.CarriageLong * Bogie);
					const FVector Mid = (Fore + Back) * 0.5;
					Where = FTransform(FRotationMatrix::MakeFromYZ(bLast ? Back - Fore : Fore - Back, FVector::UpVector).ToQuat(), Mid);
					const double Far = FVector::Dist(Mid, Eye);
					if (Far < Nearest)
					{
						Nearest = Far;
						NearAt = Mid;
						NearSpeed = Speed / FMath::Max(1.f, Line.Speed);
					}
				}
				const bool bEnd = K == 0 || bLast;
				UInstancedStaticMeshComponent* Row = bEnd ? T.Ends : T.Middles;
				const int32 Slot = bEnd ? T.FirstEnd + Train * 2 + (bLast ? 1 : 0) : T.FirstMiddle + Train * (Line.Carriages - 2) + K - 1;
				Row->UpdateInstanceTransform(Slot, Where, true, false, false);
			}
		}
	}
	if (Sound)
	{
		const bool bHeard = Nearest < TrainHeard && NearSpeed > 0.02;
		if (bHeard)
		{
			Sound->SetWorldLocation(NearAt);
			Sound->SetVolumeMultiplier(static_cast<float>(FMath::Sqrt(NearSpeed)) * 0.8f);
			Sound->SetPitchMultiplier(static_cast<float>(0.72 + 0.32 * NearSpeed));
		}
		if (bHeard != Sound->IsPlaying())
		{
			bHeard ? Sound->Play() : Sound->Stop();
		}
	}
}
