// The store, the season pass and the level (Rules/WowWardrobe.h): what tests/unit/test_shop.gd asks of the
// Godot game's, asked of this one, on the same data.
#include "../Source/WorldOfWarriors/Rules/WowWardrobe.h"
#include "harness.h"

#include <algorithm>
#include <fstream>
#include <sstream>

#define CHECK(What) Check((What), std::string(#What) + " (line " + std::to_string(__LINE__) + ")")

using namespace Wow::Store;

namespace
{
	std::string FileOf(const std::string& Name)
	{
		std::string Dir = __FILE__;
		Dir = Dir.substr(0, Dir.find_last_of('/') + 1);
		std::ifstream In(Dir + "../Content/Data/Store/" + Name);
		std::stringstream All;
		All << In.rdbuf();
		return All.str();
	}
	const Wardrobe& Wear()
	{
		static const Wardrobe W = []() {
			Wardrobe New;
			std::string Why;
			Check(ReadWardrobe(FileOf("wardrobe.json"), New, &Why), "the wardrobe is read: " + Why);
			return New;
		}();
		return W;
	}
	const Catalog& Shop()
	{
		static const Catalog C = []() {
			Catalog New;
			int Dropped = -1;
			Check(ReadCatalog(FileOf("store.json"), Wear(), New, &Dropped), "the store is read");
			Check(Dropped == 0, "every entry of it is usable (" + std::to_string(Dropped) + " are not)");
			return New;
		}();
		return C;
	}
	State Fresh() { return Load("", Shop()); }
	Catalog Small(const std::string& Text)
	{
		Catalog C;
		Check(ReadCatalog(Text, Wear(), C), "a small store");
		return C;
	}
}

TEST(store_data_is_sound)
{
	const Catalog& C = Shop();
	CHECK(C.Items.size() == 148);
	CHECK(C.Packs.size() == 3);
	CHECK(!C.IsDrawn("top:civ_tee") && C.IsDrawn("top:falcon") && C.IsDrawn("set:city_cairo"));
	// (What the pass and the levels give can all be drawn.)
	for (const auto& [Level, Grant] : C.LevelGrants)
	{
		CHECK(C.IsDrawn(Grant));
	}
	for (const bool bPaid : {false, true})
	{
		for (const auto& [Tier, R] : C.Now.Track(bPaid))
		{
			CHECK(R.Grant.empty() || C.IsDrawn(R.Grant));
		}
	}
	CHECK(C.Now.Tiers == 30 && C.Now.XpPerTier == 300 && C.Now.PaidPrice == 950);
	CHECK(!C.Now.Free.empty() && !C.Now.Paid.empty());
	// The track that is paid for gives back less than it costs.
	int Back = 0;
	for (const auto& [Tier, R] : C.Now.Paid)
	{
		Back += R.Elite;
	}
	CHECK(Back < C.Now.PaidPrice);
	// Only the cities' collection is sold for stars, and nothing else for them.
	for (const Item& I : C.Items)
	{
		Check((I.Side == "cities") == (I.Stars > 0), I.Id + ": its coin");
	}
	// Whatever is locked can be had: bought, or given by the pass or a level.
	std::set<std::string> Given;
	const auto Add = [&](const std::string& Grant) {
		for (const std::string& P : Grant.empty() ? std::vector<std::string>() : C.Pieces(Grant))
		{
			Given.insert(P);
		}
	};
	for (const Item& I : C.Items)
	{
		Add(I.Grant);
	}
	for (const bool bPaid : {false, true})
	{
		for (const auto& [Tier, R] : C.Now.Track(bPaid))
		{
			Add(R.Grant);
		}
	}
	for (const auto& [Level, Grant] : C.LevelGrants)
	{
		Add(Grant);
	}
	for (const Wardrobe::Set& S : C.Wear.Sets)
	{
		Check(S.bFree || Given.count("set:" + S.Name) != 0, "set " + S.Name + " can be had");
	}
}

