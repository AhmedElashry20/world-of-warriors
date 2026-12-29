#include "Game/WowGameState.h"

#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"
#include "Rules/WowCombat.h"
#include "Rules/WowLife.h"

#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"

void AWowGameState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowGameState, Phase);
	DOREPLIFETIME(AWowGameState, Clock);
	DOREPLIFETIME(AWowGameState, ScoreTeam0);
	DOREPLIFETIME(AWowGameState, ScoreTeam1);
	DOREPLIFETIME(AWowGameState, ScoreLimit);
	DOREPLIFETIME(AWowGameState, Winner);
	DOREPLIFETIME(AWowGameState, Round);
	DOREPLIFETIME(AWowGameState, ZoneState);
	DOREPLIFETIME(AWowGameState, ZoneClock);
	DOREPLIFETIME(AWowGameState, ZoneCentre);
	DOREPLIFETIME(AWowGameState, ZoneRadius);
	DOREPLIFETIME(AWowGameState, ZoneNextCentre);
	DOREPLIFETIME(AWowGameState, ZoneNextRadius);
	DOREPLIFETIME(AWowGameState, Flags);
	DOREPLIFETIME(AWowGameState, bWorld);
	DOREPLIFETIME(AWowGameState, StoryState);
	DOREPLIFETIME(AWowGameState, StoryStep);
	DOREPLIFETIME(AWowGameState, StoryHoldLeft);
	DOREPLIFETIME(AWowGameState, StoryObjective);
	DOREPLIFETIME(AWowGameState, StoryTarget);
	DOREPLIFETIME(AWowGameState, CalendarSeconds);
	DOREPLIFETIME(AWowGameState, MatchHour);
	DOREPLIFETIME(AWowGameState, WeatherSeed);
	DOREPLIFETIME(AWowGameState, WeatherForce);
	DOREPLIFETIME(AWowGameState, HardpointCentre);
	DOREPLIFETIME(AWowGameState, HardpointNext);
	DOREPLIFETIME(AWowGameState, HardpointRadius);
	DOREPLIFETIME(AWowGameState, HardpointHolder);
	DOREPLIFETIME(AWowGameState, HardpointClock);
	DOREPLIFETIME(AWowGameState, PlaneFrom);
	DOREPLIFETIME(AWowGameState, PlaneVelocity);
	DOREPLIFETIME(AWowGameState, PlaneStart);
	DOREPLIFETIME(AWowGameState, PlaneDuration);
}

double AWowGameState::DrawnAt() const
{
	const UWorld* World = GetWorld();
	if (DrawnFrame != GFrameCounter && World)
	{
		DrawnFrame = GFrameCounter;
		DrawnBefore = Drawn;
		// (On the server's own machine only a host draws anybody, its guests: AWowCharacter::DrawGuest.)
		const bool bNow = World->GetNetMode() == NM_Standalone || World->GetNetMode() == NM_DedicatedServer;
		Behind.Step(World->GetDeltaSeconds());
		// Never back in time: a better reckoning of the server's clock slows the others for a moment.
		Drawn = FMath::Max(Drawn, GetServerWorldTimeSeconds() - (bNow ? 0.0 : Behind.Get()));
		if (Drawn - GetServerWorldTimeSeconds() > 0.5)
		{
			Drawn = GetServerWorldTimeSeconds() - Behind.Get();  // (another server's clock)
		}
	}
	return Drawn;
}

double AWowGameState::ViewTick() const
{
	const UWorld* World = GetWorld();
	if (World && (World->GetNetMode() == NM_Standalone || World->GetNetMode() == NM_DedicatedServer))
	{
		return GetServerWorldTimeSeconds() * AWowCharacter::PoseRate;
	}
	DrawnAt();
	return DrawnBefore * AWowCharacter::PoseRate;
}

void AWowPlayerState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPlayerState, Team);
	DOREPLIFETIME(AWowPlayerState, Kills);
	DOREPLIFETIME(AWowPlayerState, Deaths);
	DOREPLIFETIME(AWowPlayerState, MatchScore);
	DOREPLIFETIME(AWowPlayerState, SquadNo);
	DOREPLIFETIME(AWowPlayerState, Hand);
}

double AWowGameState::PlaneShare() const
{
	return PlaneDuration > 0.f ? (GetServerWorldTimeSeconds() - PlaneStart) / PlaneDuration : 0.0;
}

FVector AWowGameState::PlanePosition() const
{
	return PlaneFrom + PlaneVelocity * FMath::Max(0.0, GetServerWorldTimeSeconds() - PlaneStart);
}

void AWowGameState::MulticastBlast_Implementation(FVector Where)
{
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->Burst(Wow::Throwables::Frag, Where);
	}
	if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
	{
		Fx->Burst(Wow::Throwables::Frag, Where);
	}
}

double AWowGameState::CalendarNow() const
{
	return GetServerWorldTimeSeconds() + CalendarSeconds;
}

double AWowGameState::HourNow(const Wow::Balance& B) const
{
	return bWorld ? Wow::Life::HourAt(CalendarNow(), B) : static_cast<double>(MatchHour);
}

Wow::Weather::Sky AWowGameState::SkyAt(double T, const Wow::Balance& B) const
{
	if (WeatherForce >= 0 && WeatherForce <= static_cast<int32>(Wow::Weather::Kind::Rain))
	{
		return Wow::Weather::Held(static_cast<Wow::Weather::Kind>(WeatherForce), B);
	}
	return Wow::Weather::At(T, static_cast<uint32>(FMath::Max(0, WeatherSeed)), B);
}

Wow::Vec2 AWowGameState::WindAt(double T, const Wow::Balance& B) const
{
	Wow::Wind W;
	W.Time = T;
	return Wow::Weather::WindIn(W.Vector(B), SkyAt(T, B).Dust, B);
}

Wow::Weather::Sky AWowGameState::SkyIn(const UWorld* World, const Wow::Balance& B)
{
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	return GS ? GS->SkyNow(B) : Wow::Weather::Sky();
}

Wow::Vec2 AWowGameState::WindIn(const UWorld* World, const Wow::Balance& B)
{
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	if (GS)
	{
		return GS->WindNow(B);
	}
	const Wow::Wind W;
	return W.Vector(B);
}
