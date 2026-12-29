// Weather (clear, dusty, sandstorm from the clock and a seed) and Going (the ground and the wind
// for one step).
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowWeather.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Weather;

TEST(weather_seed_zero_is_clear)
{
	const Balance B;
	bool bAllClear = true;
	for (int64_t P = -50; P < 5000; ++P)
	{
		bAllClear = bAllClear && KindOf(0, P, B) == Kind::Clear;
	}
	Check(bAllClear, "no seed: always clear");
	const Sky S = At(123456.0, 0, B);
	Check(S.Now == Kind::Clear && S.Dust == 0.0, "and no dust");
}

TEST(weather_shares_and_determinism)
{
	const Balance B;
	int Storms = 0;
	int Dusty = 0;
	const int N = 40000;
	for (int64_t P = 0; P < N; ++P)
	{
		const Kind K = KindOf(7, P, B);
		Storms += K == Kind::Storm ? 1 : 0;
		Dusty += K == Kind::Dusty ? 1 : 0;
	}
	Near(Storms / static_cast<double>(N), B.WeatherStormChance, "storms as often as the balance says", 0.01);
	Near(Dusty / static_cast<double>(N), B.WeatherDustyChance, "dusty as often as the balance says", 0.015);
	const Sky A = At(98765.4, 7, B);
	const Sky C = At(98765.4, 7, B);
	Check(A.Now == C.Now && A.Dust == C.Dust && A.NextIn == C.NextIn, "the same clock, the same sky");
	int Differ = 0;
	for (int64_t P = 0; P < 200; ++P)
	{
		Differ += KindOf(7, P, B) != KindOf(8, P, B) ? 1 : 0;
	}
	Check(Differ > 10, "another world's seed: another weather");
	Balance None = B;
	None.WeatherStormChance = 0.0;
	None.WeatherDustyChance = 0.0;
	None.WeatherRainChance = 0.0;
	bool bClear = true;
	for (int64_t P = 0; P < 500; ++P)
	{
		bClear = bClear && KindOf(7, P, None) == Kind::Clear;
	}
	Check(bClear, "no chances: always clear");
	Balance All = B;
	All.WeatherStormChance = 2.0;
	Check(KindOf(7, 3, All) == Kind::Storm, "a chance over 1 is held to always");
}

TEST(weather_blends_into_a_storm)
{
	const Balance B;
	// A storm after a clear period.
	int64_t P = 1;
	while (!(KindOf(7, P, B) == Kind::Storm && KindOf(7, P - 1, B) == Kind::Clear) && P < 100000)
	{
		++P;
	}
	Check(P < 100000, "a storm after a clear sky exists");
	const double Start = static_cast<double>(P) * B.WeatherPeriod;
	Sky S = At(Start, 7, B);
	Check(S.Now == Kind::Storm && S.Was == Kind::Clear, "the period's kinds");
	Near(S.Dust, 0.0, "it starts from the clear sky");
	Near(S.NextIn, B.WeatherPeriod, "a whole period to go");
	Check(S.Next == KindOf(7, P + 1, B), "the next period's weather is known");
	Near(At(Start + B.WeatherBlend * 0.5, 7, B).Dust, 0.5, "half way through the blend");
	Check(At(Start + B.WeatherBlend * 0.25, 7, B).Dust < 0.5, "rising");
	Near(At(Start + B.WeatherBlend, 7, B).Dust, 1.0, "a full storm after the blend");
	Near(At(Start + B.WeatherPeriod - 1.0, 7, B).Dust, 1.0, "until the period ends");
	Near(At(Start + B.WeatherPeriod - 1.0, 7, B).NextIn, 1.0, "a second to go");
}

TEST(weather_odd_clocks)
{
	const Balance B;
	const Sky Before = At(-1.0, 7, B);
	Check(Before.Now == KindOf(7, -1, B), "before the epoch: period -1");
	Near(Before.NextIn, 1.0, "a second to period 0");
	const Sky Bad = At(std::nan(""), 7, B);
	Check(Bad.Now == KindOf(7, 0, B) && std::isfinite(Bad.Dust), "no clock: as at 0");
	const Sky Far = At(1e300, 7, B);
	Check(Far.Now == Kind::Clear && Far.Dust == 0.0, "beyond any calendar: clear");
	Balance Short = B;
	Short.WeatherPeriod = 0.0;
	Short.WeatherBlend = -5.0;
	const Sky S = At(1000.0, 7, Short);
	Check(std::isfinite(S.Dust) && S.Dust >= 0.0 && S.Dust <= 1.0 && S.NextIn > 0.0, "a broken balance stays sane");
	Check(std::string(KindName(Kind::Storm)) == "storm" && std::string(KindName(Kind::Clear)) == "clear", "names");
}

