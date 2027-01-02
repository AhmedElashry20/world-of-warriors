// The middle of the screen: the crosshair as wide as the shots really spread, the mark of a hit, the side
// a hurt came from, a grenade at the feet, the scope's reading and the breath, the circle that fills as
// a magazine goes in or a bandage goes on.
#include "UI/WowHudGlass.h"

#include "Combat/WowMedView.h"
#include "Combat/WowThrowable.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowAi.h"
#include "Rules/WowCombat.h"
#include "Rules/WowWeather.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowStreetHarm.h"

void SWowGlass::StepSights(float Dt)
{
	// How far a shot fired now may stray, on this screen.
	float Seen = 0.f;
	Wow::Loadout* L = Now.Gun ? Now.Gun->GetLoadout() : nullptr;
	const UWowMovementComponent* Move = Now.Me ? Cast<UWowMovementComponent>(Now.Me->GetCharacterMovement()) : nullptr;
	if (L && Move && Now.bAlive && !Now.Me->HandsBusy())
	{
		const Wow::WeaponSim& Sim = L->Current();
		const double Speed = Now.Me->GetVelocity().Size2D() / 100.0;
		double Cone = Sim.Spread(Speed, Move->IsMovingOnGround(), Now.Me->Stance() != Wow::Movement::Stand, Now.Me->Rules().RunSpeed, Sim.AimScale);
		if (Sim.Data.Pellets > 1)
		{
			Cone = FMath::Max(Cone, Sim.Data.PelletSpread);
		}
		Opening = WowUi::Ease(Opening, static_cast<float>(Wow::Hud::SpreadToScreen(Cone, Size.X * 0.5, Now.Fov)), Dt, 0.07f);
		const bool bRuns = Move->bWantsToSprint && Move->CanSprintNow() && Speed > 2.0;
		Seen = static_cast<float>(Wow::Hud::CrosshairSeen(Now.Ads)) * (bRuns ? 0.f : Sim.IsReloading() || L->HealLeft > 0.0 ? 0.4f : 1.f);
	}
	SightSeen = WowUi::Ease(SightSeen, Seen, Dt, 0.1f);

	// The red at the screen's edge: a moment at each hurt, and staying as the health runs out.
	const float Share = Now.Body && Now.Body->GetMaxHealth() > 0.f ? Now.Body->GetHealth() / Now.Body->GetMaxHealth() : 1.f;
	float Edge = Now.bAlive ? 0.75f * FMath::Square(FMath::Clamp((0.45f - Share) / 0.45f, 0.f, 1.f)) : 0.f;
	for (const AWowPlayerController::FHurt& H : Now.PC->Hurts())
	{
		Edge = FMath::Max(Edge, static_cast<float>(Wow::Hud::HurtAlpha(Now.At - H.At)) * FMath::Clamp(0.25f + H.Amount / 60.f, 0.f, 0.8f));
	}
	HurtEdge = WowUi::Ease(HurtEdge, Edge, Dt, Edge > HurtEdge ? 0.05f : 0.5f);
	const UWowStreetHarm* Streets = Now.bAlive && Now.Me ? Now.PC->GetWorld()->GetSubsystem<UWowStreetHarm>() : nullptr;
	HotEdge = WowUi::Ease(HotEdge, Streets ? Streets->Burning(Now.Me) : 0.f, Dt, 0.12f);

	// Grenades about to go off near enough to hurt.
	NearGrenades.Reset();
	if (Now.bAlive)
	{
		const FVector Feet = Now.Me->GetActorLocation();
		for (TActorIterator<AWowThrowable> It(Now.PC->GetWorld()); It; ++It)
		{
			if (!It->IsHidden() && It->GetKind() == Wow::Throwables::Frag && FVector::Dist(It->GetActorLocation(), Feet) < Wow::Hud::GrenadeNear * 100.0)
			{
				NearGrenades.Add({It->GetActorLocation(), It->GetKind()});
			}
		}
	}
}

