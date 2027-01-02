// A parked car going up, its smoke while it burns, and a spice stall's powder in the air (asked for by
// UWowStreetHarm, which says when and where).
#include "Fx/WowFxSubsystem.h"

#include "Engine/World.h"
#include "Fx/WowFxCards.h"

void UWowFxSubsystem::CarBurst(const FVector& Middle, const FQuat& Turn, const FVector& Half)
{
	if (!Host)
	{
		return;
	}
	// A grenade's burst, and then what was in the tank.
	Frag(Middle);
	Light(Middle + FVector(0.0, 0.0, 150.0), 2600.f, 0.9, 32.0, FLinearColor(1.f, 0.45f, 0.14f));
	if (!Cards)
	{
		return;
	}
	const FVector Foot(Middle.X, Middle.Y, Middle.Z - 60.0);
	for (int32 I = 0; I < 5; ++I)
	{
		FWowCard B;
		B.Kind = EWowCard::Blast;
		B.Facing = EWowFacing::Stand;
		B.At = Foot + Turn.RotateVector(FVector(Half.X * Between(-0.8, 0.8), Half.Y * Between(-0.7, 0.7), 10.0));
		B.Axis = Around(FVector::UpVector, 16.0);
		B.Delay = static_cast<float>(I * 0.045);
		B.Life = static_cast<float>(Between(1.5, 2.4));
		B.Wide = static_cast<float>(Between(430.0, 640.0));
		B.WideTo = B.Wide * 1.25f;
		B.Wind = 0.3f;
		B.Drag = 0.25f;
		B.From = B.To = FLinearColor(0.10f, 0.09f, 0.08f, 1.f);
		B.FadeOut = 0.6f;
		B.Pace = 0.55f;
		B.Gain = B.GainTo = 2.4f;
		B.Soft = 60.f;
		B.bMirror = I % 2 == 1;
		Cards->Add(B);
	}
	// The black ball of smoke that climbs out of the fire.
	for (int32 I = 0; I < 12; ++I)
	{
		FWowCard C;
		C.At = Middle + FVector(Between(-110.0, 110.0), Between(-110.0, 110.0), Between(80.0, 260.0));
		C.Velocity = FVector(Between(-50.0, 50.0), Between(-50.0, 50.0), Between(260.0, 520.0));
		C.Drag = 0.55f;
		C.Wind = 0.8f;
		C.Gravity = -16.f;
		C.Delay = static_cast<float>(Between(0.12, 0.6));
		C.Life = static_cast<float>(Between(6.0, 10.0));
		C.Wide = static_cast<float>(Between(170.0, 260.0));
		C.WideTo = C.Wide * 3.2f;
		C.Grow = 0.6f;
		C.From = FLinearColor(0.022f, 0.020f, 0.018f, 0.85f);
		C.To = FLinearColor(0.09f, 0.085f, 0.08f, 0.35f);
		C.FadeIn = 0.05f;
		C.FadeOut = 0.7f;
		C.FilmFrom = 0.1f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Spin = static_cast<float>(Between(-0.2, 0.2));
		C.Soft = 90.f;
		Cards->Add(C);
	}
	// Glass and torn tin, thrown far and ringing on the road.
	for (int32 I = 0; I < 60; ++I)
	{
		const bool bGlass = I % 3 != 0;
		FWowCard S;
		S.Kind = EWowCard::Bits;
		S.Cell = static_cast<uint8>(Rng.Next() % 7);
		S.At = Middle + Turn.RotateVector(FVector(Half.X * Between(-0.7, 0.7), Half.Y * Between(-0.9, 0.9), 40.0));
		S.Velocity = Around(FVector::UpVector, 78.0) * Between(300.0, 1500.0);
		S.Gravity = 981.f;
		S.Drag = bGlass ? 0.6f : 0.35f;
		S.Life = static_cast<float>(Between(2.5, 6.0));
		S.Wide = S.WideTo = static_cast<float>(bGlass ? Between(0.8, 2.2) : Between(3.0, 15.0));
		S.From = S.To = bGlass ? FLinearColor(0.45f, 0.52f, 0.5f, 1.f) : FLinearColor(0.045f, 0.04f, 0.036f, 1.f);
		S.FadeOut = 0.12f;
		S.Roll = static_cast<float>(Between(0.0, 6.28));
		S.Spin = static_cast<float>(Between(-16.0, 16.0));
		S.Gain = S.GainTo = bGlass ? 0.8f : 0.2f;
		S.Soft = 0.5f;
		S.Land = EWowLand::Bounce;
		S.Floor = static_cast<float>(Foot.Z + S.Wide * 0.3);
		Cards->Add(S);
	}
}

