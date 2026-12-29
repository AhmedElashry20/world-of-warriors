#include "WowAmbience.h"

#include <algorithm>
#include <cmath>

namespace Wow::Ambience
{

namespace
{

double Unit(double V)
{
	return std::isfinite(V) ? std::min(std::max(V, 0.0), 1.0) : 0.0;
}

double Db(double Share)
{
	return Share > 1e-4 ? 20.0 * std::log10(Share) : -80.0;
}

// The same share of places every time: a city that has half of a thing has it at the same doors.
double Own(const Vec3& P, std::size_t Salt)
{
	const double V = std::sin(P.X * 12.9898 + P.Z * 78.233 + static_cast<double>(Salt) * 37.719) * 43758.5453;
	return V - std::floor(V);
}

bool KindOfWord(const std::string& W, Kind& Out)
{
	static const std::pair<const char*, Kind> Words[] = {
		{"loop", Kind::Loop}, {"once", Kind::Once}, {"far", Kind::Far}, {"bed", Kind::Bed}, {"moving", Kind::Moving}};
	for (const auto& P : Words)
	{
		if (W == P.first)
		{
			Out = P.second;
			return true;
		}
	}
	return false;
}

bool NatureOfWord(const std::string& W, Nature& Out)
{
	static const std::pair<const char*, Nature> Words[] = {{"people", Nature::People}, {"bird", Nature::Bird}, {"beast", Nature::Beast},
		{"machine", Nature::Machine}, {"water", Nature::Water}, {"air", Nature::Air}, {"music", Nature::Music}};
	for (const auto& P : Words)
	{
		if (W == P.first)
		{
			Out = P.second;
			return true;
		}
	}
	return false;
}

const std::vector<Place> NoPlaces;

} // namespace

double BareWind(double Strength)
{
	const double S = std::isfinite(Strength) ? std::min(std::max(Strength, 0.0), 1.0) : 0.0;
	return -20.0 * (1.0 - S) * (1.0 - 0.35 * S);
}

double StormComing(bool bWorse, double NextIn)
{
	return bWorse && std::isfinite(NextIn) ? Unit(1.0 - NextIn / StormAhead) : 0.0;
}

double WindFelt(double Wind, double Coming)
{
	const double W = std::isfinite(Wind) ? std::max(Wind, 0.0) : 0.0;
	// (Up to a fresh breeze before the first drop; a wind already stronger stays as it is.)
	return std::max(W, W + (11.0 - W) * Unit(Coming) * 0.8);
}

double ByHour(const std::vector<std::pair<double, double>>& Hours, double Hour)
{
	if (Hours.empty())
	{
		return 1.0;
	}
	double H = std::isfinite(Hour) ? std::fmod(Hour, 24.0) : 17.0;
	H += H < 0.0 ? 24.0 : 0.0;
	for (std::size_t I = 0; I < Hours.size(); ++I)
	{
		const std::pair<double, double>& A = Hours[I];
		const bool bLast = I + 1 == Hours.size();
		const std::pair<double, double>& B = bLast ? Hours[0] : Hours[I + 1];
		const double End = bLast ? B.first + 24.0 : B.first;
		const double At = H < A.first ? H + 24.0 : H;
		if (At >= A.first && At < End)
		{
			return Math::Lerp(A.second, B.second, (At - A.first) / std::max(End - A.first, 1e-9));
		}
	}
	return Hours.back().second;
}

double FallOff(double Distance, double Near, double Reach)
{
	const double D = std::max(Distance, Near);
	if (D >= Reach)
	{
		return -80.0;
	}
	// Six dB for each doubling, and the last three tenths of the way out to silence.
	const double Edge = Unit((Reach - D) / std::max(Reach * 0.3, 1e-6));
	return -20.0 * std::log10(D / Near) + Db(Edge * Edge * (3.0 - 2.0 * Edge));
}

int Scene::ListOf(const std::string& PlaceKind)
{
	for (std::size_t I = 0; I < Lists.size(); ++I)
	{
		if (Lists[I].first == PlaceKind)
		{
			return static_cast<int>(I);
		}
	}
	Lists.emplace_back(PlaceKind, std::vector<Place>());
	return static_cast<int>(Lists.size()) - 1;
}

bool Scene::Load(const Json::Value& Sounds, const Json::Value& CityData, uint64_t Seed, std::string* Error)
{
	auto Fail = [this, Error](const std::string& Why) {
		if (Error)
		{
			*Error = Why;
		}
		Table.clear();
		return false;
	};
	*this = Scene();
	Rng = Math::Random(Seed);
	if (CityData.K != Json::Value::Kind::Object || Sounds["sounds"].K != Json::Value::Kind::List)
	{
		return Fail("no city, or no table of sounds");
	}
	Name = CityData["city"].Str();
	const Json::Value& Where = CityData["places"];
	for (const auto& L : Where.O)
	{
		std::vector<Place>& List = Lists[static_cast<std::size_t>(ListOf(L.first))].second;
		for (const Json::Value& P : L.second.L)
		{
			Place One;
			One.At = {P.At(0).Num(), P.At(1).Num(), P.At(2).Num()};
			if (P.Size() >= 5)
			{
				One.DirX = P.At(3).Num();
				One.DirZ = P.At(4).Num();
			}
			else if (P.Size() == 4)
			{
				One.Size = P.At(3).Num();
			}
			List.push_back(One);
		}
	}
	// How much of a sound this city has: by its name, else its region, its way of building, its water.
	const std::string Names[4] = {Name, CityData["region"].Str(), CityData["style"].Str(), "water:" + CityData["water"].Str()};
	for (const Json::Value& V : Sounds["sounds"].L)
	{
		Sound S;
		S.Id = V["id"].Str();
		S.Key = V.Has("key") ? V["key"].Str() : S.Id;
		if (S.Id.empty() || !KindOfWord(V["kind"].Str(), S.How) || !NatureOfWord(V["of"].Str(), S.Of))
		{
			return Fail("a sound without a name, a kind or a nature: \"" + S.Id + "\"");
		}
		if (V.Has("where"))
		{
			const Json::Value& W = V["where"];
			S.Weight = W["*"].Num(0.0);
			for (const std::string& N : Names)
			{
				if (W.Has(N))
				{
					S.Weight = W[N].Num();
					break;
				}
			}
		}
		if (S.Weight <= 0.0)
		{
			continue;
		}
		S.Takes = std::max(V["takes"].Int(1), 1);
		S.At = V["at"].Str();
		S.Db = V["db"].Num(S.Db);
		S.Near = std::max(V["near"].Num(S.Near), 0.1);
		S.Reach = V["reach"].Num(S.Reach);
		S.Least = V["least"].Num(0.0);
		S.GapLow = std::max(V["gap"].At(0).Num(S.GapLow), 0.05);
		S.GapHigh = std::max(V["gap"].At(1).Num(S.GapHigh), S.GapLow);
		S.Most = std::max(V["most"].Int(1), 1);
		S.Places = std::max(V["places"].Int(S.Places), 1);
		S.Long = std::max(V["long"].Num(S.Long), 0.05);
		S.Loud = V["loud"].Num(S.Loud);
		S.Speed = V["speed"].Num(0.0);
		S.WindFrom = V["wind"].At(0).Num(0.0);
		S.WindFull = V["wind"].At(1).Num(0.0);
		S.CalmTo = V["calm"].At(0).Num(0.0);
		S.CalmEnd = V["calm"].At(1).Num(0.0);
		S.RainFrom = V["rain_from"].Num(0.0);
		S.RainFactor = V["rain"].Num(1.0);
		S.StormFactor = V["storm"].Num(1.0);
		S.DustFactor = V["dust"].Num(0.0);
		S.InDb = V["in"].Num(0.0);
		const Json::Value& Day = V["hours"].K == Json::Value::Kind::Text ? Sounds["hours"][V["hours"].Str()] : V["hours"];
		if (V.Has("hours") && Day.Size() == 0)
		{
			return Fail("\"" + S.Id + "\": no such hours");
		}
		for (const Json::Value& H : Day.L)
		{
			S.Hours.emplace_back(H.At(0).Num(), H.At(1).Num());
		}
		if (S.How == Kind::Loop || S.How == Kind::Once || S.How == Kind::Moving)
		{
			if (S.At.empty())
			{
				return Fail("\"" + S.Id + "\": sounds at a place, and names none");
			}
			S.PlaceList = ListOf(S.At);
		}
		Table.push_back(S);
	}
	LastTake.assign(Table.size(), -1);
	TakeBefore.assign(Table.size(), -1);
	// (Sounding from the first moment: nobody waits for a city to begin.)
	Left = 0.0;
	return true;
}

const std::vector<Place>& Scene::PlacesOf(const std::string& PlaceKind) const
{
	for (const auto& L : Lists)
	{
		if (L.first == PlaceKind)
		{
			return L.second;
		}
	}
	return NoPlaces;
}

void Scene::Add(const std::string& PlaceKind, const Place& P)
{
	Lists[static_cast<std::size_t>(ListOf(PlaceKind))].second.push_back(P);
}

void Scene::Bang(const Vec3& Where, double Within)
{
	if (Within <= 0.0)
	{
		return;
	}
	for (FBang& B : Bangs)
	{
		// (A burst is one fright, not thirty.)
		if ((B.At - Where).Length() < 12.0 && std::fabs(B.Within - Within) < 1.0)
		{
			B.At = Where;
			B.Age = 0.0;
			return;
		}
	}
	if (Bangs.size() >= 24)
	{
		Bangs.erase(std::max_element(Bangs.begin(), Bangs.end(), [](const FBang& A, const FBang& B) { return A.Age < B.Age; }));
	}
	Bangs.push_back({Where, Within, 0.0});
}

double Scene::Hushed(const Vec3& At) const
{
	double Most = 0.0;
	for (const FBang& B : Bangs)
	{
		const double D = (B.At - At).Length();
		if (D >= B.Within)
		{
			continue;
		}
		const double Back = B.Age <= HushSeconds ? 1.0 : Unit(1.0 - (B.Age - HushSeconds) / ReturnSeconds);
		// Near it, silence; towards its reach, some go on.
		Most = std::max(Most, Back * Unit((B.Within - D) / (B.Within * 0.3)));
	}
	return Most;
}

double Scene::HushDb(const Sound& S, const Vec3& At) const
{
	switch (S.Of)
	{
	case Nature::People:
	case Nature::Bird:
	case Nature::Beast:
		return -70.0 * Hushed(At);
	default:
		return 0.0;
	}
}

double Scene::Share(const Sound& S, const Air& A) const
{
	double Out = ByHour(S.Hours, A.Hour);
	const double Wind = WindFelt(A.Wind, A.Coming);
	if (S.WindFull > 0.0)
	{
		Out *= Unit((Wind - S.WindFrom) / std::max(S.WindFull - S.WindFrom, 0.01) + S.DustFactor * A.Dust);
	}
	if (S.CalmEnd > 0.0)
	{
		Out *= Unit((S.CalmEnd - Wind) / std::max(S.CalmEnd - S.CalmTo, 0.01));
	}
	if (S.RainFrom > 0.0)
	{
		Out *= Unit((A.Rain - S.RainFrom) / 0.4);
	}
	Out *= Math::Lerp(1.0, S.RainFactor, Unit(A.Rain));
	Out *= Math::Lerp(1.0, S.StormFactor, Unit(A.Coming));
	return std::max(Out, 0.0);
}

int Scene::PickTake(int SoundIndex)
{
	const std::size_t I = static_cast<std::size_t>(SoundIndex);
	const int Takes = Table[I].Takes;
	int T = 0;
	// Not one of the last two (where there are others).
	for (int Try = 0; Try < 8; ++Try)
	{
		T = static_cast<int>(Rng.Unit() * Takes);
		if (Takes < 2 || (T != LastTake[I] && (Takes < 3 || T != TakeBefore[I])))
		{
			break;
		}
	}
	TakeBefore[I] = LastTake[I];
	LastTake[I] = T;
	return T;
}

void Scene::Weigh(FLive& L, const Vec3& Ear, const Air& A) const
{
	const Sound& S = Table[static_cast<std::size_t>(L.V.Sound)];
	double Out = S.Db + L.Base + S.InDb * Unit(A.Enclosure);
	if (S.How == Kind::Bed)
	{
		Out += Db(Share(S, A)) + HushDb(S, Ear);
	}
	else
	{
		L.V.Distance = (L.V.At - Ear).Length();
		Out += FallOff(L.V.Distance, S.Near, S.Reach) + HushDb(S, L.V.At);
		// (What goes on follows the hour and the wind; what has begun is let finish.)
		Out += S.How == Kind::Loop ? Db(std::min(Share(S, A), 1.0)) : 0.0;
	}
	L.V.Db = Out;
}

void Scene::Look(double Dt, const Vec3& Ear, const Air& A)
{
	std::vector<std::pair<double, std::size_t>> Around;   // (metres, place)
	for (std::size_t I = 0; I < Table.size(); ++I)
	{
		const Sound& S = Table[I];
		const int Index = static_cast<int>(I);
		int Now = 0;
		for (const FLive& L : Live)
		{
			Now += L.V.Sound == Index ? 1 : 0;
		}
		const double Much = Share(S, A);
		if (S.How == Kind::Bed)
		{
			if (Now == 0 && Much * S.Weight > 0.02)
			{
				FLive L;
				L.V.Id = NextId++;
				L.V.Sound = Index;
				L.V.Take = PickTake(Index);
				L.V.bLoop = true;
				L.V.bFlat = true;
				L.Base = Db(std::min(S.Weight, 1.5));
				Live.push_back(L);
			}
			continue;
		}
		if (S.How == Kind::Far)
		{
			// Somewhere out there: the farther ones the likelier (there is more city there).
			const double Rate = Much * S.Weight / (0.5 * (S.GapLow + S.GapHigh));
			if (Now < S.Most && Rng.Unit() < Rate * Dt)
			{
				const double Turn = Rng.Range(0.0, 6.28318530718);
				const double D = std::max(S.Least, S.Near) + (S.Reach * 0.85 - std::max(S.Least, S.Near)) * std::sqrt(Rng.Unit());
				FLive L;
				L.V.At = {Ear.X + D * std::cos(Turn), Ear.Y + 4.0, Ear.Z + D * std::sin(Turn)};
				if (Hushed(L.V.At) > 0.3 && (S.Of == Nature::People || S.Of == Nature::Bird || S.Of == Nature::Beast))
				{
					continue;
				}
				L.V.Id = NextId++;
				L.V.Sound = Index;
				L.V.Take = PickTake(Index);
				L.V.Pitch = Rng.Range(0.96, 1.04);
				Live.push_back(L);
			}
			continue;
		}
		if (S.PlaceList < 0 || Much <= 0.0)
		{
			continue;
		}
		const std::vector<Place>& List = Lists[static_cast<std::size_t>(S.PlaceList)].second;
		Around.clear();
		for (std::size_t P = 0; P < List.size(); ++P)
		{
			const double D = (List[P].At - Ear).Length();
			// (Only so many of a city's doors have it, always the same ones.)
			if (D < S.Reach * 0.92 && D >= S.Least && (S.Weight >= 1.0 || Own(List[P].At, I) < S.Weight))
			{
				Around.emplace_back(D, P);
			}
		}
		if (Around.empty())
		{
			continue;
		}
		if (S.How == Kind::Loop)
		{
			std::sort(Around.begin(), Around.end());
			for (std::size_t K = 0; K < Around.size() && Now < S.Most && K < static_cast<std::size_t>(S.Most); ++K)
			{
				const Place& P = List[Around[K].second];
				bool bThere = false;
				for (const FLive& L : Live)
				{
					bThere = bThere || (L.V.Sound == Index && (L.V.At - P.At).Length() < 0.01);
				}
				if (bThere || Db(Much) + S.Db + FallOff(Around[K].first, S.Near, S.Reach) + HushDb(S, P.At) < FloorDb)
				{
					continue;
				}
				FLive L;
				L.V.Id = NextId++;
				L.V.Sound = Index;
				L.V.At = P.At;
				L.V.bLoop = true;
				// (Each place its own take and pitch, the same whenever one comes back to it.)
				L.V.Take = static_cast<int>(Own(P.At, I + 11) * S.Takes) % S.Takes;
				L.V.Pitch = S.Of == Nature::Music ? 1.0 : 0.95 + 0.1 * Own(P.At, I + 5);
				L.Base = P.Size > 0.0 ? 10.0 * std::log10(std::min(std::max(P.Size / 18.0, 0.3), 2.5)) : 0.0;
				Live.push_back(L);
				++Now;
			}
			continue;
		}
		// Now and then, at one of those in earshot.
		const double Many = static_cast<double>(std::min(static_cast<int>(Around.size()), S.Places));
		const double Rate = Many * Much / (0.5 * (S.GapLow + S.GapHigh));
		if (Now >= S.Most || Rng.Unit() >= Rate * Dt)
		{
			continue;
		}
		const Place& P = List[Around[static_cast<std::size_t>(Rng.Unit() * static_cast<double>(Around.size()))].second];
		const bool bAlive = S.Of == Nature::People || S.Of == Nature::Bird || S.Of == Nature::Beast;
		if (bAlive && Rng.Unit() < Hushed(P.At) * 1.6)
		{
			continue;
		}
		FLive L;
		L.V.Id = NextId++;
		L.V.Sound = Index;
		L.V.Take = PickTake(Index);
		L.V.At = P.At;
		L.V.Pitch = Rng.Range(0.95, 1.05);
		L.Base = Rng.Range(-3.0, 0.0);
		if (S.How == Kind::Moving)
		{
			const double Way = Rng.Unit() < 0.5 ? -1.0 : 1.0;
			L.Way = Vec3{P.DirX * Way, 0.0, P.DirZ * Way} * S.Speed;
			L.V.At = P.At - L.Way * (S.Long * 0.5);
		}
		Live.push_back(L);
	}
}

void Scene::Step(double Dt, const Vec3& Ear, const Air& A)
{
	if (!IsLoaded() || !(Dt > 0.0) || !std::isfinite(Dt))
	{
		return;
	}
	Dt = std::min(Dt, 1.0);
	for (FBang& B : Bangs)
	{
		B.Age += Dt;
	}
	Bangs.erase(std::remove_if(Bangs.begin(), Bangs.end(), [](const FBang& B) { return B.Age > HushSeconds + ReturnSeconds; }), Bangs.end());
	for (FLive& L : Live)
	{
		L.Age += Dt;
		L.V.At += L.Way * Dt;
	}
	Left -= Dt;
	Waited += Dt;
	if (Left <= 0.0)
	{
		Look(Waited, Ear, A);
		Left = Every;
		Waited = 0.0;
	}
	for (FLive& L : Live)
	{
		Weigh(L, Ear, A);
	}
	Live.erase(std::remove_if(Live.begin(), Live.end(),
				   [this](const FLive& L) {
					   const Sound& S = Table[static_cast<std::size_t>(L.V.Sound)];
					   return (!L.V.bLoop && L.Age * L.V.Pitch > S.Long) || L.V.Db < FloorDb - 1.0;
				   }),
		Live.end());
	// The loudest of them, in the order they began.
	Heard.clear();
	if (Live.size() > static_cast<std::size_t>(MaxVoices))
	{
		std::vector<double> Loud;
		Loud.reserve(Live.size());
		for (const FLive& L : Live)
		{
			// (The city's own beds and what is already sounding are kept before a new one.)
			Loud.push_back(L.V.Db + (L.V.bFlat ? 100.0 : 0.0) + (L.bTold ? 3.0 : 0.0));
		}
		std::vector<double> Order = Loud;
		std::nth_element(Order.begin(), Order.begin() + MaxVoices - 1, Order.end(), [](double X, double Y) { return X > Y; });
		const double Least = Order[static_cast<std::size_t>(MaxVoices) - 1];
		std::vector<FLive> Kept;
		for (std::size_t I = 0; I < Live.size(); ++I)
		{
			if (Loud[I] >= Least && Kept.size() < static_cast<std::size_t>(MaxVoices))
			{
				Kept.push_back(Live[I]);
			}
		}
		Live.swap(Kept);
	}
	for (FLive& L : Live)
	{
		L.bTold = true;
		Heard.push_back(L.V);
	}
}

} // namespace Wow::Ambience