TEST(weather_effects)
{
	const Balance B;
	Near(SightFactor(0.0, B), 1.0, "clear: full sight");
	Near(SightFactor(1.0, B), B.WeatherStormSight, "a storm: its share");
	Near(SightFactor(5.0, B), B.WeatherStormSight, "held to a full storm");
	Check(SightFactor(DustOf(Kind::Dusty, B), B) < 1.0 && SightFactor(DustOf(Kind::Dusty, B), B) > B.WeatherStormSight, "dusty: between");
	const Vec2 Calm{3.0, 0.0};
	const Vec2 Storm = WindIn(Calm, 1.0, B);
	Near(Storm.Length(), B.WeatherStormWind, "a storm holds the wind up");
	Near(Storm.Y, 0.0, "from the same side");
	Check(Storm.X > 0.0, "the same way");
	const Vec2 Gale{0.0, -16.0};
	Near(WindIn(Gale, 1.0, B).Y, -16.0, "a stronger wind is left as it is");
	Near(WindIn(Calm, 0.0, B).X, 3.0, "clear: as it was");
	Near(WindIn(Vec2{}, 1.0, B).Length(), 0.0, "no wind has no direction to strengthen");
	Near(ThirstFactor(0.0, B), 1.0, "clear: thirst as usual");
	Near(ThirstFactor(1.0, B), B.WeatherStormThirst, "a storm: thirstier");
	Near(FogDensity(0.0, 0.02, B), 0.02, "clear: the map's own fog");
	Near(FogDensity(1.0, 0.02, B), B.WeatherStormFog, "a storm: the storm's");
	Near(FogDensity(0.5, 0.02, B), 0.02 + (B.WeatherStormFog - 0.02) * 0.5, "between");
	Near(FogDensity(1.0, 0.5, B), 0.5, "never thinner than the map's");
	Near(FogDensity(0.0, std::nan(""), B), 0.0, "no number: none");
}

TEST(going_ground_and_wind)
{
	const Balance B;
	const Vec3 North{0.0, 0.0, -1.0};
	const Going Still = GoingFor("sand", 0.4, Vec3{}, Vec2{0.0, 17.0}, B);
	Near(Still.Speed, 1.0, "standing: no factor");
	Near(Still.Effort, 1.0, "standing: easy");
	const Going Road = GoingFor("road", 0.0, North, Vec2{}, B);
	Near(Road.Speed, 1.0, "a flat road, no wind");
	Near(Road.Effort, 1.0, "easy going");
	const Going Sand = GoingFor("sand", 0.0, North, Vec2{}, B);
	Near(Sand.Speed, 0.86, "sand is slower");
	Near(Sand.Effort, 1.25, "and harder");
	// The wind blowing to +Z: walking north (-Z) is into it.
	const Vec2 Gale{0.0, B.WindMaxSpeed};
	const Going Into = GoingFor("road", 0.0, North, Gale, B);
	Near(Into.Speed, 1.0 - B.WindHeadwindMaxPenalty, "into a full gale");
	Near(Into.Effort, 1.0 + B.WindMaxEffort, "and much harder");
	const Going With = GoingFor("road", 0.0, Vec3{0.0, 0.0, 2.0}, Gale, B);
	Near(With.Speed, 1.0 + B.WindTailwindMaxBonus, "with it (a long stick is the same way)");
	Near(With.Effort, 1.0, "and no harder");
	const Going Up = GoingFor("rock", 0.2, North, Vec2{}, B);
	Near(Up.Speed, Terrain::SpeedFactor("rock", 0.2, B), "uphill rock");
	Check(Up.Effort > 1.15, "uphill is harder than flat rock");
	const Going Both = GoingFor("sand", 0.0, North, Gale, B);
	Near(Both.Speed, 0.86 * (1.0 - B.WindHeadwindMaxPenalty), "sand into the wind: both");
	Near(Both.Effort, 1.25 * (1.0 + B.WindMaxEffort), "and both efforts");
}

