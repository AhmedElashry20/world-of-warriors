// Finding the way: the compass across the top with the winds, the goals and the guns heard on it; the
// small round map of the city that turns with him; the whole map on its key; and the marks that hang in
// the world itself: the flags, the zone, the place a mission sends him to, his comrades' names.
#include "UI/WowHudGlass.h"

#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxSubsystem.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCompass.h"
#include "Rules/WowDrop.h"
#include "Rules/WowStory.h"
#include "Survival/WowInteractable.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowUiSet.h"
#include "World/WowLivingNpc.h"

namespace
{
	constexpr float SmallRadius = 118.f;
	constexpr double SmallRange = 70.0;    // metres from its middle to its rim, on foot
	constexpr double SkyRange = 320.0;     // from the plane to the ground

	FVector2D GroundOf(const FVector& World)
	{
		const Wow::Vec2 G = WowConvert::GroundToRules(World);
		return FVector2D(G.X, G.Y);
	}

	const TCHAR* FlagLetters[] = {TEXT("A"), TEXT("B"), TEXT("C"), TEXT("D"), TEXT("E")};
}

void SWowGlass::FindTarget()
{
	// What to point at: the story's step, else a mission from a conversation (its job point, its escort's
	// post, its person), else the parcel's destination.
	Target.Reset();
	const AWowGameState* G = Now.Match;
	UWorld* World = Now.PC->GetWorld();
	if (G->StoryState == static_cast<int32>(Wow::Story::State::Playing) && !G->StoryObjective.IsNone())
	{
		Target = G->StoryTarget;
		return;
	}
	if (!Now.Body)
	{
		return;
	}
	const auto Point = [&](FName Want) {
		for (TActorIterator<AWowJobPoint> It(World); It; ++It)
		{
			if (It->Point == Want)
			{
				Target = It->GetActorLocation();
				return;
			}
		}
	};
	const FName Want = Now.Body->GetLivingTarget();
	const FString& Kind = Now.Body->GetLivingKind();
	if (Want.IsNone())
	{
		if (!Now.Body->GetJobTo().IsNone())
		{
			Point(Now.Body->GetJobTo());
		}
	}
	else if (Kind == TEXT("escort"))
	{
		for (TActorIterator<AWowEscortPost> It(World); It && !Target.IsSet(); ++It)
		{
			if (It->Escort == Want)
			{
				Target = It->GetActorLocation();
			}
		}
	}
	else if (Kind == TEXT("talk"))
	{
		for (TActorIterator<AWowLivingNpc> It(World); It && !Target.IsSet(); ++It)
		{
			if (It->Npc == Want)
			{
				Target = It->GetActorLocation();
			}
		}
	}
	else
	{
		Point(Want);
	}
}

void SWowGlass::StepMap(float Dt)
{
	if (MapName.IsNone())
	{
		MapName = FName(*FPaths::GetBaseFilename(UWorld::RemovePIEPrefix(Now.PC->GetWorld()->GetOutermost()->GetName())));
		const UWowUiSet* Set = UWowUiSet::Get();
		const float* Half = Set ? Set->MapHalf.Find(MapName) : nullptr;
		MapHalf = Half && WowUi::HasPicture(FName(*(TEXT("map_") + MapName.ToString().ToLower()))) ? *Half : 0.f;
	}
	MapIn = WowUi::Ease(MapIn, Now.PC->IsMapOpen() ? 1.f : 0.f, Dt, 0.16f);
	if (Now.At > TargetAt || Now.At < TargetAt - 1.0)
	{
		TargetAt = Now.At + 0.3;
		FindTarget();
	}
	// The goals, for the compass, the maps and the world alike.
	Marks.Reset();
	const AWowGameState* G = Now.Match;
	for (int32 I = 0; I < G->Flags.Num() && I < UE_ARRAY_COUNT(FlagLetters); ++I)
	{
		FMark M;
		M.At = G->Flags[I].Position;
		M.Letter = FlagLetters[I];
		const float P = G->Flags[I].Progress;
		M.Colour = G->Flags[I].Owner >= 0 ? SideColour(G->Flags[I].Owner) : WowUi::Colour::Sand;
		M.Fill = G->Flags[I].Owner >= 0 ? 1.f : FMath::Abs(P);
		if (G->Flags[I].Owner < 0 && FMath::Abs(P) > 0.02f)
		{
			M.Colour = SideColour(P < 0.f ? 0 : 1);
		}
		Marks.Add(M);
	}
	if (G->HardpointRadius > 0.f)
	{
		FMark M;
		M.At = G->HardpointCentre;
		M.Icon = "mode_hp";
		const int32 H = G->HardpointHolder;
		M.Colour = H == 2 ? WowUi::Colour::Bright : H < 0 ? WowUi::Colour::Sand : SideColour(H);
		M.Fill = H >= 0 ? 1.f : 0.f;
		M.bHeld = true;
		Marks.Add(M);
	}
	if (Target.IsSet())
	{
		FMark M;
		M.At = Target.GetValue();
		M.Icon = "hud_objective";
		M.Colour = WowUi::Colour::Bright;
		M.bHeld = true;
		Marks.Add(M);
	}
}

