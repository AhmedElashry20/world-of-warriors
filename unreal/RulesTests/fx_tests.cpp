// How things look and the weapon's handling sounds: tracers fly and vanish, each surface has its dust,
// chips and sound, holes not in flesh, ricochets, blood, what a hurt man sees, lightning, a storm's front;
// a reload's magazine out / in / bolt at the test bed's times, the pump after a pump gun's shot.
#include "../Source/WorldOfWarriors/Rules/WowFx.h"
#include "../Source/WorldOfWarriors/Rules/WowSound.h"
#include "../Source/WorldOfWarriors/Rules/WowWeather.h"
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
	Near(Head.Z - Tail.Z, -Fx::TracerLength, "a 4 m streak", 1e-9);
	int Frames = 0;
	while (T.Step(1.0 / 60.0, Head, Tail))
	{
		Check(Head.Z >= -100.0 - 1e-9, "never past the end");
		++Frames;
	}
	Check(!T.Active() && Frames > 0 && Frames < 20, "gone soon after reaching the end");
	Check(Fx::IsTracerRound(1) && !Fx::IsTracerRound(2) && !Fx::IsTracerRound(4) && Fx::IsTracerRound(5), "one round in four");
	Check(!Fx::IsTracerRound(0), "no round fired yet");
}

TEST(fx_impacts_by_surface)
{
	Check(Fx::SurfaceFor("sand") == Fx::Surface::Sand && Fx::SurfaceFor("grass") == Fx::Surface::Sand, "sand and grass");
	Check(Fx::SurfaceFor("road") == Fx::Surface::Asphalt && Fx::SurfaceFor("rock") == Fx::Surface::Concrete, "road and rock");
	Check(Fx::SurfaceFor("metal") == Fx::Surface::Metal && Fx::SurfaceFor("flesh") == Fx::Surface::Flesh, "metal, flesh");
	Check(Fx::SurfaceFor("sky") == Fx::Surface::None, "nothing");
	const Fx::Impact Metal = Fx::ImpactFor(Fx::Surface::Metal);
	const Fx::Impact Mud = Fx::ImpactFor(Fx::Surface::Mud);
	const Fx::Impact Flesh = Fx::ImpactFor(Fx::Surface::Flesh);
	Check(Metal.Sparks > 8 && Metal.Chips == 0, "metal: sparks, nothing broken off");
	Check(Mud.Sparks == 0 && Mud.DustSize > Metal.DustSize && Mud.Chips > 0, "mud brick: dust and clods");
	Check(!Flesh.Hole() && Mud.Hole() && Metal.Hole(), "holes, but not in flesh");
	Check(!Fx::ImpactFor(Fx::Surface::Water).Hole(), "nor in water");
	Check(Fx::ImpactFor(Fx::Surface::Wood).ChipKind == Fx::Chip::Splinter && Fx::ImpactFor(Fx::Surface::Glass).ChipKind == Fx::Chip::Shard,
		"splinters and shards");
	for (int I = 1; I < static_cast<int>(Fx::Surface::Count); ++I)
	{
		const Fx::Impact Any = Fx::ImpactFor(static_cast<Fx::Surface>(I));
		Check(Any.SoundTakes > 0, "every surface is heard");
		Check(Any.HoleFirst >= 0 && Any.HoleFirst + Any.HoleCount <= 14 && Any.HoleSize < 0.25, "its hole is on the sheet and small");
	}
	Eq(Fx::ImpactSoundKey(Metal, 7), "impact_metal_3", "five metal takes");
	Eq(Fx::ImpactSoundKey(Mud, 3), "impact_sand_2", "two sand takes");
	Check(Fx::ImpactSoundKey(Fx::ImpactFor(Fx::Surface::None), 1).empty(), "nothing struck: silence");
	Fx::Ring R(3);
	Check(R.Next() == 0 && R.Next() == 1 && R.Next() == 2 && R.Next() == 0, "the oldest hole is reused");
}

