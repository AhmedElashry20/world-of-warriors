#include "World/WowDoors.h"

#include "Audio/WowSoundSubsystem.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "NavAreas/NavArea_Default.h"
#include "NavLinkComponent.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Game/WowGameState.h"
#include "Rules/WowMove.h"
#include "Core/WowConvert.h"

namespace
{
	TArray<TWeakObjectPtr<AWowDoors>>& Hanging()
	{
		static TArray<TWeakObjectPtr<AWowDoors>> List;
		return List;
	}
}

AWowDoors::AWowDoors()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.bStartWithTickEnabled = false;
	bReplicates = true;
	bAlwaysRelevant = true;
	SetNetUpdateFrequency(10.f);
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	Solid = CreateDefaultSubobject<UInstancedStaticMeshComponent>(TEXT("Solid"));
	Solid->SetupAttachment(GetRootComponent());
	Solid->SetMobility(EComponentMobility::Movable);
	Solid->SetCollisionProfileName(TEXT("BlockAll"));
	Solid->SetCanEverAffectNavigation(false);
	Solid->SetGenerateOverlapEvents(false);
	Solid->SetHiddenInGame(true);
	Solid->SetVisibility(false);
	Solid->SetCastShadow(false);
	Thresholds = CreateDefaultSubobject<UNavLinkComponent>(TEXT("Thresholds"));
	Thresholds->SetupAttachment(GetRootComponent());
	Thresholds->Links.Reset();
}

void AWowDoors::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowDoors, States);
}

AWowDoors* AWowDoors::Of(const UWorld* World)
{
	for (const TWeakObjectPtr<AWowDoors>& D : Hanging())
	{
		if (D.IsValid() && D->GetWorld() == World)
		{
			return D.Get();
		}
	}
	return nullptr;
}

FVector AWowDoors::Middle(int32 Door) const
{
	return Hinges[Door].TransformPositionNoScale(FVector(0.0, Leaf.Y * 0.5, 0.0));
}

void AWowDoors::LinkWays()
{
	constexpr double Off = 85.0;   // cm to each side of the leaf: clear of the wall by a man's shoulders
	Thresholds->Modify();
	Thresholds->Links.Reset(Num());
	for (int32 I = 0; I < Num(); ++I)
	{
		const FVector Mid = Middle(I), Across = Hinges[I].GetRotation().GetForwardVector() * Off;
		FNavigationLink L(Mid - Across, Mid + Across);
		L.Direction = ENavLinkDirection::BothWays;
		L.SnapRadius = 40.f;
		L.SnapHeight = 60.f;
		L.SetAreaClass(UNavArea_Default::StaticClass());
		Thresholds->Links.Add(L);
	}
	// (Registered anew: whether it has anything to tell the ground's map is asked only then, and it had nothing.)
	Thresholds->ReregisterComponent();
}

void AWowDoors::Hang(bool bShut)
{
	const double Yaw = YawOf(!bShut && bOpenAtFirst);
	Yaws.Init(Yaw, Num());
	Hung.Reset();
	Hung.SetNum(Num());
	for (int32 I = 0; I < Pieces.Num(); ++I)
	{
		if (Hung.IsValidIndex(Pieces[I].Door))
		{
			Hung[Pieces[I].Door].Add(I);
		}
	}
	for (int32 I = 0; I < Num(); ++I)
	{
		Block(I, Yaw);
		Draw(I, Yaw);
	}
}

void AWowDoors::BeginPlay()
{
	Super::BeginPlay();
	Hanging().Add(this);
	std::vector<Wow::Vec3> Mids;
	for (int32 I = 0; I < Num(); ++I)
	{
		Mids.push_back(WowConvert::ToRules(Middle(I)));
	}
	Ways.Set(std::move(Mids));
	Hang(false);
	Shown.Init(bOpenAtFirst ? Opened : 0, Num());
	if (HasAuthority())
	{
		States = Shown;
	}
	else
	{
		Follow(true);  // (what came with the actor itself)
		bHeard = States.Num() > 0;
	}
}

