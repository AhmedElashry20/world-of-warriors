#include "WowWardrobe.h"

#include "WowJson.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>

namespace Wow::Store
{

namespace
{
	constexpr int MostPrice = 100000;
	constexpr std::size_t MostSeen = 128;
	constexpr double MostXp = 1.0e12;

	int Whole(const Json::Value& V, int Or = 0)
	{
		const double N = V.Num(Or);
		return std::isfinite(N) && std::abs(N) < 2.0e9 ? static_cast<int>(N) : Or;
	}
	long long Large(const Json::Value& V, long long Or = 0)
	{
		const double N = V.Num(static_cast<double>(Or));
		return std::isfinite(N) ? static_cast<long long>(std::clamp(N, 0.0, MostXp)) : Or;
	}
	template <class T>
	bool Has(const std::vector<T>& In, const T& What) { return std::find(In.begin(), In.end(), What) != In.end(); }

	bool Split(const std::string& Grant, std::string& Kind, std::string& What)
	{
		const std::size_t At = Grant.find(':');
		if (At == std::string::npos || At == 0)
		{
			return false;
		}
		Kind = Grant.substr(0, At);
		What = Grant.substr(At + 1);
		return true;
	}

	void Unlock(State& S, const Catalog& C, const std::string& Grant)
	{
		for (const std::string& P : C.Pieces(Grant))
		{
			// (A set's free pieces are everybody's: not written down as his.)
			if (C.Locked.count(P) != 0 && !S.Owns(P))
			{
				S.Owned.push_back(P);
			}
		}
	}

	// A reward handed over; a look that is owned already pays its price in stars. What was given.
	LevelPay Give(State& S, const Catalog& C, const Reward& R)
	{
		LevelPay Out;
		Out.Stars = R.Stars;
		if (!R.Grant.empty())
		{
			if (OwnsAll(S, C, R.Grant))
			{
				Out.Stars += C.StarValue(R.Grant);
			}
			else
			{
				Out.Grant = R.Grant;
				Unlock(S, C, R.Grant);
			}
		}
		S.Stars += Out.Stars;
		S.Elite += R.Elite;
		return Out;
	}

	// Whether `What` was counted before; it is from now on.
	bool Before(State& S, const std::string& What)
	{
		if (Has(S.Seen, What))
		{
			return true;
		}
		S.Seen.push_back(What);
		if (S.Seen.size() > MostSeen)
		{
			S.Seen.erase(S.Seen.begin(), S.Seen.end() - static_cast<std::ptrdiff_t>(MostSeen));
		}
		return false;
	}

	bool ReadSeason(const Json::Value& V, const Catalog& C, Season& Out, int& Dropped)
	{
		Out = Season();
		Out.Id = V["id"].Str();
		Out.Name = V["name"].Str();
		Out.Tiers = std::clamp(Whole(V["tiers"]), 0, 200);
		Out.XpPerTier = std::clamp(Whole(V["xp_per_tier"]), 0, 100000);
		Out.PaidPrice = std::clamp(Whole(V["premium_gold"]), 0, MostPrice);
		if (Out.Id.empty() || Out.Tiers <= 0 || Out.XpPerTier <= 0)
		{
			return false;
		}
		for (const bool bPaid : {false, true})
		{
			std::map<int, Reward>& Track = bPaid ? Out.Paid : Out.Free;
			for (const Json::Value& One : V[bPaid ? "paid" : "free"].L)
			{
				Reward R;
				R.Tier = Whole(One["tier"]);
				R.Stars = Whole(One["stars"]);
				R.Elite = Whole(One["gold"]);
				R.Grant = One["grant"].Str();
				const bool bFits = R.Tier >= 1 && R.Tier <= Out.Tiers && Track.count(R.Tier) == 0 && R.Stars >= 0 && R.Elite >= 0 && R.Stars <= MostPrice && R.Elite <= MostPrice
					&& (R.Grant.empty() ? (R.Stars > 0) != (R.Elite > 0) : R.Stars == 0 && R.Elite == 0 && C.GrantFits(R.Grant));
				if (bFits)
				{
					Track[R.Tier] = R;
				}
				else
				{
					++Dropped;
				}
			}
		}
		return true;
	}