void SWowGlass::DrawSights(const FWowPen& Pen) const
{
	const FVector2f Mid = Size * 0.5f;
	if (SightSeen > 0.01f && !Now.bScoped)
	{
		WowUi::Crosshair(Pen, Mid, Opening, SightSeen, 1);
	}
	if (!Now.bAlive || !Now.Gun || !Now.Gun->GetLoadout())
	{
		return;
	}
	// What the hands are busy with, as a circle that closes.
	const Wow::Loadout& L = *Now.Gun->GetLoadout();
	const Wow::WeaponSim& Sim = L.Current();
	float Done = -1.f;
	FName What;
	FLinearColor C = WowUi::Colour::Sand;
	const AWowCharacter* Raises = UWowMedView::MateOf(Now.Me);
	if (Raises || (Now.Me->IsKnocked() && Now.Me->ReviveShare() > 0.f))
	{
		// A mate being raised: how far, on his screen and on the one's who lies there.
		Done = Raises ? Raises->ReviveShare() : Now.Me->ReviveShare();
		What = "hud_revive";
		C = WowUi::Colour::Leaf;
	}
	else if (L.Cook > 0.0)
	{
		// The fuse burns in the hand: what is left of it.
		Done = 1.f - FMath::Clamp(static_cast<float>(L.Cook / Wow::GrenadeSim::Fuse), 0.f, 1.f);
		What = Now.PC->GrenadeKind() == Wow::Throwables::Smoke ? FName("grenade_smoke") : Now.PC->GrenadeKind() == Wow::Throwables::Flash ? FName("flashbang") : FName("grenade_frag");
		C = Done < 0.4f ? WowUi::Colour::Red : WowUi::Colour::Bright;
	}
	else if (L.HealLeft > 0.0)
	{
		Done = 1.f - static_cast<float>(FMath::Clamp(L.HealLeft / FMath::Max(0.1, Wow::Loadout::UseTime(L.HealKind)), 0.0, 1.0));
		What = L.HealKind == "kit" ? FName("first_aid") : L.HealKind == "syringe" ? FName("btn_heal") : L.HealKind == "pills" ? FName("btn_boost") : FName("bandage");
		C = WowUi::Colour::Leaf;
	}
	else if (Sim.IsReloading())
	{
		Done = 1.f - static_cast<float>(FMath::Clamp(Sim.ReloadLeft / FMath::Max(0.1, Sim.Data.ReloadTime), 0.0, 1.0));
		What = "hud_reload";
	}
	if (Done >= 0.f && !Now.bScoped)
	{
		const FVector2f At = Mid + FVector2f(0.f, 92.f);
		constexpr float R = 23.f;
		Pen.Box(At - FVector2f(R + 5.f, R + 5.f), FVector2f(R + 5.f, R + 5.f) * 2.f, WowUi::Fade(WowUi::Colour::Ink, 0.5f), WowUi::Round(R + 5.f));
		Pen.Ring(At, R, FLinearColor(1.f, 1.f, 1.f, 0.16f), 3.5f, 0.f, 360.f, 1);
		Pen.Ring(At, R, C, 3.5f, 0.f, 360.f * FMath::Max(Done, 0.01f), 2);
		Pen.Icon(What, At, 25.f, C, 2);
		return;
	}
	// The magazine running out: what to press.
	const Wow::Hud::Ammo Left = Wow::Hud::AmmoState(Sim.Ammo, Sim.Data.Magazine, Sim.Reserve);
	if (Left != Wow::Hud::Ammo::Fine && !Now.Me->HandsBusy() && !Now.bScoped)
	{
		FWowLabel& Say1 = Say("low_ammo", 21.f, true);
		Say1.SetKey(Left == Wow::Hud::Ammo::None ? TEXT("ui.hud.empty") : TEXT("ui.hud.reload"));
		const bool bBad = Left != Wow::Hud::Ammo::Low;
		const float Beat = bBad ? 0.75f + 0.25f * FMath::Sin(static_cast<float>(Now.At) * 7.f) : 0.85f;
		KeyLine(Pen, Left == Wow::Hud::Ammo::None ? KeyFor("NextGun") : KeyFor(Wow::Input::Reload), Say1, Mid + FVector2f(0.f, 92.f), 28.f, Beat,
			bBad ? WowUi::Colour::Red : WowUi::Colour::Bright);
	}
}