void AWowDoors::EndPlay(const EEndPlayReason::Type Reason)
{
	Hanging().RemoveAllSwap([this](const TWeakObjectPtr<AWowDoors>& D) { return !D.IsValid() || D.Get() == this; });
	Super::EndPlay(Reason);
}

void AWowDoors::Block(int32 Door, double Yaw)
{
	if (Solid && Door < Solid->GetInstanceCount())
	{
		const FTransform Turned = FTransform(FRotator(0.0, Yaw, 0.0)) * Hinges[Door];
		// (A finger's breadth off the ground, as it hangs.)
		const FTransform Box = FTransform(FQuat::Identity, FVector(0.0, Leaf.Y * 0.5, Leaf.Z * 0.5 + 2.0), Leaf / 100.0) * Turned;
		Solid->UpdateInstanceTransform(Door, Box, true, false, true);
	}
}

void AWowDoors::Draw(int32 Door, double Yaw)
{
	Yaws[Door] = Yaw;
	const FTransform Turned = FTransform(FRotator(0.0, Yaw, 0.0)) * Hinges[Door];
	for (const int32 I : Hung[Door])
	{
		const FWowDoorPiece& P = Pieces[I];
		if (Shapes.IsValidIndex(P.Shape) && Shapes[P.Shape])
		{
			Shapes[P.Shape]->UpdateInstanceTransform(P.Copy, P.From * Turned, true, true, false);
		}
	}
}

void AWowDoors::OnRep_States()
{
	if (HasActorBegunPlay())
	{
		// (Who joins late finds the doors as they stand: he does not hear a city's worth of them open at once.)
		Follow(!bHeard);
		bHeard = true;
	}
}

void AWowDoors::Follow(bool bAtOnce)
{
	for (int32 I = 0; I < States.Num() && I < Num(); ++I)
	{
		const bool bOpen = (States[I] & Opened) != 0;
		if (bOpen == ((Shown[I] & Opened) != 0))
		{
			Shown[I] = States[I];
			continue;
		}
		Shown[I] = States[I];
		Block(I, YawOf(bOpen));
		if (bAtOnce || GetNetMode() == NM_DedicatedServer)
		{
			Draw(I, YawOf(bOpen));
			continue;
		}
		Swings.RemoveAllSwap([I](const FSwing& S) { return S.Door == I; });
		Swings.Add({I, Yaws[I], YawOf(bOpen), 0.0});
		SetActorTickEnabled(true);
		Tell(I);
	}
}

void AWowDoors::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	for (int32 K = Swings.Num() - 1; K >= 0; --K)
	{
		FSwing& S = Swings[K];
		S.Since += DeltaSeconds;
		Draw(S.Door, FMath::Lerp(S.From, S.To, Wow::Door::Swung(S.Since)));
		if (S.Since >= Wow::Door::SwingTime)
		{
			Swings.RemoveAtSwap(K);
		}
	}
	if (HasAuthority())
	{
		ShutBehind();
	}
	if (Swings.IsEmpty() && Behind.IsEmpty())
	{
		SetActorTickEnabled(false);
	}
}

void AWowDoors::Tell(int32 Door) const
{
	const FVector Mid = Middle(Door);
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->PlayNear(IsOpen(Door) ? TEXT("door_open") : TEXT("door_shut"), Mid + FVector(0.0, 0.0, 120.0), -2.0);
	}
	if (States[Door] & ByStreet)
	{
		return;
	}
	// Whose hand it was: the nearest within reach, as the server took it.
	AWowCharacter* Best = nullptr;
	double BestD = (Wow::Door::Reach + 0.4) * 100.0;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const double D = FVector::Dist2D(It->GetActorLocation(), Mid);
		if (It->IsAlive() && D < BestD && FMath::Abs(It->FeetLocation().Z - Mid.Z) < Wow::Door::High * 100.0)
		{
			Best = *It;
			BestD = D;
		}
	}
	if (Best)
	{
		Best->PushDoor(Mid + FVector(0.0, 0.0, 105.0));
	}
}