void SWowGlass::Diamond(const FWowPen& Pen, FVector2f Middle, float Side, const FMark& M, float Alpha) const
{
	using namespace WowUi;
	const float Box = Side * 0.74f;
	Pen.Turned(Middle, {Box + 5.f, Box + 5.f}, 45.f, FLinearColor(0.f, 0.f, 0.f, 0.55f * Alpha), nullptr, 0);
	Pen.Turned(Middle, {Box, Box}, 45.f, Fade(M.Colour, Alpha), nullptr, 1);
	const float Inside = Box - 5.f;
	const FLinearColor Dark = Fade(Colour::Ink, 0.86f * Alpha);
	if (M.Fill < 0.99f)
	{
		Pen.Turned(Middle, {Inside, Inside}, 45.f, Dark, nullptr, 1);
	}
	const FLinearColor Ink = Fade(M.Fill >= 0.99f ? Colour::Ink : M.Colour, Alpha);
	if (!M.Letter.IsEmpty())
	{
		FWowLabel& L = Say(FName(*(TEXT("letter") + M.Letter), FMath::RoundToInt(Side)), Side * 0.62f, true);
		if (L.IsEmpty())
		{
			L.Set(FText::AsCultureInvariant(M.Letter));
		}
		Pen.Text(L, Middle, Ink, {0.5f, 0.52f}, 2, false);
	}
	else
	{
		Pen.Icon(M.Icon, Middle, Side * 0.78f, Ink, 2);
	}
}