TEST(store_free_stays_free)
{
	const State S = Fresh();
	for (const std::string& Slot : Wear().Slots)
	{
		bool bStoreSeen = false;
		for (const Wardrobe::Choice& O : Wear().Choices.at(Slot))
		{
			Check(CanWear(S, Shop(), Slot, O.Name) == !O.bStore, Slot + ":" + O.Name);
			// (A choice's number on the wire never moves: the free ones come first.)
			Check(O.bStore || !bStoreSeen, Slot + ": free " + O.Name + " before every one of the store's");
			bStoreSeen = bStoreSeen || O.bStore;
		}
	}
	for (const Wardrobe::Set& Set : Wear().Sets)
	{
		Check(CanWearSet(S, Shop(), Set.Name) == Set.bFree, "set " + Set.Name);
		if (Set.bFree)
		{
			Check(Wearable(S, Shop(), Set.Pieces) == Set.Pieces, "a free set is worn whole: " + Set.Name);
		}
	}
}

TEST(store_pieces_are_locked_until_owned)
{
	const State S = Fresh();
	CHECK(!CanWear(S, Shop(), "top", "falcon") && !CanWear(S, Shop(), "pants", "falcon") && !CanWearSet(S, Shop(), "falcon"));
	const Outfit Worn = Wearable(S, Shop(), Wear().SetOf("falcon")->Pieces);
	CHECK(Worn.count("top") == 0);
	CHECK(Worn.at("pants") == "charcoal");
	// A save changed by hand unlocks nothing that is not the store's, mints nothing, and breaks nothing.
	const State Forged = Load("{\"elite\":-50,\"stars\":1e300,\"owned\":[\"top:falcon\",\"top:khaki\",\"nonsense\",3],\"worn\":{\"top\":\"falcon\",\"head\":\"falcon\",\"x\":\"y\"},\"paid_level\":9999,\"goal\":\"no\"}", Shop());
	CHECK(Forged.Owned == std::vector<std::string>{"top:falcon"});
	CHECK(Forged.Elite == 0 && Forged.Stars >= 0 && Forged.PaidLevel == LastLevel && Forged.Goal.empty());
	CHECK((Forged.Worn == Outfit{{"top", "falcon"}}));
	for (const char* Odd : {"", "[]", "{", "null", "{\"pass\":5,\"owned\":{}}"})
	{
		CHECK(Load(Odd, Shop()).Owned.empty());
	}
}

TEST(store_buying)
{
	State S = Fresh();
	S.Stars = 1000;
	const int Price = Shop().Find("set_falcon")->Elite;
	CHECK(WhyNotBuy(S, Shop(), "set_falcon") == No::NoElite);
	CHECK(!Buy(S, Shop(), "set_falcon") && S.Stars == 1000);
	S.Elite = Price + 20;
	CHECK(Buy(S, Shop(), "set_falcon"));
	CHECK(S.Elite == 20 && S.Stars == 1000);
	CHECK(CanWearSet(S, Shop(), "falcon") && CanWear(S, Shop(), "top", "falcon") && CanWear(S, Shop(), "head", "falcon"));
	CHECK(WhyNotBuy(S, Shop(), "set_falcon") == No::Owned);
	S.Elite = 5000;
	CHECK(!Buy(S, Shop(), "set_falcon") && S.Elite == 5000);
	CHECK(WhyNotBuy(S, Shop(), "top_falcon") == No::Owned);
	CHECK(WhyNotBuy(S, Shop(), "nope") == No::Unknown);
	// Saved and read again: the same.
	S.Worn = {{"top", "falcon"}};
	S.Goal = "city_gun_dubai";
	const State Again = Load(Save(S), Shop());
	CHECK(Save(Again) == Save(S));
	// Two prices, or none: not sold.
	int Dropped = 0;
	Catalog C;
	CHECK(ReadCatalog("{\"items\":[{\"id\":\"a\",\"grant\":\"top:falcon\",\"stars\":5,\"gold\":5,\"tab\":\"military\"},{\"id\":\"b\",\"grant\":\"top:falcon\",\"tab\":\"military\"},{\"id\":\"c\",\"grant\":\"top:khaki2\",\"stars\":5,\"tab\":\"military\"}]}", Wear(), C, &Dropped));
	CHECK(C.Items.empty() && Dropped == 3);
}

TEST(store_set_costs_less_by_what_is_owned)
{
	State S = Fresh();
	const Item& I = *Shop().Find("city_set_cairo");
	CHECK(I.Stars < Shop().StarValue("top:k_cairo") + Shop().StarValue("head:k_cairo"));
	CHECK(PriceNow(S, Shop(), I) == I.Stars);
	S.Stars = 1000;
	CHECK(Buy(S, Shop(), "city_top_cairo") && S.Stars == 780);
	const int Now = PriceNow(S, Shop(), I);
	CHECK(Now < I.Stars - 100 && Now > 0);
	CHECK(Buy(S, Shop(), "city_set_cairo") && S.Stars == 780 - Now && S.Elite == 0);
}