TEST(fx_ricochets)
{
	const Vec3 Up{0.0, 1.0, 0.0};
	const Vec3 Flat{0.0, -0.2, -1.0};
	const Vec3 Square{0.0, -1.0, 0.1};
	Near(Fx::RicochetOdds(Fx::Surface::Metal, Flat, Up), 0.7, "grazing metal", 1e-12);
	Near(Fx::RicochetOdds(Fx::Surface::Metal, Square, Up), 0.12, "square on metal", 1e-12);
	Near(Fx::RicochetOdds(Fx::Surface::Concrete, Flat, Up), 0.45, "grazing concrete", 1e-12);
	Near(Fx::RicochetOdds(Fx::Surface::Sand, Flat, Up), 0.0, "sand keeps it", 1e-12);
	const Vec3 Out = Fx::RicochetDir(Flat, Up, {});
	Near(Out.Length(), 1.0, "a direction", 1e-9);
	Check(Out.Y > 0.0 && Out.Z < -0.9 && Out.Y < 0.2, "on, away from the wall, flatter than it came");
	Check(Fx::RicochetDir(Flat, Up, {0.0, -2.0, 0.0}).Y > 0.0, "never into the wall");
}

TEST(fx_blood)
{
	const Fx::Wound Small = Fx::WoundFor(8.0, false), Big = Fx::WoundFor(60.0, false), Last = Fx::WoundFor(60.0, true);
	Check(Big.Drops > Small.Drops && Last.Drops > Big.Drops && Big.Mist > Small.Mist, "a worse wound throws more");
	Check(Small.Spatter == 0.0 && Big.Spatter > 0.3, "a pellet's wound does not reach the wall behind");
	Check(Last.Drops < 24 && Last.Mist < 0.7, "restrained");
	Near(Fx::PoolShare(0.0), 0.0, "no pool yet", 1e-12);
	Check(Fx::PoolShare(4.0) > 0.25 && Fx::PoolShare(4.0) < 0.5 && Fx::PoolShare(8.0) > Fx::PoolShare(4.0), "it spreads, slower and slower");
	Near(Fx::PoolShare(60.0), 1.0, "and stops", 1e-12);
	Check(Fx::Dryness(5.0) == 0.0 && Fx::Dryness(50.0) > 0.3 && Fx::Dryness(200.0) == 1.0, "it dries");
	Check(Fx::DripEvery(1.0, 0.0) == 0.0 && Fx::DripEvery(0.0, 0.0) == 0.0, "the whole and the dead do not drip");
	Check(Fx::DripEvery(0.1, 0.0) < Fx::DripEvery(0.5, 0.0) && Fx::DripEvery(0.3, 5.0) < Fx::DripEvery(0.3, 0.0), "the worse hurt and the runner drip more");
}

TEST(fx_muzzles)
{
	const Fx::Muzzle Rifle = Fx::MuzzleFor("rifle", false), Quiet = Fx::MuzzleFor("rifle", true);
	Check(Quiet.Flash < 0.3 * Rifle.Flash && Quiet.Light < 0.1 * Rifle.Light && Quiet.Heat > Rifle.Heat, "a suppressor holds the flame and the heat");
	Check(Fx::MuzzleFor("shotgun", false).Case == 3 && Fx::MuzzleFor("shotgun", false).CaseDelay > 0.2, "a shell, with the slide");
	Check(Fx::MuzzleFor("pistol", false).Flash < Rifle.Flash && Fx::MuzzleFor("pistol", false).Case == 2, "a pistol's");
	Check(Fx::MuzzleFor("none", false).Flash == 0.0, "nothing held");
}

TEST(fx_dust_blast_scorch)
{
	const Fx::Puff D = Fx::Dust(1.0, {}, {5.0, 0.0, 0.0});
	Near(D.Gravity.X, 4.0, "the wind carries dust off (0.8 per m/s)", 1e-12);
	Check(D.Spread == 90.0 && Fx::Dust(1.0, {3.0, 0.0, 0.0}, {}).Spread == 70.0, "a runner's dust trails narrower");
	Check(Fx::Dust(1.6, {}, {}).SpeedMax > Fx::Dust(0.5, {}, {}).SpeedMax, "a harder landing throws more");
	Near(Fx::ScorchAlpha(Fx::ScorchTime * 0.4), 1.0, "the scorch stays dark for half its time", 1e-12);
	Near(Fx::ScorchAlpha(Fx::ScorchTime * 0.75), 0.5, "then fades", 1e-12);
	Near(Fx::ScorchAlpha(Fx::ScorchTime * 1.2), 0.0, "and is gone", 1e-12);
	Check(Fx::BlastShake(3.0) > 0.85 && Fx::BlastShake(25.0) < 0.35 && Fx::BlastShake(80.0) == 0.0, "a near blast shakes");
}