	std::string Quoted(const std::string& S)
	{
		std::string Out = "\"";
		for (const char Ch : S)
		{
			if (Ch == '"' || Ch == '\\')
			{
				Out += '\\';
			}
			// (Names and numbers of ours: nothing under a space belongs in them.)
			Out += static_cast<unsigned char>(Ch) < 0x20 ? ' ' : Ch;
		}
		return Out + "\"";
	}
}

// ---------------------------------------------------------------- The wardrobe and the catalog

const Wardrobe::Choice* Wardrobe::Find(const std::string& Slot, const std::string& Name) const
{
	const auto It = Choices.find(Slot);
	if (It == Choices.end())
	{
		return nullptr;
	}
	const auto At = std::find_if(It->second.begin(), It->second.end(), [&Name](const Choice& C) { return C.Name == Name; });
	return At != It->second.end() ? &*At : nullptr;
}

unsigned Wardrobe::Choice::Shown() const
{
	if (Stops.size() != 4)
	{
		return 0x5F6244u;
	}
	if (Main >= 0)
	{
		return Stops[static_cast<std::size_t>(Main)];
	}
	const unsigned A = Stops[1], B = Stops[2];
	return ((((A >> 16) & 0xFF) + ((B >> 16) & 0xFF)) / 2 << 16) | ((((A >> 8) & 0xFF) + ((B >> 8) & 0xFF)) / 2 << 8) | (((A & 0xFF) + (B & 0xFF)) / 2);
}

std::vector<unsigned char> Wardrobe::Pack(const Outfit& O) const
{
	std::vector<unsigned char> Out;
	for (const std::string& Slot : Slots)
	{
		const auto Worn = O.find(Slot);
		const Choice* C = Worn != O.end() ? Find(Slot, Worn->second) : nullptr;
		Out.push_back(C ? static_cast<unsigned char>(C - Choices.at(Slot).data()) : 0);
	}
	return Out;
}

Outfit Wardrobe::Unpack(const std::vector<unsigned char>& Numbers) const
{
	Outfit Out;
	for (std::size_t I = 0; I < Slots.size() && I < Numbers.size(); ++I)
	{
		const std::vector<Choice>& All = Choices.at(Slots[I]);
		if (Numbers[I] < All.size() && !All[Numbers[I]].Stops.empty())
		{
			Out[Slots[I]] = All[Numbers[I]].Name;
		}
	}
	return Out;
}

int CellOf(const Wardrobe::Choice& C, int Across, int Cells, int Along, int Rows)
{
	if (C.Turns.empty())
	{
		return Across % 2 == 0 ? 0 : 3;
	}
	const int Aside = std::abs(Across - Cells / 2);
	int I = 0;
	if (C.Figure == "chevron")
	{
		I = Along + Aside * C.Slope;
	}
	else if (C.Figure == "diamond")
	{
		I = static_cast<int>(std::abs(Along - (Rows - 1) * 0.5)) + Aside;
	}
	else if (C.Figure == "check")
	{
		I = (Along / 2 + Aside) % 2 * 2 + Along % 2;
	}
	else
	{
		I = Along == 0 ? 0 : 1 + Aside % 2 + (Along > Rows / 2 ? 2 : 0);
	}
	return C.Turns[static_cast<std::size_t>(I) % C.Turns.size()] - '0';
}

bool Wardrobe::Choice::IsSober(bool* bEarth) const
{
	constexpr double Grey = 0.14, Earth = 0.30;    // (between the strongest and the weakest of its red, green and blue)
	bool bAll = true, bWarm = false;
	double Light = 0.0;
	for (const unsigned C : Stops)
	{
		const double R = (C >> 16 & 255u) / 255.0, G = (C >> 8 & 255u) / 255.0, B = (C & 255u) / 255.0;
		const double Most = std::max({R, G, B}), Off = Most - std::min({R, G, B});
		// Sand is half-way from red to yellow, or nearer yellow; the last green is not half-way from green to blue.
		const bool bSand = Most == R && G >= B && (G - B) >= 0.5 * Off;
		const bool bGreen = Most == G && (R >= B || B - R < 0.2 * Off);
		Light += Most / static_cast<double>(Stops.size());
		bAll = bAll && (Off <= Grey || (Off <= Earth && (bSand || bGreen)));
		bWarm = bWarm || (Off > 0.07 && (bSand || bGreen));
	}
	if (bEarth)
	{
		*bEarth = bWarm;
	}
	return bAll && Light < 0.72;    // (nor snow: there is none here)
}

Outfit OfBot(const Wardrobe& W, unsigned Number)
{
	unsigned Seed = Number * 4099u + 17u;
	const auto Next = [&Seed](unsigned Of) {
		// (splitmix's mixing: the next of the row, the same everywhere.)
		Seed += 0x9E3779B9u;
		unsigned Z = Seed;
		Z = (Z ^ (Z >> 16)) * 0x85EBCA6Bu;
		Z = (Z ^ (Z >> 13)) * 0xC2B2AE35u;
		return (Z ^ (Z >> 16)) % std::max(1u, Of);
	};
	std::vector<const Wardrobe::Set*> Whole;
	for (const Wardrobe::Set& S : W.Sets)
	{
		// (What is round his neck may be red and white: a shemagh is.)
		const bool bNot = std::any_of(S.Pieces.begin(), S.Pieces.end(), [&W](const auto& P) {
			const Wardrobe::Choice* C = P.first == "gun" || P.first == "chute" ? nullptr : W.Find(P.first, P.second);
			return C && (!C->City.empty() || (P.first != "face" && !C->IsSober()));
		});
		if (!S.Pieces.empty() && !bNot && !S.bCivilian)
		{
			Whole.push_back(&S);
		}
	}
	if (Next(10) < 4 || Whole.empty())
	{
		return {};
	}
	Outfit Out = Whole[Next(static_cast<unsigned>(Whole.size()))]->Pieces;
	const auto Tops = W.Choices.find("top");
	if (Next(3) == 0 && Tops != W.Choices.end())
	{
		bool bEarth = false;
		if (const auto Legs = Out.find("pants"); Legs != Out.end())
		{
			if (const Wardrobe::Choice* C = W.Find("pants", Legs->second))
			{
				C->IsSober(&bEarth);
			}
		}
		std::vector<const Wardrobe::Choice*> Plain;
		for (const Wardrobe::Choice& C : Tops->second)
		{
			bool bToo = false;
			if (C.City.empty() && !C.Stops.empty() && C.Name.compare(0, 4, "civ_") != 0 && C.IsSober(&bToo) && bToo == bEarth)
			{
				Plain.push_back(&C);
			}
		}
		if (!Plain.empty())
		{
			Out["top"] = Plain[Next(static_cast<unsigned>(Plain.size()))]->Name;
		}
	}
	Out.erase("gun");
	Out.erase("chute");
	return Out;
}

const Wardrobe::Set* Wardrobe::SetOf(const std::string& Name) const
{
	const auto At = std::find_if(Sets.begin(), Sets.end(), [&Name](const Set& S) { return S.Name == Name; });
	return At != Sets.end() ? &*At : nullptr;
}

bool ReadWardrobe(const std::string& Text, Wardrobe& Out, std::string* Why)
{
	const auto Bad = [Why](const std::string& What) {
		if (Why)
		{
			*Why = What;
		}
		return false;
	};
	Json::Value Root;
	std::string Error;
	if (!Json::Parse(Text, Root, &Error))
	{
		return Bad(Error);
	}
	Wardrobe New;
	for (const Json::Value& Slot : Root["slots"].L)
	{
		const std::string& Name = Slot["slot"].Str();
		if (Name.empty() || New.Choices.count(Name) != 0)
		{
			return Bad("a slot without a name of its own");
		}
		New.Slots.push_back(Name);
		std::vector<Wardrobe::Choice>& All = New.Choices[Name];
		for (const Json::Value& One : Slot["choices"].L)
		{
			Wardrobe::Choice C;
			C.Name = One["name"].Str();
			C.bStore = One["store"].Truth();
			for (const Json::Value& Stop : One["stops"].L)
			{
				C.Stops.push_back(static_cast<unsigned>(std::strtoul(Stop.Str().c_str(), nullptr, 16)) & 0xFFFFFFu);
			}
			C.City = One["city"].Str();
			C.Main = C.City.empty() ? -1 : std::clamp(Whole(One["main"]), 0, 3);
			C.Print = One["print"].Str();
			C.Figure = One["figure"].Str();
			C.Turns = One["turns"].Str();
			C.Slope = std::clamp(Whole(One["slope"]), 0, 9);
			C.bBody = One["body"].Truth();
			if (C.Turns.find_first_not_of("0123") != std::string::npos || C.Turns.empty() != C.Figure.empty())
			{
				return Bad(Name + ": how " + C.Name + " lies");
			}
			if (C.Name.empty() || New.Find(Name, C.Name) || (C.Name == "default") != C.Stops.empty() || (!C.Stops.empty() && C.Stops.size() != 4))
			{
				return Bad(Name + ": a choice (" + C.Name + ")");
			}
			All.push_back(C);
		}
		if (All.size() > 250)
		{
			return Bad(Name + ": more choices than a byte tells apart");
		}
		if (!New.Find(Name, "default"))
		{
			return Bad(Name + ": nothing as issued");
		}
	}
	for (const Json::Value& One : Root["sets"].L)
	{
		Wardrobe::Set S;
		S.Name = One["name"].Str();
		S.bFree = One["free"].Truth();
		S.bCivilian = One["civilian"].Truth();
		for (const auto& [Slot, Choice] : One["pieces"].O)
		{
			if (!New.Find(Slot, Choice.Str()))
			{
				return Bad(S.Name + ": " + Slot + ":" + Choice.Str());
			}
			S.Pieces[Slot] = Choice.Str();
		}
		if (S.Name.empty() || New.SetOf(S.Name))
		{
			return Bad("a set without a name of its own");
		}
		New.Sets.push_back(S);
	}
	if (New.Slots.empty())
	{
		return Bad("no slots");
	}
	Out = std::move(New);
	return true;
}

const Item* Catalog::Find(const std::string& Id) const
{
	const auto At = std::find_if(Items.begin(), Items.end(), [&Id](const Item& I) { return I.Id == Id; });
	return At != Items.end() ? &*At : nullptr;
}

bool Catalog::GrantFits(const std::string& Grant) const
{
	std::string Kind, What;
	if (!Split(Grant, Kind, What))
	{
		return false;
	}
	if (Kind == "set")
	{
		const Wardrobe::Set* S = Wear.SetOf(What);
		return S && !S->bFree;
	}
	return What != "default" && Wear.Find(Kind, What) != nullptr;
}

bool Catalog::IsDrawn(const std::string& Grant) const
{
	const std::vector<std::string> All = Pieces(Grant);
	return std::none_of(All.begin(), All.end(), [this](const std::string& P) {
		std::string Slot, Name;
		const Wardrobe::Choice* C = Split(P, Slot, Name) ? Wear.Find(Slot, Name) : nullptr;
		return C && C->bBody;
	});
}

std::vector<std::string> Catalog::Pieces(const std::string& Grant) const
{
	std::vector<std::string> Out = {Grant};
	std::string Kind, What;
	if (Split(Grant, Kind, What) && Kind == "set")
	{
		if (const Wardrobe::Set* S = Wear.SetOf(What))
		{
			for (const auto& [Slot, Choice] : S->Pieces)
			{
				Out.push_back(Slot + ":" + Choice);
			}
		}
	}
	return Out;
}

int Catalog::StarValue(const std::string& Grant) const
{
	const auto At = std::find_if(Items.begin(), Items.end(), [&Grant](const Item& I) { return I.Grant == Grant; });
	return At != Items.end() ? At->Stars : 0;
}

bool ReadCatalog(const std::string& Text, const Wardrobe& Wear, Catalog& Out, int* Dropped, std::string* Why)
{
	int Left = 0;
	Json::Value Root;
	if (!Json::Parse(Text, Root, Why))
	{
		return false;
	}
	Catalog C;
	C.Wear = Wear;
	static const std::vector<std::string> Sides = {"cities", "civilian", "military", "weapons", "chutes"};
	for (const Json::Value& One : Root["items"].L)
	{
		Item I;
		I.Id = One["id"].Str();
		I.Grant = One["grant"].Str();
		I.Stars = Whole(One["stars"]);
		I.Elite = Whole(One["gold"]);
		I.Side = One["tab"].Str();
		if (I.Id.empty() || C.Find(I.Id) || !C.GrantFits(I.Grant) || I.Stars < 0 || I.Elite < 0 || (I.Stars > 0) == (I.Elite > 0) || I.Stars > MostPrice || I.Elite > MostPrice || !Has(Sides, I.Side))
		{
			++Left;
			continue;
		}
		C.Items.push_back(I);
	}
	for (const Json::Value& One : Root["gold_packs"].L)
	{
		const Catalog::Pack P{One["sku"].Str(), Whole(One["gold"])};
		if (P.Sku.empty() || P.Elite <= 0)
		{
			++Left;
			continue;
		}
		C.Packs.push_back(P);
	}
	if (!ReadSeason(Root["season"], C, C.Now, Left))
	{
		C.Now = Season();
	}
	for (const Json::Value& One : Root["past_seasons"].L)
	{
		Season Old;
		if (ReadSeason(One, C, Old, Left))
		{
			C.Past[Old.Id] = Old;
		}
	}
	const Json::Value& M = Root["match"];
	C.StarsPerXp = std::clamp(M["stars_per_xp"].Num(0.1), 0.0, 1.0);
	C.PassPerXp = std::clamp(M["pass_xp_per_xp"].Num(1.0), 0.0, 10.0);
	C.LeastStars = std::clamp(Whole(M["min_stars"], 2), 0, 100);
	C.MostStars = std::clamp(Whole(M["max_stars"], 40), C.LeastStars, 500);
	const Json::Value& L = Root["levels"];
	C.LevelStars = std::clamp(Whole(L["each"]), 0, 1000);
	C.FifthStars = std::clamp(Whole(L["fifth"]), 0, 1000);
	for (const auto& [Level, Grant] : L["grants"].O)
	{
		const int N = std::atoi(Level.c_str());
		if (N >= 2 && N <= LastLevel && C.GrantFits(Grant.Str()))
		{
			C.LevelGrants[N] = Grant.Str();
		}
		else
		{
			++Left;
		}
	}
	for (const auto& [Slot, Choices] : C.Wear.Choices)
	{
		for (const Wardrobe::Choice& One : Choices)
		{
			if (One.bStore)
			{
				C.Locked.insert(Slot + ":" + One.Name);
			}
		}
	}
	for (const Wardrobe::Set& S : C.Wear.Sets)
	{
		if (!S.bFree)
		{
			C.Locked.insert("set:" + S.Name);
		}
	}
	if (Dropped)
	{
		*Dropped = Left;
	}
	Out = std::move(C);
	return true;
}

// ---------------------------------------------------------------- The level

int NeedOf(int Level)
{
	return Level >= LastLevel ? 0 : std::min(100 + 50 * (std::max(Level, 1) - 1), 1200);
}

LevelAt LevelOf(long long TotalXp)
{
	LevelAt Out;
	long long Left = std::max(0LL, TotalXp);
	while (Out.Level < LastLevel && Left >= NeedOf(Out.Level))
	{
		Left -= NeedOf(Out.Level);
		++Out.Level;
	}
	Out.Need = NeedOf(Out.Level);
	Out.Into = Out.Level < LastLevel ? static_cast<int>(Left) : 0;
	return Out;
}

const char* TitleOf(int Level)
{
	static const std::pair<int, const char*> Titles[] = {{1, "recruit"}, {5, "fighter"}, {10, "scout"}, {15, "hunter"}, {20, "rider"}, {30, "captain"}, {40, "leader"},
		{50, "falcon"}, {70, "leopard"}, {90, "legend"}};
	const char* Out = Titles[0].second;
	for (const auto& [From, Name] : Titles)
	{
		Out = Level >= From ? Name : Out;
	}
	return Out;
}

// ---------------------------------------------------------------- The state

bool State::Owns(const std::string& Piece) const { return Has(Owned, Piece); }

State Load(const std::string& Text, const Catalog& C)
{
	State S;
	Json::Value V;
	if (!Json::Parse(Text, V))
	{
		V = Json::Value();
	}
	S.Stars = Large(V["stars"]);
	S.Elite = Large(V["elite"]);
	for (const Json::Value& O : V["owned"].L)
	{
		if (C.Locked.count(O.Str()) != 0 && !S.Owns(O.Str()))
		{
			S.Owned.push_back(O.Str());
		}
	}
	const Json::Value& P = V["pass"];
	S.Pass.Season = P["season"].Str();
	S.Pass.Xp = Large(P["xp"]);
	S.Pass.bPaid = P["paid_open"].Truth();
	for (const int Track : {0, 1})
	{
		for (const Json::Value& T : P[Track == 0 ? "free" : "paid"].L)
		{
			const int N = Whole(T);
			if (N > 0 && !Has(S.Pass.Taken[Track], N))
			{
				S.Pass.Taken[Track].push_back(N);
			}
		}
	}
	for (const Json::Value& T : V["seen"].L)
	{
		if (!T.Str().empty())
		{
			S.Seen.push_back(T.Str());
		}
	}
	S.TotalXp = Large(V["total_xp"], S.Pass.Xp);
	S.PaidLevel = std::clamp(Whole(V["paid_level"], 1), 1, LastLevel);
	S.Goal = C.Find(V["goal"].Str()) ? V["goal"].Str() : std::string();
	for (const auto& [Slot, Choice] : V["worn"].O)
	{
		S.Worn[Slot] = Choice.Str();
	}
	// A season that is over: what its experience had reached and nobody had taken is his.
	if (S.Pass.Season != C.Now.Id)
	{
		const auto Old = C.Past.find(S.Pass.Season);
		if (Old != C.Past.end())
		{
			const long long Reached = S.Pass.Xp / Old->second.XpPerTier;
			for (const int Track : {0, 1})
			{
				for (const auto& [Tier, R] : Old->second.Track(Track == 1))
				{
					if (Tier <= Reached && (Track == 0 || S.Pass.bPaid) && !Has(S.Pass.Taken[Track], Tier))
					{
						Give(S, C, R);
					}
				}
			}
		}
		S.Pass = {};
		S.Pass.Season = C.Now.Id;
	}
	S.Worn = Wearable(S, C, S.Worn);
	return S;
}

std::string Save(const State& S)
{
	const auto Words = [](const std::vector<std::string>& All) {
		std::string Out;
		for (const std::string& One : All)
		{
			Out += (Out.empty() ? "" : ",") + Quoted(One);
		}
		return "[" + Out + "]";
	};
	const auto Numbers = [](const std::vector<int>& All) {
		std::string Out;
		for (const int One : All)
		{
			Out += (Out.empty() ? "" : ",") + std::to_string(One);
		}
		return "[" + Out + "]";
	};
	std::string Worn;
	for (const auto& [Slot, Choice] : S.Worn)
	{
		Worn += (Worn.empty() ? "" : ",") + Quoted(Slot) + ":" + Quoted(Choice);
	}
	return "{\"stars\":" + std::to_string(S.Stars) + ",\"elite\":" + std::to_string(S.Elite) + ",\"owned\":" + Words(S.Owned)
		+ ",\"pass\":{\"season\":" + Quoted(S.Pass.Season) + ",\"xp\":" + std::to_string(S.Pass.Xp) + ",\"paid_open\":" + (S.Pass.bPaid ? "true" : "false")
		+ ",\"free\":" + Numbers(S.Pass.Taken[0]) + ",\"paid\":" + Numbers(S.Pass.Taken[1]) + "},\"seen\":" + Words(S.Seen)
		+ ",\"total_xp\":" + std::to_string(S.TotalXp) + ",\"paid_level\":" + std::to_string(S.PaidLevel) + ",\"goal\":" + Quoted(S.Goal) + ",\"worn\":{" + Worn + "}}";
}

// ---------------------------------------------------------------- Wearing and buying

bool CanWear(const State& S, const Catalog& C, const std::string& Slot, const std::string& Choice)
{
	const std::string Piece = Slot + ":" + Choice;
	return C.Wear.Find(Slot, Choice) && (C.Locked.count(Piece) == 0 || S.Owns(Piece));
}

bool CanWearSet(const State& S, const Catalog& C, const std::string& Name)
{
	return C.Wear.SetOf(Name) && (C.Locked.count("set:" + Name) == 0 || S.Owns("set:" + Name));
}

Outfit Wearable(const State& S, const Catalog& C, const Outfit& O)
{
	Outfit Out;
	for (const auto& [Slot, Choice] : O)
	{
		if (Choice != "default" && CanWear(S, C, Slot, Choice))
		{
			Out[Slot] = Choice;
		}
	}
	return Out;
}

bool OwnsAll(const State& S, const Catalog& C, const std::string& Grant)
{
	// (A set's free pieces are everybody's.)
	const std::vector<std::string> All = C.Pieces(Grant);
	return std::all_of(All.begin(), All.end(), [&](const std::string& P) { return C.Locked.count(P) == 0 || S.Owns(P); });
}

int PriceNow(const State& S, const Catalog& C, const Item& I)
{
	if (I.Stars <= 0)
	{
		return I.Elite;
	}
	if (I.Grant.compare(0, 4, "set:") != 0)
	{
		return I.Stars;
	}
	int All = 0, Had = 0;
	for (const std::string& P : C.Pieces(I.Grant))
	{
		const int Worth = P.compare(0, 4, "set:") == 0 ? 0 : C.StarValue(P);
		All += Worth;
		Had += S.Owns(P) ? Worth : 0;
	}
	return All == 0 || Had == 0 ? I.Stars : std::max(10, static_cast<int>(std::lround(I.Stars * (1.0 - static_cast<double>(Had) / All) / 10.0)) * 10);
}

No WhyNotBuy(const State& S, const Catalog& C, const std::string& Id)
{
	const Item* I = C.Find(Id);
	return !I ? No::Unknown : OwnsAll(S, C, I->Grant) ? No::Owned : I->Stars > 0 && PriceNow(S, C, *I) > S.Stars ? No::NoStars : I->Elite > S.Elite ? No::NoElite : No::None;
}

bool Buy(State& S, const Catalog& C, const std::string& Id)
{
	if (WhyNotBuy(S, C, Id) != No::None)
	{
		return false;
	}
	const Item& I = *C.Find(Id);
	(I.Stars > 0 ? S.Stars : S.Elite) -= PriceNow(S, C, I);
	Unlock(S, C, I.Grant);
	S.Goal = S.Goal == Id ? std::string() : S.Goal;
	return true;
}

// ---------------------------------------------------------------- The season pass, matches, levels

int TierOf(const State& S, const Catalog& C)
{
	return C.Now.XpPerTier > 0 ? static_cast<int>(std::min<long long>(S.Pass.Xp / C.Now.XpPerTier, C.Now.Tiers)) : 0;
}

bool OpenPaid(State& S, const Catalog& C)
{
	if (C.Now.Id.empty() || S.Pass.bPaid || S.Elite < C.Now.PaidPrice)
	{
		return false;
	}
	S.Elite -= C.Now.PaidPrice;
	S.Pass.bPaid = true;
	return true;
}

No WhyNotTake(const State& S, const Catalog& C, bool bPaid, int Tier)
{
	return C.Now.Track(bPaid).count(Tier) == 0 ? No::Unknown : Has(S.Pass.Taken[bPaid ? 1 : 0], Tier) ? No::Taken : Tier > TierOf(S, C) ? No::NotYet : bPaid && !S.Pass.bPaid ? No::NeedPaid : No::None;
}

bool Take(State& S, const Catalog& C, bool bPaid, int Tier)
{
	if (WhyNotTake(S, C, bPaid, Tier) != No::None)
	{
		return false;
	}
	Give(S, C, C.Now.Track(bPaid).at(Tier));
	S.Pass.Taken[bPaid ? 1 : 0].push_back(Tier);
	return true;
}

std::vector<std::pair<bool, int>> Ready(const State& S, const Catalog& C)
{
	std::vector<std::pair<bool, int>> Out;
	for (const bool bPaid : {false, true})
	{
		for (const auto& [Tier, R] : C.Now.Track(bPaid))
		{
			if (WhyNotTake(S, C, bPaid, Tier) == No::None)
			{
				Out.emplace_back(bPaid, Tier);
			}
		}
	}
	return Out;
}

int XpOf(int Score, bool bWon, bool bDraw)
{
	return std::max(0, Score) / 10 + (bDraw ? 25 : bWon ? 50 : 15);
}

Pay PayOf(const Catalog& C, int Xp)
{
	Pay Out;
	Out.bPaid = true;
	Out.Stars = std::clamp(static_cast<int>(std::lround(std::max(0, Xp) * C.StarsPerXp)), C.LeastStars, C.MostStars);
	Out.PassXp = static_cast<int>(std::lround(std::max(0, Xp) * C.PassPerXp));
	return Out;
}

Pay TakeMatch(State& S, const Catalog& C, const std::string& Match, int Xp)
{
	if (Match.empty() || Before(S, "match:" + Match))
	{
		return {};
	}
	Pay Out = PayOf(C, Xp);
	const int Was = TierOf(S, C);
	S.Stars += Out.Stars;
	S.Pass.Xp += Out.PassXp;
	S.TotalXp += Out.PassXp;
	Out.Tiers = TierOf(S, C) - Was;
	return Out;
}

std::vector<LevelPay> Settle(State& S, const Catalog& C)
{
	std::vector<LevelPay> Out;
	for (const int Reached = LevelOf(S.TotalXp).Level; S.PaidLevel < Reached;)
	{
		const int Level = ++S.PaidLevel;
		Reward R;
		R.Stars = Level % 5 == 0 ? C.FifthStars : C.LevelStars;
		const auto Look = C.LevelGrants.find(Level);
		R.Grant = Look != C.LevelGrants.end() ? Look->second : std::string();
		LevelPay Got = Give(S, C, R);
		Got.Level = Level;
		Out.push_back(Got);
	}
	return Out;
}

bool AddElite(State& S, const Catalog& C, const std::string& Sku, const std::string& Order)
{
	const auto At = std::find_if(C.Packs.begin(), C.Packs.end(), [&Sku](const Catalog::Pack& P) { return P.Sku == Sku; });
	if (At == C.Packs.end() || Order.empty() || Before(S, "elite:" + Order))
	{
		return false;
	}
	S.Elite += At->Elite;
	return true;
}

} // namespace Wow::Store