void UWowFxSubsystem::CarSmoke(const FVector& At, float Black, float Much)
{
	if (!Cards)
	{
		return;
	}
	FWowCard C;
	C.At = At;
	C.Velocity = FVector(Between(-18.0, 18.0), Between(-18.0, 18.0), Between(130.0, 210.0) * FMath::Lerp(0.6f, 1.f, Black));
	C.Drag = 0.12f;
	C.Wind = 0.75f;
	C.Gravity = -9.f;
	C.Life = static_cast<float>(Between(5.5, 8.5) * FMath::Lerp(0.6f, 1.f, Much));
	C.Wide = static_cast<float>(Between(60.0, 95.0)) * Much;
	C.WideTo = static_cast<float>(Between(420.0, 640.0)) * Much;
	C.Grow = 0.85f;
	const FLinearColor Dark(0.018f, 0.017f, 0.016f, 1.f), Thin(0.36f, 0.35f, 0.34f, 1.f);
	C.From = FMath::Lerp(Thin, Dark, Black);
	C.From.A = FMath::Lerp(0.22f, 0.86f, Black);
	C.To = C.From * 1.8f;
	C.To.A = C.From.A * 0.4f;
	C.FadeIn = 0.1f;
	C.FadeOut = 0.75f;
	C.FilmFrom = 0.08f;
	C.FilmTo = 0.95f;
	C.Roll = static_cast<float>(Between(0.0, 6.28));
	C.Spin = static_cast<float>(Between(-0.22, 0.22));
	C.Soft = 50.f;
	Cards->Add(C);
	if (Black > 0.6f && Much > 0.8f && Rng.Unit() < 0.7)
	{
		// Sparks going up with it.
		FWowCard S;
		S.Kind = EWowCard::Streak;
		S.Facing = EWowFacing::Flown;
		S.At = At;
		S.Velocity = Around(FVector::UpVector, 30.0) * Between(160.0, 420.0);
		S.Gravity = -40.f;
		S.Drag = 0.7f;
		S.Wind = 0.8f;
		S.Life = static_cast<float>(Between(0.7, 1.8));
		S.Wide = S.WideTo = 0.8f;
		S.Tall = 5.f;
		S.From = FLinearColor(1.f, 0.5f, 0.16f, 1.f);
		S.To = FLinearColor(1.f, 0.2f, 0.04f, 1.f);
		S.Gain = 24.f;
		S.GainTo = 4.f;
		Cards->Add(S);
	}
}