TEST(weather_reaches_the_enemy_and_the_body)
{
	const Balance B;
	Ai::Contact C;
	C.Tactical = 5.0;
	const double Clear = Ai::SightRangeFor(C, false);
	Near(Ai::SightRangeFor(C, false, 1.0), Clear, "no dust: the same sight");
	Near(Ai::SightRangeFor(C, false, SightFactor(1.0, B)), Clear * B.WeatherStormSight, "a sandstorm shortens it");
	Near(Ai::SightRangeFor(C, true, 0.5), Ai::SightRangeFor(C, true) * 0.5, "night and dust together");
	Near(Ai::SightRangeFor(C, false, std::nan("")), Clear, "no number: no effect (never all-seeing)");
	Near(Ai::SightRangeFor(C, false, 7.0), Clear, "never beyond clear air");
	Character Dry = NewCharacter(DefaultAttributes(B), B);
	Character Storm = Dry;
	Needs::Tick(Dry, 2.0, 1.0, 20.0, false, B);
	Needs::Tick(Storm, 2.0, 1.0, 20.0, false, B, ThirstFactor(1.0, B));
	Near(100.0 - Storm.Thirst, (100.0 - Dry.Thirst) * B.WeatherStormThirst, "a storm dries a body faster");
	Near(Storm.Hunger, Dry.Hunger, "but hunger is as before");
	Character Odd = NewCharacter(DefaultAttributes(B), B);
	Needs::Tick(Odd, 2.0, 1.0, 20.0, false, B, -4.0);
	Near(Odd.Thirst, Dry.Thirst, "a scale of no sense (under 0) counts as none");
	Character Rainy = NewCharacter(DefaultAttributes(B), B);
	Needs::Tick(Rainy, 2.0, 1.0, 20.0, false, B, ThirstIn(Held(Kind::Rain, B), B));
	Near(100.0 - Rainy.Thirst, (100.0 - Dry.Thirst) * B.WeatherRainThirst, "rain: thirst slower");
}

TEST(weather_sun_across_the_day)
{
	const Balance B;
	const double Noon = (B.NightEndHour + B.NightStartHour) * 0.5;
	Near(Sun(Noon, 0.0, B).Elevation, B.SunHighest, "highest at midday");
	Near(Sun(Noon, 0.0, B).Azimuth, 0.0, "on its midday bearing");
	Near(Sun(Noon, 0.0, B).Light, 1.0, "full light");
	Near(Sun(B.NightEndHour, 0.0, B).Elevation, 0.0, "on the horizon at dawn");
	Near(Sun(B.NightEndHour, 0.0, B).Light, 0.0, "no light yet");
	Near(Sun(B.NightEndHour, 0.0, B).Azimuth, -90.0, "in the east");
	Near(Sun(B.NightStartHour, 0.0, B).Azimuth, 90.0, "setting in the west");
	Check(Sun(B.NightEndHour + 0.5, 0.0, B).Elevation > 0.0 && Sun(B.NightEndHour + 0.5, 0.0, B).Light < 1.0, "just risen: up, still dim");
	const SunAt Dusk = Sun(B.NightStartHour + 0.3, 0.0, B);
	Check(!Dusk.bMoon && Dusk.SunElevation < 0.0 && Dusk.Light == 0.0, "the twilight: the sun just down, no light");
	const SunAt Midnight = Sun(0.25, 0.0, B);
	Check(Midnight.bMoon && Midnight.SunElevation < -B.SunLowest * 0.9, "midnight: the sun deep below, the moon's light");
	Near(Midnight.Elevation, B.SunMoonHeight, "the moon up in the sky (light from above, never from under the ground)");
	Near(Midnight.Light, B.SunNightLight, "the night's light");
	Check(Midnight.Azimuth > -180.0 && Midnight.Azimuth <= 180.0, "a bearing in range");
	Near(Sun(Noon, 1.0, B).Light, 0.5, "a sandstorm halves the sunlight");
	Near(Sun(Noon + 24.0, 0.0, B).Elevation, B.SunHighest, "the hour wraps");
	Near(Sun(Noon - 48.0, 0.0, B).Elevation, B.SunHighest, "backwards too");
	Check(std::isfinite(Sun(std::nan(""), 0.0, B).Elevation), "no hour: midday");
	double Last = -1000.0;
	bool bRising = true;
	for (double H = B.NightEndHour; H < Noon; H += 0.25)
	{
		const double E = Sun(H, 0.0, B).Elevation;
		bRising = bRising && E > Last;
		Last = E;
	}
	Check(bRising, "rising all morning");
	double LightLast = 1.0;
	bool bDimming = true;
	for (double H = B.NightStartHour; H < B.NightStartHour + 2.5; H += 0.05)
	{
		const double L = Sun(H, 0.0, B).Light;
		bDimming = bDimming && (L <= LightLast + 1e-9 || L <= B.SunNightLight + 1e-9);
		LightLast = L;
	}
	Check(bDimming, "dusk dims smoothly to the night's light (no flash)");
}