TEST(store_season_pass)
{
	State S = Fresh();
	const int Per = Shop().Now.XpPerTier;
	CHECK(S.Pass.Season == Shop().Now.Id && TierOf(S, Shop()) == 0);
	CHECK(WhyNotTake(S, Shop(), false, 2) == No::NotYet);
	S.Pass.Xp = Per * 2;
	CHECK(Take(S, Shop(), false, 2) && S.Stars == 50);
	CHECK(WhyNotTake(S, Shop(), false, 2) == No::Taken && !Take(S, Shop(), false, 2));
	CHECK(WhyNotTake(S, Shop(), true, 1) == No::NeedPaid && !OpenPaid(S, Shop()));
	S.Elite = Shop().Now.PaidPrice;
	CHECK(OpenPaid(S, Shop()) && S.Elite == 0 && !OpenPaid(S, Shop()));
	CHECK(Take(S, Shop(), true, 1) && CanWear(S, Shop(), "top", "crimson"));
	S.Pass.Xp = Per * 1000LL;
	CHECK(TierOf(S, Shop()) == Shop().Now.Tiers);
	CHECK(Ready(S, Shop()).size() > 20);
	CHECK(WhyNotTake(S, Shop(), false, 999) == No::Unknown);
	// A look that is owned pays its price.
	State Had = Load("{\"owned\":[\"head:k_cairo\"],\"pass\":{\"season\":\"s1\",\"xp\":300}}", Shop());
	CHECK(Take(Had, Shop(), false, 1) && Had.Stars == Shop().StarValue("head:k_cairo") && Had.Stars > 0);
}

TEST(store_season_over_hands_over_what_was_reached)
{
	const Catalog C = Small("{\"items\":[{\"id\":\"h\",\"grant\":\"head:k_cairo\",\"stars\":150,\"tab\":\"cities\"}],\"season\":{\"id\":\"s2\",\"tiers\":10,\"xp_per_tier\":100},"
		"\"past_seasons\":[{\"id\":\"s1\",\"tiers\":10,\"xp_per_tier\":100,\"free\":[{\"tier\":1,\"stars\":50},{\"tier\":2,\"stars\":70},{\"tier\":3,\"grant\":\"top:k_cairo\"},{\"tier\":9,\"stars\":900}],"
		"\"paid\":[{\"tier\":1,\"stars\":500}]}]}");
	const State S = Load("{\"pass\":{\"season\":\"s1\",\"xp\":350,\"paid_open\":false,\"free\":[1]}}", C);
	CHECK(S.Pass.Season == "s2" && S.Pass.Xp == 0);
	CHECK(CanWear(S, C, "top", "k_cairo"));
	CHECK(S.Stars == 70);
	CHECK(Load(Save(S), C).Stars == 70);
}

TEST(store_levels_pay_once)
{
	State S = Load("{\"pass\":{\"season\":\"s1\",\"xp\":1000}}", Shop());
	CHECK(S.TotalXp == 1000);
	const std::vector<LevelPay> Got = Settle(S, Shop());
	CHECK(static_cast<int>(Got.size()) == LevelOf(1000).Level - 1);
	CHECK(S.Stars > 0 && Settle(S, Shop()).empty());
	State Again = Load(Save(S), Shop());
	CHECK(Settle(Again, Shop()).empty());
	CHECK(!CanWear(Fresh(), Shop(), "head", "k_riyadh") && CanWear(Again, Shop(), "head", "k_riyadh"));
	for (int L = 1; L < LastLevel - 1; ++L)
	{
		CHECK(NeedOf(L + 1) >= NeedOf(L));
	}
	CHECK(LevelOf(100000000).Level == LastLevel && LevelOf(100000000).Need == 0);
	CHECK(LevelOf(0).Level == 1 && LevelOf(100).Level == 2 && LevelOf(-5).Level == 1);
	CHECK(std::string(TitleOf(1)) == "recruit" && std::string(TitleOf(50)) == "falcon" && std::string(TitleOf(100)) == "legend");
}