void UWowFxSubsystem::Flame(const FVector& Foot, float Wide, float Tall, float Burns, const FVector& Carried)
{
	if (!Cards || Burns <= 0.02f)
	{
		return;
	}
	// (Its film runs at the pace a fire of its size has: a large one licks slower. Any stretch of it will do.)
	constexpr float Film = 64.f / 30.f;
	const float Size = FMath::Lerp(0.45f, 1.f, FMath::Sqrt(FMath::Clamp(Burns, 0.f, 1.f)));
	const float Pace = FMath::Sqrt(FMath::Max(Wide * Size, 60.f) / 260.f);
	FWowCard C;
	C.Kind = EWowCard::Fire;
	C.Facing = EWowFacing::Stand;
	C.At = Foot + FVector(Between(-0.06, 0.06), Between(-0.06, 0.06), 0.0) * Wide;
	C.Velocity = Carried;
	// The wind lays it over; so does running.
	C.Axis = (FVector::UpVector + Wind * FVector(1.0, 1.0, 0.0) * 0.055 - Carried * 0.0016 + FVector(Between(-0.05, 0.05), Between(-0.05, 0.05), 0.0)).GetSafeNormal();
	C.FilmFrom = static_cast<float>(Between(0.0, 0.38));
	C.FilmTo = C.FilmFrom + 0.60f;
	C.Life = Film * 0.60f * Pace;
	C.Wide = Wide * Size * static_cast<float>(Between(0.88, 1.14));
	C.WideTo = C.Wide * 1.04f;
	C.Tall = Tall;
	C.From = C.To = FLinearColor(1.f, 1.f, 1.f, FMath::Clamp(Burns * 2.5f, 0.f, 1.f));
	C.FadeIn = 0.30f;
	C.FadeOut = 0.34f;
	// (By day it has the sun to shine against; at night the eye is open.)
	C.Gain = C.GainTo = FMath::Lerp(5.6f, 3.4f, NightShare());
	C.Soft = 22.f;
	Cards->Add(C);
}

void UWowFxSubsystem::Smoulder(const FVector& At, float Much, const FVector& Carried)
{
	if (!Cards)
	{
		return;
	}
	FWowCard C;
	C.At = At;
	C.Velocity = Carried * 0.35 + FVector(Between(-14.0, 14.0), Between(-14.0, 14.0), Between(60.0, 110.0));
	C.Drag = 0.9f;
	C.Wind = 0.6f;
	C.Gravity = -22.f;
	C.Life = static_cast<float>(Between(1.3, 2.4));
	C.Wide = static_cast<float>(Between(12.0, 20.0));
	C.WideTo = static_cast<float>(Between(70.0, 120.0));
	C.Grow = 0.8f;
	C.From = FLinearColor(0.07f, 0.065f, 0.06f, 0.42f * Much);
	C.To = FLinearColor(0.24f, 0.23f, 0.22f, 0.10f * Much);
	C.FadeIn = 0.12f;
	C.FadeOut = 0.8f;
	C.FilmFrom = 0.08f;
	C.FilmTo = 0.9f;
	C.Roll = static_cast<float>(Between(0.0, 6.28));
	C.Spin = static_cast<float>(Between(-0.4, 0.4));
	C.Soft = 18.f;
	Cards->Add(C);
}

void UWowFxSubsystem::Powder(const FVector& At, const FLinearColor& Colour, float Much)
{
	if (!Cards)
	{
		return;
	}
	for (int32 I = 0; I < (Much < 0.5f ? 1 : 3); ++I)
	{
		FWowCard C;
		C.At = At + FVector(Between(-20.0, 20.0), Between(-20.0, 20.0), Between(0.0, 25.0));
		C.Velocity = Around(FVector::UpVector, 60.0) * Between(120.0, 330.0) * Much;
		C.Drag = 2.4f;
		C.Wind = 0.7f;
		C.Gravity = 14.f;
		C.Life = static_cast<float>(Between(2.2, 4.0));
		C.Wide = 35.f * Much;
		C.WideTo = static_cast<float>(Between(130.0, 210.0)) * Much;
		C.Grow = 0.4f;
		C.From = Colour;
		C.From.A = 0.6f;
		C.To = Colour;
		C.To.A = 0.35f;
		C.FadeIn = 0.03f;
		C.FadeOut = 0.9f;
		C.FilmFrom = 0.08f;
		C.Roll = static_cast<float>(Between(0.0, 6.28));
		C.Soft = 40.f;
		Cards->Add(C);
	}
}