void SWowGlass::DrawCompass(const FWowPen& Pen) const
{
	if (!Now.Me || !Now.bAlive || (Now.bScoped && Now.Ads > 0.9f))
	{
		return;
	}
	using namespace WowUi;
	constexpr float W = 640.f, Tall = 34.f;
	const float X0 = Size.X * 0.5f - W * 0.5f, Y0 = Safe.Top - 14.f, Mid = Size.X * 0.5f;
	const float PerDegree = W / static_cast<float>(Wow::Compass::Span);
	Pen.Box({X0 - 60.f, Y0 - 34.f}, {W + 120.f, Tall + 74.f}, FLinearColor(0.f, 0.f, 0.f, 0.34f), PictureOf("shadow"));
	for (const Wow::Compass::Tick& T : Wow::Compass::Ticks(Now.Heading))
	{
		const float X = Mid + static_cast<float>(T.Offset) * PerDegree, A = static_cast<float>(T.Alpha);
		if (FMath::Abs(X - Mid) < 1.f && T.Kind == Wow::Compass::TickKind::Minor)
		{
			continue;
		}
		const bool bWind = T.Kind == Wow::Compass::TickKind::Cardinal || T.Kind == Wow::Compass::TickKind::Wind;
		if (T.Kind == Wow::Compass::TickKind::Minor)
		{
			Pen.Box({X - 0.75f, Y0 + 2.f}, {1.5f, 6.f}, FLinearColor(1.f, 1.f, 1.f, 0.5f * A), nullptr, 1);
			continue;
		}
		Pen.Box({X - 1.f, Y0 + 1.f}, {2.f, bWind ? 10.f : 8.f}, FLinearColor(1.f, 1.f, 1.f, 0.85f * A), nullptr, 1);
		FWowLabel* L = CompassWords.Find(T.Degrees);
		if (!L)
		{
			L = &CompassWords.Add(T.Degrees, FWowLabel((T.Kind == Wow::Compass::TickKind::Cardinal ? 23.f : bWind ? 18.f : 16.f) * 0.75f, bWind));
			L->Set(bWind ? Str(UTF8_TO_TCHAR(T.WindKey)) : WowUi::Number(T.Degrees));
		}
		const FLinearColor C = T.Degrees == 0 ? Colour::Bright : bWind ? Colour::Sand : Colour::Dim;
		Pen.Text(*L, {X, Y0 + 24.f}, Fade(C, A), {0.5f, 0.5f}, 2);
	}
	const Wow::Vec3 From = WowConvert::ToRules(Now.Me->GetActorLocation());
	// Guns heard, along its foot: the nearer and the newer, the redder; past its ends, an edge.
	if (const UWowFxSubsystem* Fx = Now.PC->GetWorld()->GetSubsystem<UWowFxSubsystem>())
	{
		for (const UWowFxSubsystem::FHeardShot& Shot : Fx->HeardShots())
		{
			const AWowCharacter* Who = Shot.Who.Get();
			if (!Who || Who == Now.Me || !Who->IsAlive())
			{
				continue;
			}
			const AWowPlayerState* Its = Who->GetPlayerState<AWowPlayerState>();
			if (!Now.Match->bWorld && Its && IsOurs(Its->Team))
			{
				continue;
			}
			const Wow::Vec3 At = WowConvert::ToRules(Shot.At);
			const float Strong = static_cast<float>(Wow::Compass::GunfireStrength(Now.At - Shot.Time, FMath::Sqrt(FMath::Square(At.X - From.X) + FMath::Square(At.Z - From.Z))));
			if (Strong <= 0.f)
			{
				continue;
			}
			const FLinearColor Red = Fade(UWowUserSettings::Foe(), Strong);
			const double Off = Wow::Compass::OffHeading(Now.Heading, Wow::Compass::BearingTo(From, At));
			double X = 0.0;
			if (Wow::Compass::Place(Off, W, X))
			{
				Pen.Box({X0 + static_cast<float>(X) - 12.f, Y0 + Tall + 4.f}, {24.f, 5.f}, Red, Round(2.f), 1);
			}
			else
			{
				Pen.Box({Off > 0.0 ? X0 + W + 6.f : X0 - 11.f, Y0 + 2.f}, {5.f, Tall}, Red, Round(2.f), 1);
			}
		}
	}
	for (const FMark& M : Marks)
	{
		double X = 0.0;
		if (Wow::Compass::Place(Wow::Compass::OffHeading(Now.Heading, Wow::Compass::BearingTo(From, WowConvert::ToRules(M.At))), W, X))
		{
			Diamond(Pen, {X0 + static_cast<float>(X), Y0 + 22.f}, 30.f, M, 1.f);
		}
	}
	// Where he looks.
	Pen.Turned({Mid, Y0 - 5.f}, {13.f, 13.f}, 180.f, Colour::Bright, PictureOf("arrow_up"), 2);
}

