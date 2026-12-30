// How a soldier's weapon travels: the owner's input frames to the server, and each trigger pull from
// the server to everybody else. Both are said again with the next word, so a lost one costs nothing.
#include "Combat/WowWeaponComponent.h"

#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Player/WowCharacter.h"
#include "UObject/CoreNet.h"

uint8 UWowWeaponComponent::LocalHand = 2;
UWowWeaponComponent::FWowInputTaken UWowWeaponComponent::OnInputTaken;

void UWowWeaponComponent::SendInput()
{
	if (Unsent <= 0 || GetOwner()->HasAuthority())
	{
		Unsent = 0;
		return;
	}
	// All that is new, and the ones before it as far as there is room (their numbers in a row).
	const int32 Last = Stepped.Num() - 1;
	int32 First = Last;
	while (First > 0 && Last - First + 1 < FWowInputBurst::Most && Stepped[First - 1].Seq + 1 == Stepped[First].Seq)
	{
		--First;
	}
	FWowInputBurst Burst;
	Burst.Hand = LocalHand;
	for (int32 I = First; I <= Last; ++I)
	{
		Burst.Frames.Add(Stepped[I]);
	}
	ServerInput(Burst);
	Unsent = 0;
	if (Stepped.Num() > FWowInputBurst::Most)
	{
		Stepped.RemoveAt(0, Stepped.Num() - FWowInputBurst::Most);
	}
}

void UWowWeaponComponent::ServerInput_Implementation(const FWowInputBurst& Burst)
{
	HandSaid = Burst.Hand;
	for (const FWowInputFrame& Frame : Burst.Frames)
	{
		TakeFrame(Frame);  // (each once: by its number)
	}
}

bool FWowVolley::NetSerialize(FArchive& Ar, UPackageMap*, bool& bOutSuccess)
{
	bOutSuccess = true;
	Ar << Number;
	if (Number == 0)
	{
		return true;
	}
	Ar << At << Weapon;
	Ar.SerializeIntPacked(Bodies);
	// (A tenth of a millimetre is nobody's business: centimetres.)
	bOutSuccess &= SerializePackedVector<1, 24>(From, Ar);
	uint32 Count = static_cast<uint32>(Ends.Num());
	Ar.SerializeIntPacked(Count);
	if (Ar.IsLoading())
	{
		if (Count > 31)
		{
			Ar.SetError();
			return false;
		}
		Ends.SetNum(static_cast<int32>(Count));
	}
	for (FVector& End : Ends)
	{
		FVector Way = End - From;
		bOutSuccess &= SerializePackedVector<1, 24>(Way, Ar);
		End = From + Way;
	}
	return true;
}

void UWowWeaponComponent::MulticastShots(const TArray<FVector>& Ends, FVector From, int32 Weapon, int32 Bodies)
{
	const UWorld* World = GetWorld();
	VolleyNumber = VolleyNumber == MAX_uint16 ? 1 : VolleyNumber + 1;
	FWowVolley& V = Volleys[VolleyNumber % WowVolleysKept];
	V.Number = VolleyNumber;
	V.At = static_cast<uint16>(static_cast<int64>(World->GetTimeSeconds() * 1000.0) & 0xFFFF);
	V.Weapon = static_cast<int16>(Weapon);
	V.Bodies = static_cast<uint32>(Bodies);
	V.From = From;
	V.Ends = Ends;
	if (World->GetNetMode() != NM_DedicatedServer)
	{
		ShowShots(Ends, From, Weapon, Bodies);
	}
	else
	{
		for (const FVector& End : Ends)
		{
			OnShot.Broadcast(From, End);
		}
	}
}

void UWowWeaponComponent::OnRep_Volleys()
{
	const UWorld* World = GetWorld();
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	const uint16 Now = GS ? static_cast<uint16>(static_cast<int64>(GS->GetServerWorldTimeSeconds() * 1000.0) & 0xFFFF) : 0;
	// Those not shown yet, in their order; not what was fired before this machine could have seen it.
	TArray<const FWowVolley*, TInlineAllocator<WowVolleysKept>> Fresh;
	for (const FWowVolley& V : Volleys)
	{
		const int32 After = static_cast<int16>(static_cast<uint16>(V.Number - VolleyNumber));
		if (V.Number != 0 && (VolleyNumber == 0 || After > 0))
		{
			Fresh.Add(&V);
		}
	}
	Fresh.Sort([](const FWowVolley& A, const FWowVolley& B) { return static_cast<int16>(static_cast<uint16>(A.Number - B.Number)) < 0; });
	for (const FWowVolley* V : Fresh)
	{
		VolleyNumber = V->Number;
		const int32 Age = static_cast<int16>(static_cast<uint16>(Now - V->At));
		if (GS && Age < 700 && Age > -2000)
		{
			ShowShots(TArray<FVector>(V->Ends), V->From, V->Weapon, static_cast<int32>(V->Bodies));
		}
	}
}
