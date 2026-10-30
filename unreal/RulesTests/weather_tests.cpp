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
	Near(Odd.Thirst, Dry.Thirst, "a scale under 1 never slows thirst");
}