void SWowGlass::DrawOnMap(const FWowPen& Pen, FVector2f Middle, float Half, double Range, double Heading, const FVector2D& About, bool bRound, float Big) const
{
	using namespace WowUi;
	const AWowGameState* G = Now.Match;
	const auto Place = [&](const FVector& World, bool bKeep, FVector2f& Out) {
		const FVector2D P = GroundOf(World);
		Wow::Vec2 At = Wow::Hud::OnMap({P.X, P.Y}, {About.X, About.Y}, Heading, Range);
		bool bPast;
		if (bRound)
		{
			const double Far = FMath::Sqrt(At.X * At.X + At.Y * At.Y);
			bPast = Far > 0.93;
			if (bPast && bKeep)
			{
				At = {At.X / Far * 0.93, At.Y / Far * 0.93};
			}
		}
		else
		{
			bPast = bKeep ? Wow::Hud::HoldAtEdge(At, 0.03) : FMath::Max(FMath::Abs(At.X), FMath::Abs(At.Y)) > 1.0;
		}
		Out = Middle + FVector2f(static_cast<float>(At.X), static_cast<float>(At.Y)) * Half;
		return bKeep || !bPast;
	};
	const float PerMetre = Half / static_cast<float>(Range);
	// A circle in the world, cut to the map.
	const auto Circle = [&](const FVector& Centre, float Radius, const FLinearColor& C, float Thick) {
		constexpr int32 Steps = 120;
		TArray<FVector2f> Run;
		const FVector2D P = GroundOf(Centre);
		const Wow::Vec2 At = Wow::Hud::OnMap({P.X, P.Y}, {About.X, About.Y}, Heading, Range);
		for (int32 I = 0; I <= Steps; ++I)
		{
			const float A = UE_TWO_PI * I / Steps;
			const FVector2f Q = FVector2f(static_cast<float>(At.X), static_cast<float>(At.Y)) * Half + FVector2f(FMath::Cos(A), FMath::Sin(A)) * (Radius / 100.f * PerMetre);
			const bool bIn = bRound ? Q.SizeSquared() < FMath::Square(Half - 2.f) : FMath::Max(FMath::Abs(Q.X), FMath::Abs(Q.Y)) < Half;
			if (bIn)
			{
				Run.Add(Middle + Q);
			}
			if ((!bIn || I == Steps) && Run.Num() > 0)
			{
				if (Run.Num() > 1)
				{
					Pen.Line(Run, C, Thick, 2);
				}
				Run.Reset();
			}
		}
	};
	if (G->ZoneRadius > 0.f)
	{
		Circle(G->ZoneCentre, G->ZoneRadius, Rgb(0x6FB6E8), 2.5f * Big);
		if (G->ZoneNextRadius > 0.f && G->ZoneState < 2)
		{
			Circle(G->ZoneNextCentre, G->ZoneNextRadius, FLinearColor(1.f, 1.f, 1.f, 0.9f), 1.8f * Big);
		}
	}
	if (G->HardpointRadius > 0.f)
	{
		const int32 H = G->HardpointHolder;
		Circle(G->HardpointCentre, G->HardpointRadius, H == 2 ? Colour::Bright : H < 0 ? Colour::Sand : SideColour(H), 2.f * Big);
	}
	// The plane that brought them, while it is over the city.
	if (G->PlaneDuration > 0.f)
	{
		FVector2f At;
		if (Place(G->PlanePosition(), false, At))
		{
			const double Way = Wow::Compass::HeadingOf(WowConvert::DirToRules(G->PlaneVelocity.GetSafeNormal()));
			Pen.Turned(At, {30.f * Big, 30.f * Big}, static_cast<float>(Way - Heading), Colour::Sand, PictureOf("map_plane"), 3);
		}
	}
	for (const FMark& M : Marks)
	{
		FVector2f At;
		if (Place(M.At, bRound, At))
		{
			Diamond(Pen, At, 25.f * Big, M, 1.f);
		}
	}
	// Enemies heard firing lately, where they fired from.
	if (const UWowFxSubsystem* Fx = Now.PC->GetWorld()->GetSubsystem<UWowFxSubsystem>())
	{
		for (const UWowFxSubsystem::FHeardShot& Shot : Fx->HeardShots())
		{
			const AWowCharacter* Who = Shot.Who.Get();
			const AWowPlayerState* Its = Who ? Who->GetPlayerState<AWowPlayerState>() : nullptr;
			if (!Who || Who == Now.Me || !Who->IsAlive() || (!G->bWorld && Its && IsOurs(Its->Team)))
			{
				continue;
			}
			const float Old = static_cast<float>((Now.At - Shot.Time) / Wow::Compass::GunfireShown);
			FVector2f At;
			if (Old >= 0.f && Old < 1.f && Place(Shot.At, false, At))
			{
				const float R = 7.f * Big;
				const FLinearColor C = UWowUserSettings::Foe();
				Pen.Box(At - FVector2f(R, R), {R * 2.f, R * 2.f}, Fade(C, 1.f - Old), PictureOf("dot"), 2);
				Pen.Ring(At, R + 10.f * Big * Old, Fade(C, 0.8f * (1.f - Old)), 1.6f, 0.f, 360.f, 2);
			}
		}
	}
	// His comrades, each with the way he faces.
	for (const FMan& M : Now.Men)
	{
		FVector2f At;
		if (!M.bOurs || !M.bAlive || !Place(M.At, bRound, At))
		{
			continue;
		}
		const double Way = Wow::Compass::HeadingOf(WowConvert::DirToRules(FRotator(0.f, M.Yaw, 0.f).Vector()));
		const FLinearColor C = UWowUserSettings::Friend();
		Pen.Turned(At, {22.f * Big, 22.f * Big}, static_cast<float>(Way - Heading), FLinearColor(0.f, 0.f, 0.f, 0.6f), PictureOf("arrow_up"), 2);
		Pen.Turned(At, {17.f * Big, 17.f * Big}, static_cast<float>(Way - Heading), C, PictureOf("arrow_up"), 3);
	}
	// Himself.
	if (Now.Me)
	{
		FVector2f At;
		if (Place(Now.Me->GetActorLocation(), true, At))
		{
			const float Turn = static_cast<float>(Now.Heading - Heading);
			Pen.Turned(At, {31.f * Big, 31.f * Big}, Turn, FLinearColor(0.f, 0.f, 0.f, 0.7f), PictureOf("arrow_up"), 3);
			Pen.Turned(At, {24.f * Big, 24.f * Big}, Turn, Colour::Bright, PictureOf("arrow_up"), 4);
		}
	}
}