void SWowGlass::DrawHits(const FWowPen& Pen) const
{
	const FVector2f Mid = Size * 0.5f;
	const AWowPlayerController::FHit& H = Now.PC->LastHit();
	const Wow::Hud::Hit Kind = static_cast<Wow::Hud::Hit>(H.Kind);
	const double Age = Now.At - H.At;
	if (UWowUserSettings::Get().bHitMarker && Age >= 0.0 && Age < Wow::Hud::HitLife(Kind))
	{
		const float A = static_cast<float>(Wow::Hud::HitAlpha(Kind, Age));
		const float K = static_cast<float>(Wow::Hud::HitSize(Kind, Age));
		const bool bKill = Kind == Wow::Hud::Hit::Kill, bHead = Kind == Wow::Hud::Hit::Head, bArmour = Kind == Wow::Hud::Hit::Armour;
		const FLinearColor C = bKill ? UWowUserSettings::Foe() : bHead ? WowUi::Colour::Bright : bArmour ? WowUi::Rgb(0x9CC7E8) : FLinearColor::White;
		const float Long = bKill ? 17.f : bHead ? 15.f : 12.f, Thick = bKill ? 4.f : 3.f, Off = (bKill ? 19.f : 16.f) * K;
		for (const float Turn : {45.f, 135.f, 225.f, 315.f})
		{
			const float R = FMath::DegreesToRadians(Turn);
			const FVector2f Way(FMath::Cos(R), FMath::Sin(R));
			Pen.Turned(Mid + Way * Off, {Long + 2.5f, Thick + 2.5f}, Turn, FLinearColor(0.f, 0.f, 0.f, 0.5f * A), nullptr, 1);
			Pen.Turned(Mid + Way * Off, {Long, Thick}, Turn, WowUi::Fade(C, A), nullptr, 2);
		}
		if (bHead || bArmour)
		{
			Pen.Icon(bHead ? FName("hud_headshot") : FName("hud_armor"), Mid + FVector2f(0.f, -46.f - 6.f * K), 26.f, WowUi::Fade(C, A), 2, true);
		}
	}
	// Whom he brought down.
	const TArray<FWowFallen>& Fallen = Now.Match->Fallen();
	constexpr double Told = 2.6;
	for (int32 I = Fallen.Num() - 1; I >= 0 && Now.At - Fallen[I].At < Told; --I)
	{
		const FWowFallen& F = Fallen[I];
		if (F.KillerId != Now.MyId || F.Killer.IsEmpty() || F.VictimId == Now.MyId)
		{
			continue;
		}
		const float For = static_cast<float>(Now.At - F.At);
		const float A = WowUi::Smooth(For / 0.14f) * WowUi::Smooth((static_cast<float>(Told) - For) / 0.5f);
		FWowLabel& L = Say("you_got", 25.f, true);
		L.Set(WowUi::Fill(TEXT("ui.hud.you_got"), {{TEXT("name"), WowHud::NameOf(F.Victim)}}));
		const FVector2f At = Mid + FVector2f(0.f, 158.f + 10.f * (1.f - WowUi::Smooth(For / 0.18f)));
		const float W = L.Measure(Pen.Geo.Scale).X;
		Pen.Text(L, At, WowUi::Fade(WowUi::Colour::Sand, A), {0.5f, 0.5f}, 2);
		Pen.Icon(F.bHead ? FName("hud_headshot") : FName("skull"), At + FVector2f((Pen.bRtl ? 1.f : -1.f) * (W * 0.5f + 24.f), 0.f), 26.f, WowUi::Fade(UWowUserSettings::Foe(), A), 2, true);
		break;
	}
}

void SWowGlass::DrawHurts(const FWowPen& Pen) const
{
	if (HurtEdge > 0.01f)
	{
		// (No blood wanted: the edge only darkens.)
		const bool bBlood = UWowUserSettings::Get().bBlood;
		const float Share = Now.Body && Now.Body->GetMaxHealth() > 0.f ? Now.Body->GetHealth() / Now.Body->GetMaxHealth() : 1.f;
		const float Beat = Share < 0.3f && Now.bAlive ? 0.86f + 0.14f * FMath::Sin(static_cast<float>(Now.At) * 5.5f) : 1.f;
		Pen.Box({0.f, 0.f}, Size, WowUi::Fade(bBlood ? WowUi::Rgb(0x7A0B08) : WowUi::Colour::Ink, HurtEdge * Beat), WowUi::PictureOf(bBlood ? FName("hurt_edge") : FName("vignette")));
	}
	if (HotEdge > 0.01f)
	{
		// The glare of his own clothes burning, at the edge of what he sees: it flutters as they do.
		const float T = static_cast<float>(Now.At);
		const float Flick = 0.74f + 0.16f * FMath::PerlinNoise1D(T * 9.f) + 0.14f * FMath::PerlinNoise1D(T * 23.f + 7.f);
		Pen.Box({0.f, 0.f}, Size, WowUi::Fade(WowUi::Rgb(0xFF6A18), 0.40f * HotEdge * Flick), WowUi::PictureOf("vignette"));
	}
	if (!Now.Me)
	{
		return;
	}
	const FVector2f Mid = Size * 0.5f;
	const Wow::Vec3 Here = WowConvert::ToRules(Now.Me->GetActorLocation());
	const double Yaw = -FMath::DegreesToRadians(Now.PC->GetControlRotation().Yaw);
	for (const AWowPlayerController::FHurt& H : Now.PC->Hurts())
	{
		const float A = static_cast<float>(Wow::Hud::HurtAlpha(Now.At - H.At));
		if (A <= 0.f)
		{
			continue;
		}
		const float Side = static_cast<float>(Wow::Hud::SideOf(Here, Yaw, WowConvert::ToRules(H.From)));
		const float Strong = FMath::Clamp(0.55f + H.Amount / 80.f, 0.f, 1.f);
		Pen.Turned(Mid, {470.f, 470.f}, Side, WowUi::Fade(WowUi::Rgb(0xFF4A32), A * Strong), WowUi::PictureOf("hurt_arc"), 1);
	}
}