TEST(store_match_and_orders_pay_once)
{
	State S = Fresh();
	const Pay Got = TakeMatch(S, Shop(), "abc:1", 150);
	CHECK(Got.bPaid && Got.Stars == 15 && Got.PassXp == 150 && S.Stars == 15 && S.TotalXp == 150);
	CHECK(!TakeMatch(S, Shop(), "abc:1", 150).bPaid && S.Stars == 15);
	CHECK(!TakeMatch(S, Shop(), "", 150).bPaid);
	CHECK(XpOf(500, true, false) == 100 && XpOf(-5, false, false) == 15 && XpOf(0, false, true) == 25);
	CHECK(PayOf(Shop(), 0).Stars == 2 && PayOf(Shop(), 100000).Stars == 40 && PayOf(Shop(), -9).PassXp == 0);
	CHECK(!AddElite(S, Shop(), "gold_999", "o1") && !AddElite(S, Shop(), "gold_300", ""));
	CHECK(AddElite(S, Shop(), "gold_300", "o1") && !AddElite(S, Shop(), "gold_300", "o1") && S.Elite == 300);
	for (int I = 0; I < 400; ++I)
	{
		TakeMatch(S, Shop(), "m" + std::to_string(I), 10);
	}
	CHECK(S.Seen.size() <= 128);
}

TEST(store_outfits_on_the_wire_and_on_bots)
{
	const Outfit O = {{"top", "k_cairo"}, {"head", "falcon"}, {"chute", "ck_dubai"}, {"gun", "g_gold"}};
	const std::vector<unsigned char> Wire = Wear().Pack(O);
	CHECK(Wire.size() == 7);
	CHECK(Wear().Unpack(Wire) == O);
	CHECK(Wear().Unpack({255, 255, 255, 255, 255, 255, 255, 9, 9}).empty());
	CHECK(Wear().Unpack({}).empty());
	// A bot's is the same each time, the field of them is not one squad, and none has what is earned.
	int Issued = 0;
	std::set<std::string> Seen;
	for (unsigned N = 0; N < 400; ++N)
	{
		const Outfit B = OfBot(Wear(), N);
		CHECK(B == OfBot(Wear(), N));
		Issued += B.empty() ? 1 : 0;
		for (const auto& [Slot, Choice] : B)
		{
			Check(Wear().Find(Slot, Choice) && Wear().Find(Slot, Choice)->City.empty(), "a bot's " + Slot + ":" + Choice);
			Check(Slot == "face" || Wear().Find(Slot, Choice)->IsSober(), "a soldier's cloth: " + Slot + ":" + Choice);
			Seen.insert(Slot + ":" + Choice);
		}
	}
	Check(Issued > 110 && Issued < 210, "two of five as issued (" + std::to_string(Issued) + ")");
	Check(Seen.size() > 25, "and not all alike (" + std::to_string(Seen.size()) + " things worn)");
	for (const char* Loud : {"copper", "crimson", "royal", "gold_sand", "rust", "teal", "denim", "plum", "leather", "midnight", "snow"})
	{
		Check(!Wear().Find("top", Loud)->IsSober(), std::string("loud: ") + Loud);
	}
	for (const char* Quiet : {"desert", "woodland", "olive", "sand", "khaki", "charcoal", "black", "arid", "jungle", "forest", "dune", "slate", "falcon", "urban"})
	{
		Check(Wear().Find("top", Quiet)->IsSober(), std::string("sober: ") + Quiet);
	}
}

TEST(store_parachute_cells)
{
	for (const Wardrobe::Choice& C : Wear().Choices.at("chute"))
	{
		if (C.Stops.empty())
		{
			continue;
		}
		CHECK(C.City.empty() == C.Figure.empty());
		std::set<int> Used;
		for (int A = 0; A < 9; ++A)
		{
			for (int K = 0; K < 8; ++K)
			{
				const int At = CellOf(C, A, 9, K, 8);
				CHECK(At >= 0 && At <= 3);
				CHECK(C.Figure.empty() || At == CellOf(C, 8 - A, 9, K, 8));
				Used.insert(At);
			}
		}
		Check(Used.size() >= (C.City.empty() ? 2u : 3u), C.Name + ": its colours are on it");
	}
	CHECK(Wear().Find("top", "k_cairo")->Shown() == Wear().Find("top", "k_cairo")->Stops[1]);
}