void SWowGlass::DrawSmallMap(const FWowPen& Pen) const
{
	if (!Now.Me)
	{
		return;
	}
	using namespace WowUi;
	const FVector2f Mid(Safe.Left + SmallRadius, Safe.Top + SmallRadius);
	const bool bTurns = UWowUserSettings::Get().bMinimapTurns;
	const double Heading = bTurns ? Now.Heading : 0.0;
	const double Range = Now.bInAir ? SkyRange : SmallRange;
	const FVector2D Here = GroundOf(Now.Me->GetActorLocation());
	Pen.Box(Mid - FVector2f(SmallRadius + 26.f, SmallRadius + 26.f), FVector2f(SmallRadius + 26.f, SmallRadius + 26.f) * 2.f, FLinearColor(0.f, 0.f, 0.f, 0.5f), PictureOf("glow"));
	Pen.Box(Mid - FVector2f(SmallRadius, SmallRadius), FVector2f(SmallRadius, SmallRadius) * 2.f, Fade(Rgb(0x1E2623), 0.88f), Round(SmallRadius));
	if (MapHalf > 0.f)
	{
		const FSlateBrush* City = PictureOf(FName(*(TEXT("map_") + MapName.ToString().ToLower())));
		const FVector2f Uv(static_cast<float>(0.5 + Here.X / (2.0 * MapHalf)), static_cast<float>(0.5 + Here.Y / (2.0 * MapHalf)));
		Pen.Disc(City, Mid, SmallRadius - 1.f, Uv, static_cast<float>(Range / (2.0 * MapHalf)), static_cast<float>(Heading), FLinearColor(1.f, 1.f, 1.f, 0.92f), 1);
	}
	else
	{
		// No picture of this place: rings every twenty metres.
		for (int32 I = 1; I <= 3; ++I)
		{
			Pen.Ring(Mid, SmallRadius * I * 20.f / static_cast<float>(SmallRange), FLinearColor(1.f, 1.f, 1.f, 0.1f), 1.5f, 0.f, 360.f, 1);
		}
	}
	// What he sees of it.
	const float Turn = static_cast<float>(Now.Heading - Heading);
	const float Wide = FMath::Min(Now.Fov, 100.f) * 0.5f;
	for (const float Side : {-Wide, Wide})
	{
		const float A = FMath::DegreesToRadians(Turn + Side - 90.f);
		Pen.Line({Mid + FVector2f(FMath::Cos(A), FMath::Sin(A)) * 16.f, Mid + FVector2f(FMath::Cos(A), FMath::Sin(A)) * (SmallRadius * 0.62f)}, FLinearColor(1.f, 1.f, 1.f, 0.22f), 1.5f, 2);
	}
	DrawOnMap(Pen, Mid, SmallRadius, Range, Heading, Here, true, 1.f);
	Pen.Ring(Mid, SmallRadius, FLinearColor(0.f, 0.f, 0.f, 0.75f), 6.f, 0.f, 360.f, 2);
	Pen.Ring(Mid, SmallRadius, Fade(Colour::Brass, 0.95f), 2.2f, 0.f, 360.f, 3);
	// North on its rim.
	const float N = FMath::DegreesToRadians(static_cast<float>(-Heading) - 90.f);
	const FVector2f At = Mid + FVector2f(FMath::Cos(N), FMath::Sin(N)) * SmallRadius;
	Pen.Box(At - FVector2f(12.f, 12.f), {24.f, 24.f}, Colour::Brass, PictureOf("star8"), 3);
	Pen.Turned(At, {11.f, 11.f}, static_cast<float>(-Heading), Colour::Ink, PictureOf("arrow_up"), 4);
}