TEST(ballistics_wind_drift)
{
	const Vec3 North{0.0, 0.0, -1.0};  // yaw 0
	const Vec2 FromLeft{10.0, 0.0};     // blowing to +X: across, left to right
	Near(Ballistics::DriftAt(North, FromLeft, 300.0, 1e-6), 0.9, "a rifle round at 300 m: 0.9 m downwind");
	Near(Ballistics::DriftAt(North, FromLeft, 30.0, 1e-6), 0.009, "at 30 m: a centimetre");
	Near(Ballistics::DriftAt(North, Vec2{0.0, 10.0}, 300.0, 1e-6), 0.0, "a head- or tailwind: no drift sideways");
	Near(Ballistics::DriftAt(North, Vec2{-10.0, 0.0}, 300.0, 1e-6), -0.9, "from the other side: the other way");
	Near(Ballistics::DriftAt({0.0, 1.0, 0.0}, FromLeft, 300.0, 1e-6), 0.0, "straight up: none");
	Near(Ballistics::DriftAt(North, FromLeft, std::nan(""), 1e-6), 0.0, "no distance: none");
	const Vec3 D = Ballistics::Drifted(North, FromLeft, 300.0, 1e-6);
	Near(D.Length(), 1.0, "still a unit way");
	Near(D.X * 300.0, 0.9, "aimed to meet it at 300 m", 1e-3);
	Near(D.Y, 0.0, "level");
	const Vec3 Big = Ballistics::Drifted(North, Vec2{50.0, 0.0}, 2000.0, 1e-4);
	Check(std::fabs(std::atan2(Big.X, -Big.Z)) <= 0.0501, "at most 3 degrees");
	const Vec3 Calm = Ballistics::Drifted(North, Vec2{}, 300.0, 1e-6);
	Check(Calm.X == North.X && Calm.Z == North.Z, "no wind: as it was");
}

TEST(ballistics_drop)
{
	Near(Ballistics::DropAt(100.0, 900.0, 100.0), 0.0, "on the line at the zero");
	Check(Ballistics::DropAt(50.0, 900.0, 100.0) < 0.0, "a little high before it");
	Near(Ballistics::DropAt(300.0, 900.0, 100.0), 0.5 * 9.8 / 810000.0 * 60000.0, "36 cm low at 300 m");
	Check(Ballistics::DropAt(300.0, 360.0, 25.0) > 3.0, "a pistol at 300 m: metres low");
	Near(Ballistics::DropAt(std::nan(""), 900.0, 100.0), 0.0, "no distance: none");
	Near(Ballistics::DropAt(300.0, 0.0, 100.0), 0.0, "no speed: none");
	const Vec3 North{0.0, 0.0, -1.0};
	const Vec3 D = Ballistics::Dropped(North, 300.0, 900.0, 100.0);
	Near(D.Length(), 1.0, "a unit way");
	Near(-D.Y * 300.0, Ballistics::DropAt(300.0, 900.0, 100.0), "aimed down to meet it", 1e-3);
	Near(D.X, 0.0, "the same bearing");
	const Vec3 Up = Ballistics::Dropped(Vec3{0.0, 0.5, -0.8660254}, 300.0, 900.0, 100.0);
	Check(Up.Y < 0.5 && Up.Z < 0.0, "aimed up a slope: a little lower");
	const Vec3 Straight = Ballistics::Dropped({0.0, 1.0, 0.0}, 300.0, 900.0, 100.0);
	Check(Straight.Y == 1.0, "straight up: as it was");
	const Vec3 Far = Ballistics::Dropped(North, 5000.0, 100.0, 25.0);
	Check(std::fabs(std::atan2(Far.Y, -Far.Z)) <= 0.0501, "at most 3 degrees");
}