TEST(fx_hurt_view)
{
	Fx::Hurt H;
	H.Step(0.016, 1.0, false);
	Check(!H.Any(), "a whole man sees clearly");
	H.Struck(30.0, 1.0, 0.0);
	H.Step(0.016, 0.7, false);
	Check(H.RightSide > 0.5 && H.Left == 0.0 && H.Top < 0.05 && H.Bottom < 0.05, "struck from the right: blood on the right");
	Check(H.Blur > 0.05 && H.Grey > 0.0, "a moment's blur");
	for (int I = 0; I < 60 * 12; ++I)
	{
		H.Step(1.0 / 60.0, 0.7, false);
	}
	Check(!H.Any(), "and it passes");
	int Beats = 0;
	for (int I = 0; I < 60 * 10; ++I)
	{
		H.Step(1.0 / 60.0, 0.1, false);
		Beats += H.bBeat ? 1 : 0;
	}
	Check(Beats >= 18 && Beats <= 24 && H.Grey > 0.2, "near death the heart is heard, about two beats a second, and colours pale");
	for (int I = 0; I < 60 * 4; ++I)
	{
		H.Step(1.0 / 60.0, 0.0, true);
	}
	Check(H.Grey > 0.95 && H.Dark > 0.6 && H.Dark < 0.75, "dead: grey, then dark, never black");
	H.Step(1.0 / 60.0, 1.0, false);
	Check(!H.Any(), "up again: clear");
}

TEST(fx_lightning)
{
	double Last = -1.0;
	int Near = 0;
	for (int I = 0; I < 200; ++I)
	{
		const Fx::Bolt B = Fx::BoltAt(I * Fx::BoltEvery + 1.0, 77);
		Check(B.At > Last && B.At >= I * Fx::BoltEvery && B.At < (I + 1) * Fx::BoltEvery, "one in each stretch, in order");
		Check(B.Distance >= 500.0 && B.Distance <= 5000.0, "half a kilometre to five");
		Near += B.Distance < 1200.0 ? 1 : 0;
		Last = B.At;
	}
	Check(Near > 40 && Near < 120, "some near");
	const Fx::Bolt A = Fx::BoltAt(1000.0, 5), Again = Fx::BoltAt(1000.5, 5);
	Check(A.At == Again.At && A.Seed == Again.Seed, "the same for everyone");
	Check(Fx::BoltLight(-0.1, 1) == 0.0 && Fx::BoltLight(0.0, 1) == 1.0 && Fx::BoltLight(1.0, 1) < 0.01, "a flash, and dark again");
}

TEST(weather_storm_front)
{
	const Balance B;
	Weather::Sky S;
	Check(Weather::StormFront(S, B) > 1e6, "no storm: no wall");
	S.Next = Weather::Kind::Storm;
	S.NextIn = 100.0;
	const double Far = Weather::StormFront(S, B);
	S.NextIn = 40.0;
	const double Closer = Weather::StormFront(S, B);
	Near(Far - Closer, 60.0 * Weather::FrontSpeed, "it comes on at its pace", 1e-6);
	Check(Closer > 400.0, "still beyond the houses when the weather turns");
	S.NextIn = 1e-6;
	const double Edge = Weather::StormFront(S, B);
	Weather::Sky N;
	N.Now = Weather::Kind::Storm;
	N.Was = Weather::Kind::Clear;
	N.NextIn = B.WeatherPeriod;
	Near(Weather::StormFront(N, B), Edge, "the same wall across the change", 1e-3);
	N.NextIn = B.WeatherPeriod - B.WeatherBlend;
	Check(Weather::StormFront(N, B) < -200.0, "over us when the storm is full");
	N.Was = Weather::Kind::Storm;
	Check(Weather::StormFront(N, B) < -1e6, "a storm that goes on has no front");
	// What it hides matches how far the bots see through it.
	Near(Weather::DustHaze(0.0, B), 0.0, "clear air", 1e-12);
	const double Sight = 75.0 * Weather::SightFactor(1.0, B);
	const double Left = std::exp(-Weather::DustHaze(1.0, B) * Sight);
	Check(Left > 0.05 && Left < 0.3, "in the storm a man at the bots' sight is all but gone");
	Check(std::exp(-Weather::DustHaze(0.4, B) * 100.0) > 0.3, "a dusty day is not a storm");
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