void SWowGlass::DrawWholeMap(const FWowPen& Pen) const
{
	using namespace WowUi;
	const float Half = Size.Y * 0.5f - 110.f;
	const FVector2f Mid(Size.X * 0.5f, Size.Y * 0.5f + 22.f);
	Pen.Box({0.f, 0.f}, Size, Fade(Colour::Ink, 0.72f));
	Pen.Box(Mid - FVector2f(Half + 8.f, Half + 8.f), FVector2f(Half + 8.f, Half + 8.f) * 2.f, Fade(Rgb(0x1E2623), 0.96f), Round(6.f));
	// The part of the city that is fought over, unless he has gone past it.
	const FVector2D Here = Now.Me ? GroundOf(Now.Me->GetActorLocation()) : FVector2D::ZeroVector;
	double Range = 200.0;
	Range = FMath::Max(Range, FMath::Max(FMath::Abs(Here.X), FMath::Abs(Here.Y)) + 30.0);
	if (Now.Match->ZoneRadius > 0.f)
	{
		const FVector2D Z = GroundOf(Now.Match->ZoneCentre);
		Range = FMath::Max(Range, FMath::Max(FMath::Abs(Z.X), FMath::Abs(Z.Y)) + Now.Match->ZoneRadius / 100.0 * 0.75);
	}
	if (MapHalf > 0.f)
	{
		Range = FMath::Min<double>(Range, MapHalf);
		const float Part = static_cast<float>(Range / (2.0 * MapHalf));
		FBox2f Uv(FVector2f(0.5f - Part, 0.5f - Part), FVector2f(0.5f + Part, 0.5f + Part));
		Uv.bIsValid = true;
		Pen.Part(PictureOf(FName(*(TEXT("map_") + MapName.ToString().ToLower()))), Mid - FVector2f(Half, Half), FVector2f(Half, Half) * 2.f, Uv, FLinearColor::White, 1);
	}
	// A quiet grid, so that a place can be told to another.
	for (int32 I = 1; I < 8; ++I)
	{
		const float Off = -Half + Half * 2.f * I / 8.f;
		Pen.Box({Mid.X + Off, Mid.Y - Half}, {1.f, Half * 2.f}, FLinearColor(1.f, 1.f, 1.f, 0.07f), nullptr, 1);
		Pen.Box({Mid.X - Half, Mid.Y + Off}, {Half * 2.f, 1.f}, FLinearColor(1.f, 1.f, 1.f, 0.07f), nullptr, 1);
	}
	for (int32 I = 0; I < 8; ++I)
	{
		FWowLabel& L = SayAt(TEXT("column"), I, 17.f, true);
		FWowLabel& R = SayAt(TEXT("line"), I, 17.f, true);
		if (L.IsEmpty())
		{
			L.Set(FText::AsCultureInvariant(FString::Chr(static_cast<TCHAR>(TEXT('A') + I))));
		}
		R.SetNumber(I + 1);
		const float Off = -Half + Half * 2.f * (I + 0.5f) / 8.f;
		Pen.Text(L, {Mid.X + Off, Mid.Y - Half - 22.f}, Colour::Dim, {0.5f, 0.5f}, 1);
		Pen.Text(R, {Mid.X - Half - 24.f, Mid.Y + Off}, Colour::Dim, {0.5f, 0.5f}, 1);
	}
	DrawOnMap(Pen, Mid, Half, Range, 0.0, FVector2D::ZeroVector, false, 1.45f);
	Pen.Box(Mid - FVector2f(Half + 8.f, Half + 8.f), FVector2f(Half + 8.f, Half + 8.f) * 2.f, FLinearColor::White, Frame(6.f, 1.5f, Colour::Brass), 3);
	FWowLabel& Name = Say("map_name", 34.f, true);
	const FString Key = TEXT("ui.map.") + MapName.ToString().ToLower();
	Name.Set(HasStr(Key) ? Str(Key) : Str(TEXT("ui.act.map")));
	Pen.Text(Name, {Mid.X, 38.f}, Colour::Sand, {0.5f, 0.5f}, 3);
	Pen.Box({Mid.X - 60.f, 64.f}, {120.f, 9.f}, Colour::Brass, PictureOf("band_najdi"), 3);
	FWowLabel& Shut = Say("map_shut", 20.f);
	Shut.SetKey(TEXT("ui.do.back"));
	KeyLine(Pen, KeyFor("Map"), Shut, {Mid.X, Size.Y - 34.f}, 28.f, 1.f);
}