TEST(ballistics_path)
{
	const Vec3 Eye{0.0, 1.6, 0.0};
	const Vec3 North{0.0, 0.0, -1.0};
	const Vec2 Gale{10.0, 0.0};
	const std::vector<Vec3> P = Ballistics::Path(Eye, North, Gale, 300.0, 1e-6, 900.0, 100.0, 6);
	Check(P.size() == 7, "six segments: seven points");
	Near(P.back().X, 0.9, "300 m: 0.9 m downwind");
	Near(Eye.Y - P.back().Y, Ballistics::DropAt(300.0, 900.0, 100.0), "and dropped");
	Near(-P.back().Z, 300.0, "along the line");
	Check(P[1].Y > Eye.Y, "a little high before the zero (50 m)");
	const std::vector<Vec3> Straight = Ballistics::Path(Eye, North, Gale, 300.0, 1e-6, 900.0, 100.0, 0);
	Check(Straight.size() == 2 && Straight[1].X == 0.0 && Straight[1].Y == Eye.Y, "no segments: the straight line");
	// Up a 30 degree slope the drop across the line is the rifleman's rule's: cos 30 of the level one.
	const double C30 = std::cos(Math::Radians(30.0));
	const Vec3 Up30{0.0, std::sin(Math::Radians(30.0)), -C30};
	const std::vector<Vec3> Slope = Ballistics::Path(Eye, Up30, Vec2{}, 300.0, 1e-6, 900.0, 100.0, 4);
	const Vec3 Line = Eye + Up30 * 300.0;
	Near((Line - Slope.back()).Length(), Ballistics::DropAt(300.0, 900.0, 0.0) * C30 - (Ballistics::DropAt(300.0, 900.0, 0.0) - Ballistics::DropAt(300.0, 900.0, 100.0)),
		"up a slope: gravity's part less (the sights' lift as on the level)", 1e-6);
	// The bot's inverse: aiming there, the bullet meets the target.
	const Vec3 Target{5.0, 1.2, -400.0};
	const Vec3 Aim = Ballistics::AimFor(Eye, Target, Gale, 1e-6, 900.0, 100.0);
	const Vec3 U = (Aim - Eye) * (1.0 / (Aim - Eye).Length());
	const std::vector<Vec3> Shot = Ballistics::Path(Eye, U, Gale, (Target - Eye).Length(), 1e-6, 900.0, 100.0, 1);
	Check((Shot.back() - Target).Length() < 0.05, "held over and into the wind: on target (within 5 cm)");
	Check(Ballistics::MostStray(North, Vec2{17.0, 0.0}, 44.0, 3e-6, 400.0, 25.0) > 0.05, "a shotgun's stray at its range, in a gale");
	Near(Ballistics::MostStray(North, Vec2{}, 0.0, 1e-6, 900.0, 100.0), 0.0, "no range: none");
	Check(Ballistics::Path(Eye, Vec3{}, Gale, 300.0, 1e-6, 900.0, 100.0, 6).size() == 1, "no way: the eye only");
}

