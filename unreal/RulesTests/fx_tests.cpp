// How things look and the weapon's handling sounds: tracers fly and vanish, each surface has its
// puff and sound, holes not in flesh, dust drifts with the wind, the blast's layers, the scorch fades;
// a reload's magazine out / in / bolt at the test bed's times, the pump after a pump gun's shot.
#include "../Source/WorldOfWarriors/Rules/WowFx.h"
#include "../Source/WorldOfWarriors/Rules/WowSound.h"
#include "harness.h"

#include <cmath>

using namespace Wow;

TEST(fx_tracer_flies_and_ends)
{
	Fx::Tracer T;
	Check(!T.Start({0.0, 1.6, 0.0}, {0.0, 1.6, -0.5}), "under a metre: nothing to draw");
	Check(T.Start({0.0, 1.6, 0.0}, {0.0, 1.6, -100.0}), "a 100 m shot");
	Vec3 Head, Tail;
	Check(T.Step(0.0, Head, Tail) && std::fabs(Head.Z + Fx::TracerStart) < 1e-9, "it starts ahead of the muzzle");
	Check(T.Step(0.1, Head, Tail), "flying");
	Near(-Head.Z, Fx::TracerStart + 42.0, "420 m/s", 1e-9);
	Near(Head.Z - Tail.Z, -Fx::TracerLength, "a 2.2 m streak", 1e-9);
	int Frames = 0;
	while (T.Step(1.0 / 60.0, Head, Tail))
	{
		Check(Head.Z >= -100.0 - 1e-9, "never past the end");
		++Frames;
	}
	Check(!T.Active() && Frames > 0 && Frames < 20, "gone soon after reaching the end");
}

TEST(fx_impacts_by_surface)
{
	Check(Fx::SurfaceFor("sand") == Fx::Surface::Sand && Fx::SurfaceFor("grass") == Fx::Surface::Sand, "sand and grass");
	Check(Fx::SurfaceFor("road") == Fx::Surface::Concrete && Fx::SurfaceFor("rock") == Fx::Surface::Concrete, "road and rock");
	Check(Fx::SurfaceFor("metal") == Fx::Surface::Metal && Fx::SurfaceFor("flesh") == Fx::Surface::Flesh, "metal, flesh");
	Check(Fx::SurfaceFor("sky") == Fx::Surface::None, "nothing");
	const Fx::Impact Sand = Fx::ImpactFor(Fx::Surface::Sand);
	const Fx::Impact Metal = Fx::ImpactFor(Fx::Surface::Metal);
	const Fx::Impact Flesh = Fx::ImpactFor(Fx::Surface::Flesh);
	Check(Sand.Look.Count == 14 && Sand.Look.Size > Metal.Look.Size, "a sand puff: many, big");
	Check(Metal.Look.bAdditive && Metal.Look.Life < 0.2, "sparks: bright and quick");
	Check(!Flesh.bHole && Sand.bHole && Metal.bHole, "holes, but not in flesh");
	Check(Flesh.Look.From.R > Flesh.Look.From.G * 5.0, "blood is red");
	Eq(Fx::ImpactSoundKey(Metal, 7), "impact_metal_3", "five metal takes");
	Eq(Fx::ImpactSoundKey(Sand, 3), "impact_sand_2", "two sand takes");
	Check(Fx::ImpactSoundKey(Fx::ImpactFor(Fx::Surface::None), 1).empty(), "nothing struck: silence");
	Fx::Ring R(3);
	Check(R.Next() == 0 && R.Next() == 1 && R.Next() == 2 && R.Next() == 0, "the oldest hole is reused");
}

TEST(fx_dust_blast_scorch)
{
	const Fx::Puff D = Fx::Dust(1.0, {}, {5.0, 0.0, 0.0});
	Near(D.Gravity.X, 4.0, "the wind carries dust off (0.8 per m/s)", 1e-12);
	Check(D.Spread == 90.0 && Fx::Dust(1.0, {3.0, 0.0, 0.0}, {}).Spread == 70.0, "a runner's dust trails narrower");
	Check(Fx::Dust(1.6, {}, {}).SpeedMax > Fx::Dust(0.5, {}, {}).SpeedMax, "a harder landing throws more");
	const auto L = Fx::BlastLayers({4.0, 0.0, 0.0});
	Check(L[0].Look.bAdditive && !L[0].bWindCarried, "the fireball: bright, not blown");
	Check(L[1].bWindCarried && L[1].Look.Gravity.X > 0.0 && L[1].Look.Gravity.Y > 0.0, "the smoke rises and drifts");
	Check(L[2].Look.Flat > 0.9, "dust rolls out low");
	Check(L[3].Look.Gravity.Y < -9.0 && !L[3].bWindCarried, "grit falls back");
	Near(Fx::ScorchAlpha(10.0), 1.0, "the scorch stays dark for half its time", 1e-12);
	Near(Fx::ScorchAlpha(22.5), 0.5, "then fades", 1e-12);
	Near(Fx::ScorchAlpha(40.0), 0.0, "and is gone", 1e-12);
}

TEST(sound_handling_cues)
{
	// An empty rifle: Reload starts, the cues at the test bed's shares of the reload time.
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	L.Current().Ammo = 0;
	Input In;
	In.Buttons = Input::Reload;
	const LoadoutStepResult R = L.Step(In, 1.0 / 60.0, 0.0, true, false, 4.6, 1);
	Check(R.bReloadStarted, "reloading");
	const auto Cues = Sound::Handling(R, L.Current());
	Check(Cues.size() == 3, "out, in, bolt (it was empty)");
	const double Total = L.Current().ReloadLeft;
	Check(Cues[0].Key == "mag_out" && std::fabs(Cues[0].Delay - Total * 0.14) < 1e-9, "the magazine out at once");
	Check(Cues[1].Key == "mag_in" && std::fabs(Cues[1].Delay - Total * 0.57) < 1e-9, "in as the hands put it in");
	Check(Cues[2].Key == "bolt" && std::fabs(Cues[2].Delay - Total * 0.80) < 1e-9, "the bolt let go at 80%");
	LoadoutStepResult Shot;
	Shot.Fired = 1;
	Shot.bDry = true;
	WeaponSim Pump(WeaponData::Shotgun());
	const auto P = Sound::Handling(Shot, Pump);
	Check(P.size() == 2 && P[0].Key == "dry_fire" && P[1].Key == "pump" && std::fabs(P[1].Delay - 0.28) < 1e-12,
		"a pump gun's slide after its shot");
	Check(Sound::Handling(Shot, WeaponSim(WeaponData::Rifle())).size() == 1, "a rifle has no pump");
}

TEST(sound_hit_markers)
{
	Eq(Sound::HitCue(false, false).Key, "hit_body", "a body");
	Eq(Sound::HitCue(true, false).Key, "hit_head", "a head");
	Eq(Sound::HitCue(true, true).Key, "kill", "a kill, head or not");
	Check(Sound::HitCue(false, true).VolumeDb > Sound::HitCue(false, false).VolumeDb, "the kill is the louder");
}
