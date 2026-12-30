#include "Player/WowInputFrame.h"

namespace
{

uint8 PackStick(double V) { return static_cast<uint8>(static_cast<int8>(FMath::RoundToInt32(FMath::Clamp(V, -1.0, 1.0) * 127.0))); }
double OpenStick(uint8 V) { return FMath::Max(-1.0, static_cast<int8>(V) / 127.0); }
uint32 PackTick(double V) { return static_cast<uint32>(FMath::Clamp(FMath::RoundToDouble(V * 16.0), 0.0, 4294967295.0)); }

// (Not a number: left as it is, for the server's own check to drop.)
bool IsWhole(const FWowInputFrame& F)
{
	return FMath::IsFinite(F.Move.X) && FMath::IsFinite(F.Move.Y) && FMath::IsFinite(F.Yaw) && FMath::IsFinite(F.Pitch) && FMath::IsFinite(F.ViewTick);
}

}

void FWowInputFrame::Round()
{
	if (!IsWhole(*this))
	{
		return;
	}
	Move = FVector2D(OpenStick(PackStick(Move.X)), OpenStick(PackStick(Move.Y)));
	Yaw = FRotator::DecompressAxisFromShort(FRotator::CompressAxisToShort(Yaw));
	Pitch = FRotator::NormalizeAxis(FRotator::DecompressAxisFromShort(FRotator::CompressAxisToShort(Pitch)));
	ViewTick = PackTick(ViewTick) / 16.0;
}

bool FWowInputBurst::NetSerialize(FArchive& Ar, UPackageMap*, bool& bOutSuccess)
{
	bOutSuccess = true;
	uint32 Count = static_cast<uint32>(FMath::Clamp(Frames.Num(), 0, Most));
	uint32 Kind = Hand;
	Ar.SerializeInt(Count, Most + 1);
	Ar.SerializeInt(Kind, 4);
	if (Ar.IsLoading())
	{
		Hand = static_cast<uint8>(FMath::Min(Kind, 2u));
		Frames.Reset();
		Frames.SetNum(static_cast<int32>(FMath::Min(Count, static_cast<uint32>(Most))));
	}
	// The newest first, each older one by what differs.
	for (int32 I = static_cast<int32>(Count) - 1; I >= 0 && !Ar.IsError(); --I)
	{
		FWowInputFrame& F = Frames[I];
		const FWowInputFrame* Next = I + 1 < static_cast<int32>(Count) ? &Frames[I + 1] : nullptr;
		uint8 X = PackStick(F.Move.X), Y = PackStick(F.Move.Y);
		uint16 Yaw = FRotator::CompressAxisToShort(F.Yaw), Pitch = FRotator::CompressAxisToShort(F.Pitch);
		uint32 Tick = PackTick(F.ViewTick);
		bool bSameHands = Next && Ar.IsSaving() && X == PackStick(Next->Move.X) && Y == PackStick(Next->Move.Y) && F.Buttons == Next->Buttons;
		bool bSameLook = Next && Ar.IsSaving() && Yaw == FRotator::CompressAxisToShort(Next->Yaw) && Pitch == FRotator::CompressAxisToShort(Next->Pitch);
		if (Next)
		{
			Ar.SerializeBits(&bSameHands, 1);
			Ar.SerializeBits(&bSameLook, 1);
			const uint32 NextTick = PackTick(Next->ViewTick);
			uint32 Back = NextTick > Tick ? FMath::Min(NextTick - Tick, 127u) : 0;
			Ar.SerializeInt(Back, 128);
			Tick = NextTick - FMath::Min(Back, NextTick);
			F.Seq = Next->Seq - 1;
		}
		else
		{
			Ar.SerializeIntPacked(F.Seq);
			Ar << Tick;
		}
		if (bSameHands && Next)
		{
			X = PackStick(Next->Move.X);
			Y = PackStick(Next->Move.Y);
			F.Buttons = Next->Buttons;
		}
		else
		{
			Ar << X << Y;
			Ar.SerializeIntPacked(F.Buttons);
		}
		if (bSameLook && Next)
		{
			Yaw = FRotator::CompressAxisToShort(Next->Yaw);
			Pitch = FRotator::CompressAxisToShort(Next->Pitch);
		}
		else
		{
			Ar << Yaw << Pitch;
		}
		if (Ar.IsLoading())
		{
			F.Move = FVector2D(OpenStick(X), OpenStick(Y));
			F.Yaw = FRotator::DecompressAxisFromShort(Yaw);
			F.Pitch = FRotator::NormalizeAxis(FRotator::DecompressAxisFromShort(Pitch));
			F.ViewTick = Tick / 16.0;
		}
	}
	bOutSuccess = !Ar.IsError();
	return true;
}