TEST(weather_rain)
{
	const Balance B;
	// As often as the balance says, out of the clear share: the storms and the dust where they were.
	Balance Dry = B;
	Dry.WeatherRainChance = 0.0;
	int Rains = 0;
	bool bSame = true;
	const int N = 40000;
	for (int64_t P = 0; P < N; ++P)
	{
		const Kind K = KindOf(7, P, B);
		Rains += K == Kind::Rain ? 1 : 0;
		const Kind W = KindOf(7, P, Dry);
		bSame = bSame && (K == Kind::Rain ? W == Kind::Clear : W == K);
	}
	Near(Rains / static_cast<double>(N), B.WeatherRainChance, "rain as often as the balance says", 0.01);
	Check(bSame, "rain only where it was clear");
	Check(std::string(KindName(Kind::Rain)) == "rain", "its name");

	// A rain after a clear period: it comes in over the blend, the ground soaks, then dries after.
	int64_t P = 1;
	while (!(KindOf(7, P, B) == Kind::Rain && KindOf(7, P - 1, B) == Kind::Clear && KindOf(7, P + 1, B) != Kind::Rain) && P < 200000)
	{
		++P;
	}
	Check(P < 200000, "a lone rain found");
	const double L = B.WeatherPeriod;
	const double T0 = static_cast<double>(P) * L;
	const Sky Start = At(T0 + 1.0, 7, B);
	Check(Start.Rain < 0.05 && Start.Wet < 0.01, "a second in: hardly raining, dry ground");
	const Sky Half = At(T0 + B.WeatherWetTime * 0.5, 7, B);
	Check(Half.Rain > 0.99, "past the blend: full rain");
	Near(Half.Wet, 0.5, "half the soaking time: half wet", 1e-6);
	const Sky Late = At(T0 + L - 1.0, 7, B);
	Check(Late.Wet == 1.0 && Late.Dust == 0.0, "late in the rain: soaked, no dust");
	const Sky After = At(T0 + L + B.WeatherBlend * 0.5 + B.WeatherDryTime * 0.5, 7, B);
	Check(After.Rain < 0.01, "the next period: stopped");
	Near(After.Wet, 0.5, "half the drying time: half dry", 1e-6);
	const Sky Long = At(T0 + 2.0 * L - 1.0, 7, B);
	Check(Long.Wet == 0.0, "by the period's end: dry");
	const Sky Next = At(T0 + 2.0 * L + 1.0, 7, B);
	Check(KindOf(7, P + 2, B) == Kind::Rain || Next.Wet == 0.0, "and dry in the period after (no jump)");
	// The drying is held inside one period whatever the balance says.
	Balance Slow = B;
	Slow.WeatherDryTime = 1e9;
	Check(At(T0 + 2.0 * L - 1.0, 7, Slow).Wet < 0.1, "a drying longer than a period is held to it");

	// Its effects: less sight, a cooler body, a thicker fog, footsteps covered.
	const Sky Wet = Held(Kind::Rain, B);
	const Sky Clear = Held(Kind::Clear, B);
	Check(Wet.Now == Kind::Rain && Wet.Rain == 1.0 && Wet.Wet == 1.0 && Wet.Dust == 0.0, "a held rain");
	Near(SightIn(Wet, B), B.WeatherRainSight, "rain: the sight left", 1e-9);
	Near(SightIn(Clear, B), 1.0, "clear: all of it", 1e-9);
	Near(ThirstIn(Wet, B), B.WeatherRainThirst, "rain: thirst slower", 1e-9);
	Near(FogIn(Wet, 0.01, B), B.WeatherRainFog, "rain: its fog", 1e-9);
	Near(FogIn(Clear, 0.01, B), 0.01, "clear: the map's own", 1e-9);
	Near(FogIn(Held(Kind::Storm, B), 0.01, B), B.WeatherStormFog, "a storm: its own fog as before", 1e-9);
	Near(HearingIn(Wet, B), B.WeatherRainHearing, "rain: steps heard nearer", 1e-9);
	Near(SightIn(Held(Kind::Storm, B), B), SightFactor(1.0, B), "a storm: as before", 1e-9);

	// The enemy hears a runner 12 m behind a wall in the clear, not in the rain (15 m x 0.6 = 9 m).
	struct Wall : Ai::IAiWorld
	{
		bool Clear(const Vec3&, const Vec3&) const override { return false; }
	};
	const Wall W;
	Ai::Contact Runner;
	Runner.Id = 2;
	Runner.Position = {0.0, 0.0, 12.0};
	Runner.Speed = 5.6;
	Runner.bSprinting = true;
	Ai::Brain InClear(3);
	InClear.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {Runner}, {}, W);
	Check(InClear.Mode == Ai::State::Investigate, "clear: a sprinter 12 m off is heard");
	Ai::Brain InRain(3);
	InRain.HearScale = HearingIn(Wet, B);
	InRain.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {Runner}, {}, W);
	Check(InRain.Mode == Ai::State::Patrol, "rain: not heard");
	Ai::Brain Odd(3);
	Odd.HearScale = std::nan("");
	Odd.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {Runner}, {}, W);
	Check(Odd.Mode == Ai::State::Investigate, "no number: hears as in the clear");
}