int32 AWowDoors::InReach(const AWowCharacter* Who) const
{
	const int32 Door = Who && Who->IsAlive() && !Who->IsKnocked() && !Who->HandsBusy() ? Ways.Near(WowConvert::ToRules(Who->FeetLocation())) : -1;
	const AWowPlayerState* Mine = Door >= 0 ? Who->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!Mine)
	{
		return Door;
	}
	// (A mate who is down by a doorway is seen to first.)
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* His = *It != Who && It->IsAlive() && It->IsKnocked() ? It->GetPlayerState<AWowPlayerState>() : nullptr;
		if (His && His->Team == Mine->Team && FVector::Dist(It->FeetLocation(), Who->FeetLocation()) <= Wow::Downed::ReviveReach * 100.0)
		{
			return -1;
		}
	}
	return Door;
}

FText AWowDoors::Prompt(const AWowCharacter* Who) const
{
	const int32 Door = InReach(Who);
	return Door < 0 ? FText::GetEmpty() : FText::FromStringTable(FName(TEXT("WowStrings")), IsOpen(Door) ? TEXT("prompt.door_shut") : TEXT("prompt.door_open"));
}

std::vector<Wow::Vec3> AWowDoors::Standing() const
{
	std::vector<Wow::Vec3> Out;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		if (It->IsAlive())
		{
			Out.push_back(WowConvert::ToRules(It->FeetLocation()));
		}
	}
	return Out;
}

bool AWowDoors::Use(const AWowCharacter* Who)
{
	const int32 Door = HasAuthority() ? InReach(Who) : -1;
	if (Door < 0 || (IsOpen(Door) && !Wow::Door::MayShut(Ways.Middle(Door), Standing())))
	{
		return false;
	}
	SetOpen(Door, !IsOpen(Door));
	return true;
}

bool AWowDoors::WalkInto(const FVector& Feet, const FVector& Way)
{
	const int32 Door = HasAuthority() ? Ways.Before(WowConvert::ToRules(Feet), WowConvert::DirToRules(Way)) : -1;
	if (Door < 0 || IsOpen(Door))
	{
		return false;
	}
	SetOpen(Door, true);
	return true;
}

bool AWowDoors::LetIn(const FVector& Feet, const FVector& Way)
{
	const int32 Door = HasAuthority() ? Ways.Before(WowConvert::ToRules(Feet), WowConvert::DirToRules(Way), Wow::Door::Reach) : -1;
	if (Door < 0 || (IsOpen(Door) && !Behind.Contains(Door)))
	{
		return false;
	}
	const bool bWas = IsOpen(Door);
	if (!bWas)
	{
		SetOpen(Door, true, true);
	}
	Behind.Add(Door, GetWorld()->GetTimeSeconds() + Wow::Door::Behind);
	SetActorTickEnabled(true);
	return !bWas;
}

void AWowDoors::ShutBehind()
{
	const double Now = GetWorld()->GetTimeSeconds();
	TArray<int32> Due;
	for (const TPair<int32, double>& B : Behind)
	{
		if (Now >= B.Value)
		{
			Due.Add(B.Key);
		}
	}
	if (Due.IsEmpty())
	{
		return;
	}
	const std::vector<Wow::Vec3> Feet = Standing();
	for (const int32 Door : Due)
	{
		if (Wow::Door::MayShut(Ways.Middle(Door), Feet))
		{
			SetOpen(Door, false, true);
		}
		else
		{
			Behind[Door] = Now + 0.5;
		}
	}
}

void AWowDoors::SetOpen(int32 Door, bool bOpen, bool bByStreet)
{
	if (!HasAuthority() || !States.IsValidIndex(Door))
	{
		return;
	}
	// (A door a soldier has moved is left as he left it.)
	Behind.Remove(Door);
	States[Door] = (bOpen ? Opened : 0) | (bByStreet ? ByStreet : 0);
	Follow(false);
	ForceNetUpdate();
}