void SWowGlass::DrawGrenades(const FWowPen& Pen) const
{
	if (!Now.Me || NearGrenades.IsEmpty())
	{
		return;
	}
	const FVector2f Mid = Size * 0.5f;
	const Wow::Vec3 Here = WowConvert::ToRules(Now.Me->GetActorLocation());
	const double Yaw = -FMath::DegreesToRadians(Now.PC->GetControlRotation().Yaw);
	for (const FNear& G : NearGrenades)
	{
		const float Danger = static_cast<float>(Wow::Hud::GrenadeDanger(FVector::Dist(G.At, Now.Me->GetActorLocation()) / 100.0));
		const float Side = static_cast<float>(Wow::Hud::SideOf(Here, Yaw, WowConvert::ToRules(G.At)));
		const float R = FMath::DegreesToRadians(Side - 90.f);
		const FVector2f Way(FMath::Cos(R), FMath::Sin(R));
		const FVector2f At = Mid + Way * 215.f;
		const float Beat = 0.5f + 0.5f * FMath::Sin(static_cast<float>(Now.At) * (9.f + 12.f * Danger));
		const FLinearColor C = FMath::Lerp(WowUi::Colour::Bright, WowUi::Colour::Red, FMath::Clamp(Danger * 1.6f, 0.f, 1.f));
		Pen.Box(At - FVector2f(33.f, 33.f), {66.f, 66.f}, WowUi::Fade(WowUi::Colour::Ink, 0.72f), WowUi::Round(33.f), 1);
		Pen.Ring(At, 32.f, WowUi::Fade(C, 0.6f + 0.4f * Beat), 3.f, 0.f, 360.f, 2);
		Pen.Icon("grenade_frag", At, 46.f, C, 2);
		Pen.Turned(At + Way * 46.f, {22.f, 22.f}, Side, WowUi::Fade(C, 0.6f + 0.4f * Beat), WowUi::PictureOf("arrow_up"), 2);
	}
	FWowLabel& L = Say("grenade", 24.f, true);
	L.SetKey(TEXT("ui.hud.near_grenade"));
	Pen.Text(L, Mid + FVector2f(0.f, -262.f), WowUi::Colour::Red, {0.5f, 0.5f}, 2);
}

void SWowGlass::DrawNotice(const FWowPen& Pen) const
{
	const float Share = Now.Match && Now.Match->bStoryUnseen ? FMath::Clamp(Now.Match->StoryNotice, 0.f, 1.f) : 0.f;
	if (!Now.Me || Share < 0.02f)
	{
		return;
	}
	const FVector2f Mid = Size * 0.5f;
	const double Yaw = -FMath::DegreesToRadians(Now.PC->GetControlRotation().Yaw);
	const float Side = static_cast<float>(Wow::Hud::SideOf(WowConvert::ToRules(Now.Me->GetActorLocation()), Yaw, WowConvert::ToRules(Now.Match->StoryNoticeFrom)));
	const bool bWary = Share >= static_cast<float>(Wow::Ai::Notice::Turns);
	const float Beat = bWary ? 0.75f + 0.25f * FMath::Sin(static_cast<float>(Now.At) * (6.f + 10.f * Share)) : 1.f;
	const FLinearColor C = FMath::Lerp(WowUi::Colour::Bright, WowUi::Colour::Red, FMath::Clamp((Share - 0.2f) * 1.6f, 0.f, 1.f));
	// An arc on the sentry's side, filling from its middle, the eye outside it.
	constexpr float R = 168.f, Half = 34.f;
	Pen.Ring(Mid, R, WowUi::Fade(WowUi::Colour::Ink, 0.55f), 9.f, Side - Half - 1.f, Side + Half + 1.f, 1);
	Pen.Ring(Mid, R, WowUi::Fade(C, Beat), 5.f, Side - Half * Share, Side + Half * Share, 2);
	const float A = FMath::DegreesToRadians(Side - 90.f);
	const FVector2f At = Mid + FVector2f(FMath::Cos(A), FMath::Sin(A)) * (R + 34.f);
	Pen.Box(At - FVector2f(22.f, 22.f), {44.f, 44.f}, WowUi::Fade(WowUi::Colour::Ink, 0.6f), WowUi::Round(22.f), 1);
	Pen.Icon("btn_view", At, 30.f, WowUi::Fade(C, Beat), 2);
}