TEST(ballistics_scope_hold)
{
	using namespace Wow::Ballistics;
	const Vec3 North{0.0, 0.0, -1.0};
	// A rifle at 900 m/s set for 100 m, 300 m off in a 10 m/s wind blowing to the right (+X).
	const Hold H = HoldFor(North, {10.0, 0.0}, 300.0, 1.0e-6, 900.0, 100.0);
	Near(H.DropM, DropAt(300.0, 900.0, 100.0), "the drop at the range");
	Near(H.ElevationMil, H.DropM / 300.0 * 1000.0, "hold over: the drop over the range, in mils", 1e-9);
	Check(H.ElevationMil > 1.0 && H.ElevationMil < 1.4, "about 1.2 mil high at 300 m");
	Near(H.DriftM, 0.9, "pushed 0.9 m right", 1e-9);
	Near(H.WindMil, -3.0, "so hold 3 mil left", 1e-9);
	const Hold Near50 = HoldFor(North, {0.0, 0.0}, 50.0, 1.0e-6, 900.0, 100.0);
	Check(Near50.ElevationMil < 0.0, "before the zero the bullet is still rising: hold low");
	const Hold AtZero = HoldFor(North, {0.0, 0.0}, 100.0, 1.0e-6, 900.0, 100.0);
	Near(AtZero.ElevationMil, 0.0, "at the zero: none", 1e-9);
	const Hold Head = HoldFor(North, {0.0, 10.0}, 300.0, 1.0e-6, 900.0, 100.0);
	Near(Head.WindMil, 0.0, "a headwind or tailwind: no wind hold", 1e-9);
	// Up a 30 degree slope gravity pulls across the line less: hold less than level, and the
	// bullet's way (the server's Path) lands where the hold says.
	const Vec3 Up30{0.0, std::sin(Math::Radians(30.0)), -std::cos(Math::Radians(30.0))};
	const Hold Slope = HoldFor(Up30, {0.0, 0.0}, 300.0, 1.0e-6, 900.0, 100.0);
	Check(Slope.ElevationMil > 0.0 && Slope.ElevationMil < H.ElevationMil, "up a slope: less hold than level");
	const auto Way = Path({}, Up30, {0.0, 0.0}, 300.0, 1.0e-6, 900.0, 100.0, 1);
	const Vec3 Aim = Up30 * 300.0;
	Vec3 Across = Vec3{0.0, 1.0, 0.0} - Up30 * Up30.Y;
	Across = Across * (1.0 / Across.Length());
	Near(-(Way.back() - Aim).Dot(Across), Slope.DropM, "the same drop as the server's way", 1e-9);
	const Hold None = HoldFor(North, {10.0, 0.0}, std::nan(""), 1.0e-6, 900.0, 100.0);
	Check(None.Range == 0.0 && None.ElevationMil == 0.0 && None.WindMil == 0.0, "no range: no reading");
}

TEST(weather_times_of_day)
{
	using namespace Wow::Weather;
	const Balance B;
	TimeOfDay T;
	for (const char* Name : {"morning", "noon", "sunset", "night", "rain", "night_rain"})
	{
		Check(TimeNamed(Name, B, T), "a time the Godot version offers");
		const bool bNight = std::string(Name).find("night") == 0;
		Check(Wow::Needs::IsNight(T.Hour, B) == bNight, "the needs' night is the lamps' night");
		Check(Sun(T.Hour, 0.0, B).bMoon == bNight, "the moon's light by night only");
		Check(Sun(T.Hour, 0.0, B).Light > 0.0, "and never pitch dark");
		Check(T.bRain == (std::string(Name).find("rain") != std::string::npos), "rain where it says so");
	}
	T.Hour = 3.0;
	Check(!TimeNamed("", B, T) && !TimeNamed("dawn", B, T) && T.Hour == 3.0, "no such time: nothing changed");
}