void SWowGlass::DrawMarks(const FWowPen& Pen) const
{
	using namespace WowUi;
	if (!Now.Me)
	{
		return;
	}
	const FVector2f Mid = Size * 0.5f;
	const FVector Here = Now.Me->GetActorLocation();
	// The goals, over their places; the ones that lead him stay at the edge when they are behind him.
	for (int32 I = 0; I < Marks.Num(); ++I)
	{
		const FMark& M = Marks[I];
		FVector2f At;
		bool bSeen = OnGlass(M.At + FVector(0.0, 0.0, 260.0), At);
		FVector2f Way = At - Mid;
		if (!bSeen)
		{
			Way = FVector2f(-Way.X, FMath::Abs(Way.Y));
		}
		const FVector2f Room(Mid.X - 150.f, Mid.Y - 190.f);
		const float Out = FMath::Max(FMath::Abs(Way.X) / Room.X, FMath::Abs(Way.Y) / Room.Y);
		if (!bSeen || Out > 1.f)
		{
			if (!M.bHeld)
			{
				continue;
			}
			Way /= FMath::Max(Out, 0.001f);
			At = Mid + Way * (bSeen ? 1.f : 1.f);
			bSeen = false;
		}
		// Out of the way of the aim.
		const float Near = (At - Mid).Size();
		const float Alpha = 0.92f * FMath::Clamp(Near / 170.f, 0.25f, 1.f) * (1.f - 0.6f * Now.Ads);
		Diamond(Pen, At, 40.f, M, Alpha);
		if (!bSeen)
		{
			const float Turn = FMath::RadiansToDegrees(FMath::Atan2(Way.Y, Way.X)) + 90.f;
			Pen.Turned(At + Way.GetSafeNormal() * 38.f, {18.f, 18.f}, Turn, Fade(M.Colour, Alpha), PictureOf("arrow_up"), 2);
		}
		const int32 Metres = FMath::RoundToInt(static_cast<float>(FVector::Dist(Here, M.At) / 100.0));
		FWowLabel& L = SayAt(TEXT("metres"), I, 18.f, true);
		L.Set(Fill(TEXT("ui.stat.m"), {{TEXT("n"), WowUi::Number(Metres)}}));
		Pen.Text(L, At + FVector2f(0.f, 34.f), Fade(Colour::Sand, Alpha), {0.5f, 0.5f}, 2);
	}
	// His comrades: a small mark over each, and the name of the one he looks at or stands by.
	for (const FMan& M : Now.Men)
	{
		const AWowCharacter* Body = M.Body.Get();
		if (!M.bOurs || !M.bAlive || !Body)
		{
			continue;
		}
		FVector2f At;
		if (!OnGlass(Body->EyeLocation() + FVector(0.0, 0.0, 46.0), At) || At.X < 0.f || At.X > Size.X || At.Y < 0.f || At.Y > Size.Y)
		{
			continue;
		}
		const double Far = FVector::Dist(Here, M.At) / 100.0;
		const float Off = (At - Mid).Size();
		const FLinearColor C = UWowUserSettings::Friend();
		const float Alpha = (1.f - 0.7f * Now.Ads) * FMath::Clamp(1.2f - static_cast<float>(Far) / 130.f, 0.35f, 1.f);
		Pen.Turned(At, {15.f, 11.f}, 180.f, FLinearColor(0.f, 0.f, 0.f, 0.6f * Alpha), PictureOf("arrow_up"), 1);
		Pen.Turned(At, {12.f, 9.f}, 180.f, Fade(C, Alpha), PictureOf("arrow_up"), 2);
		const float Named = FMath::Clamp(1.f - (Off - 150.f) / 90.f, 0.f, 1.f) * (Far < 90.0 ? 1.f : 0.f);
		if (Named > 0.02f || Far < 12.0)
		{
			const AWowPlayerState* PS = Body->GetPlayerState<AWowPlayerState>();
			FWowLabel& L = SayAt(TEXT("mate"), M.Id, 17.f, true);
			L.Set(PS ? WowHud::NameOf(PS->GetPlayerName()) : FText::GetEmpty());
			Pen.Text(L, At - FVector2f(0.f, 17.f), Fade(C, Alpha * FMath::Max(Named, Far < 12.0 ? 0.8f : 0.f)), {0.5f, 0.5f}, 2);
		}
	}
}