void SWowGlass::DrawScope(const FWowPen& Pen) const
{
	if (!Now.bScoped || !Now.Data || Now.Ads < 0.9f)
	{
		return;
	}
	SWowGlass& Me = const_cast<SWowGlass&>(*this);
	// The range to what is under the middle, and the hold for it (Wow::Ballistics::HoldFor: the drop past
	// the zero, the drift in the wind now) in milliradians; worked out ten times a second (a trace).
	if (Now.At > ScopeAt || Now.At < ScopeAt - 0.2)
	{
		Me.ScopeAt = Now.At + 0.1;
		const FVector Eye = Now.Me->EyeLocation();
		const FVector Dir = Now.PC->GetControlRotation().Vector();
		FCollisionQueryParams Q(SCENE_QUERY_STAT(WowScopeRange), false, Now.Me);
		FHitResult Hit;
		const UWorld* World = Now.PC->GetWorld();
		if (!World->LineTraceSingleByChannel(Hit, Eye, Eye + Dir * FMath::Max(1.0, Now.Data->MaxRange) * 100.0, ECC_Visibility, Q))
		{
			Me.ScopeWords = WowUi::Str(TEXT("hud.scope_far"));
		}
		else
		{
			// The rangefinder rounds to 5 m, as a real one shows it.
			const double Range = FMath::Max(5.0, FMath::RoundToDouble(Hit.Distance / 100.0 / 5.0) * 5.0);
			// The wind as the server will take it for a shot fired now (BulletWay: the frame's view tick).
			const Wow::Vec2 Wind = Now.Match->WindAt(Now.Match->ViewTick() / AWowCharacter::PoseRate + Now.Match->CalendarSeconds, Now.Me->Rules());
			const Wow::Ballistics::Hold H = Wow::Ballistics::HoldFor(WowConvert::DirToRules(Dir), Wind, Range, Now.Data->DriftK, Now.Data->MuzzleSpeed, Now.Data->ZeroRange);
			const auto Signed = [](double V, const TCHAR* Plus, const TCHAR* Minus) {
				const double R = FMath::RoundToDouble(V * 10.0) / 10.0;
				return FText::Format(INVTEXT("{0}{1}"), FText::AsCultureInvariant(R > 0.0 ? Plus : (R < 0.0 ? Minus : TEXT(""))), WowUi::Decimal(FMath::Abs(R), 1));
			};
			Me.ScopeWords = WowUi::Fill(TEXT("hud.scope"), {{TEXT("range"), WowUi::Number(FMath::RoundToInt(Range))}, {TEXT("elev"), Signed(H.ElevationMil, TEXT("\u2191"), TEXT("\u2193"))},
				{TEXT("wind"), Signed(H.WindMil, TEXT("\u2192"), TEXT("\u2190"))}});
		}
	}
	const FVector2f Mid = Size * 0.5f;
	FWowLabel& L = Say("scope", 22.f, true);
	L.Set(ScopeWords);
	// (On a plate: the reticle's post runs down behind it.)
	const float W = L.Measure(Pen.Geo.Scale).X;
	Plate(Pen, Mid + FVector2f(-W * 0.5f - 20.f, 214.f), {W + 40.f, 44.f}, 0.78f);
	Pen.Text(L, Mid + FVector2f(0.f, 236.f), WowUi::Colour::Bright, {0.5f, 0.5f}, 2);
	// The breath: how to steady it, held, out of breath.
	const int32 Breath = Now.Me->GetBreathState();
	FWowLabel& B = Say("breath", 20.f);
	B.SetKey(Breath == 2 ? TEXT("ui.hud.breath_gasp") : Breath == 1 ? TEXT("ui.hud.breath_hold") : TEXT("ui.hud.breath_hint"));
	KeyLine(Pen, Breath == 0 ? KeyFor(Wow::Input::Sprint) : FKey(), B, Mid + FVector2f(0.f, 284.f), 26.f, 0.9f, Breath == 2 ? WowUi::Colour::Red : WowUi::Colour::Sand);
}
