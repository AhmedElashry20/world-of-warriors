// World of Warriors: who is met in the streets of each city (see WowPeople.h). Standard C++ only.
#include "WowPeople.h"

#include "WowMath.h"

#include <algorithm>
#include <cmath>
#include <set>

namespace Wow::People
{
namespace
{
	class Chance
	{
	public:
		explicit Chance(uint64_t Seed) : S(Math::Mix(Seed ^ 0x51ED270B4C1F3A95ull)) {}
		double Next() { return static_cast<double>(Math::Mix(S++) >> 11) * (1.0 / 9007199254740992.0); }
		double In(double A, double B) { return A + (B - A) * Next(); }
		bool Is(double P) { return Next() < P; }
		template <typename T>
		const T& Of(const std::vector<T>& All) { return All[static_cast<size_t>(Next() * static_cast<double>(All.size())) % All.size()]; }
		// Which of these shares it falls in (they need not sum to one).
		size_t Share(const std::vector<double>& W)
		{
			double Sum = 0.0;
			for (const double X : W)
			{
				Sum += X;
			}
			double At = Next() * Sum;
			for (size_t I = 0; I < W.size(); ++I)
			{
				At -= W[I];
				if (At < 0.0)
				{
					return I;
				}
			}
			return W.size() - 1;
		}

	private:
		uint64_t S;
	};

	// The skin the photographs were brought to (Tools/people/paint.cpp): a person's own is given over it.
	constexpr Colour Photo{0.46, 0.27, 0.18};
	Colour Skin(double Tone)
	{
		// From the fair of the Levant's hills (0) to the dark of the Nile's south (1).
		static const Colour Steps[] = {{0.56, 0.34, 0.235}, {0.46, 0.265, 0.172}, {0.355, 0.190, 0.112}, {0.225, 0.110, 0.060}, {0.115, 0.052, 0.028}, {0.060, 0.027, 0.016}};
		const double At = Math::Clamp(Tone, 0.0, 1.0) * 5.0;
		const size_t I = std::min<size_t>(4, static_cast<size_t>(At));
		const double T = At - static_cast<double>(I);
		const auto Mix = [T](double A, double B) { return A + (B - A) * T; };
		return {Mix(Steps[I].R, Steps[I + 1].R) / Photo.R, Mix(Steps[I].G, Steps[I + 1].G) / Photo.G, Mix(Steps[I].B, Steps[I + 1].B) / Photo.B};
	}

	const Colour Black{0.012, 0.011, 0.012}, White{0.80, 0.80, 0.77}, Cream{0.72, 0.68, 0.57}, Gold{0.52, 0.35, 0.11}, Red{0.36, 0.018, 0.022};
	const std::vector<Colour> WhiteCloth = {{0.82, 0.82, 0.80}, {0.80, 0.80, 0.76}, {0.76, 0.74, 0.68}, {0.84, 0.85, 0.85}};
	const std::vector<Colour> WinterThobe = {{0.10, 0.11, 0.13}, {0.20, 0.15, 0.10}, {0.30, 0.29, 0.27}, {0.05, 0.06, 0.09}, {0.42, 0.36, 0.26}, {0.16, 0.18, 0.15}};
	const std::vector<Colour> Galabiya = {{0.27, 0.30, 0.34}, {0.10, 0.14, 0.22}, {0.30, 0.22, 0.14}, {0.62, 0.58, 0.50}, {0.17, 0.20, 0.17}, {0.40, 0.45, 0.50}, {0.52, 0.52, 0.50}, {0.09, 0.09, 0.10}};
	const std::vector<Colour> Dishdasha = {{0.60, 0.58, 0.53}, {0.36, 0.35, 0.33}, {0.25, 0.21, 0.16}, {0.78, 0.77, 0.73}, {0.14, 0.15, 0.17}};
	const std::vector<Colour> Bisht = {{0.014, 0.012, 0.011}, {0.040, 0.022, 0.012}, {0.19, 0.115, 0.055}, {0.50, 0.42, 0.29}, {0.020, 0.024, 0.035}};
	const std::vector<Colour> Wool = {{0.045, 0.040, 0.036}, {0.10, 0.075, 0.050}, {0.022, 0.026, 0.040}, {0.085, 0.090, 0.095}, {0.030, 0.034, 0.028}, {0.16, 0.13, 0.095}};
	const std::vector<Colour> Shirt = {{0.26, 0.36, 0.47}, {0.72, 0.73, 0.74}, {0.52, 0.43, 0.30}, {0.09, 0.13, 0.24}, {0.24, 0.07, 0.07}, {0.30, 0.38, 0.30}, {0.60, 0.50, 0.50}, {0.12, 0.13, 0.14}, {0.55, 0.60, 0.64}};
	const std::vector<Colour> Polo = {{0.47, 0.42, 0.37}, {0.05, 0.07, 0.15}, {0.26, 0.04, 0.05}, {0.05, 0.15, 0.10}, {0.62, 0.62, 0.60}, {0.10, 0.10, 0.11}, {0.48, 0.30, 0.10}};
	const std::vector<Colour> Knit = {{0.39, 0.30, 0.21}, {0.12, 0.13, 0.15}, {0.05, 0.06, 0.12}, {0.20, 0.05, 0.06}, {0.10, 0.13, 0.09}, {0.46, 0.45, 0.42}};
	const std::vector<Colour> Coat = {{0.030, 0.034, 0.031}, {0.075, 0.045, 0.028}, {0.022, 0.030, 0.055}, {0.10, 0.09, 0.07}, {0.055, 0.060, 0.065}};
	const std::vector<Colour> Vest = {{0.25, 0.175, 0.09}, {0.07, 0.08, 0.05}, {0.035, 0.045, 0.075}, {0.10, 0.10, 0.10}};
	const std::vector<Colour> Trousers = {{0.014, 0.017, 0.023}, {0.014, 0.011, 0.008}, {0.042, 0.031, 0.018}, {0.052, 0.030, 0.018}, {0.06, 0.09, 0.14}, {0.17, 0.13, 0.085}, {0.055, 0.057, 0.060}, {0.03, 0.045, 0.085}};
	const std::vector<Colour> Shoes = {{0.012, 0.011, 0.010}, {0.055, 0.030, 0.016}, {0.12, 0.075, 0.035}, {0.03, 0.028, 0.027}};
	const std::vector<Colour> Abaya = {{0.008, 0.008, 0.009}, {0.009, 0.008, 0.008}, {0.011, 0.012, 0.016}, {0.016, 0.013, 0.012}};
	const std::vector<Colour> SoftAbaya = {{0.23, 0.18, 0.13}, {0.030, 0.038, 0.060}, {0.085, 0.080, 0.078}, {0.11, 0.055, 0.050}, {0.16, 0.15, 0.135}, {0.045, 0.060, 0.050}};
	const std::vector<Colour> Frock = {{0.22, 0.045, 0.075}, {0.040, 0.075, 0.17}, {0.055, 0.17, 0.15}, {0.30, 0.17, 0.065}, {0.13, 0.055, 0.17}, {0.32, 0.24, 0.17}, {0.050, 0.095, 0.055}, {0.36, 0.30, 0.31}, {0.09, 0.09, 0.10}};
	const std::vector<Colour> Manteau = {{0.045, 0.055, 0.085}, {0.10, 0.10, 0.105}, {0.24, 0.19, 0.135}, {0.075, 0.045, 0.040}, {0.040, 0.050, 0.042}, {0.018, 0.018, 0.020}, {0.17, 0.155, 0.14}};
	const std::vector<Colour> Scarf = {{0.62, 0.58, 0.53}, {0.32, 0.12, 0.15}, {0.045, 0.080, 0.17}, {0.40, 0.29, 0.19}, {0.70, 0.70, 0.71}, {0.16, 0.20, 0.17}, {0.38, 0.25, 0.32}, {0.020, 0.020, 0.024}, {0.13, 0.29, 0.31}, {0.50, 0.36, 0.12}};
	const std::vector<Colour> Toub = {{0.60, 0.20, 0.025}, {0.10, 0.28, 0.42}, {0.50, 0.035, 0.12}, {0.62, 0.46, 0.05}, {0.20, 0.42, 0.18}, {0.42, 0.14, 0.42}, {0.70, 0.66, 0.60}, {0.55, 0.27, 0.27}};
	const std::vector<Colour> Turban = {{0.80, 0.79, 0.75}, {0.66, 0.45, 0.15}, {0.72, 0.62, 0.42}, {0.80, 0.80, 0.77}};

	class Tailor
	{
	public:
		Tailor(City InWhere, Work InJob, uint64_t Seed) : Where(InWhere), Job(InJob), C(Seed) {}

		Look Make()
		{
			const bool bMansWork = Job != Work::Passing;
			// (Fewer women than men in the market street, as there are; the cafes, the stalls' keepers and the
			// sweepers of these old quarters are men.)
			static const double Women[] = {0.27, 0.30, 0.30, 0.38, 0.32, 0.38, 0.36, 0.46, 0.30, 0.34, 0.40, 0.22};
			L.bFemale = !bMansWork && C.Is(Women[static_cast<size_t>(Where)]);
			L.Years = Job == Work::Elder ? Age::Old
				: Job == Work::Waiter || Job == Work::Baker ? Age::Young
				: static_cast<Age>(C.Share({0.38, 0.40, 0.22}));
			static const double Tone[][2] = {{0.18, 0.50}, {0.14, 0.52}, {0.16, 0.66}, {0.14, 0.52}, {0.62, 0.98}, {0.0, 0.24}, {0.06, 0.34}, {0.0, 0.24}, {0.12, 0.42}, {0.08, 0.46}, {0.02, 0.34}, {0.24, 0.55}};
			const double* T = Tone[static_cast<size_t>(Where)];
			L.Skin = Skin(C.In(T[0], T[1]));
			L.Height = L.bFemale ? C.In(0.93, 1.02) : C.In(0.925, 1.025);
			L.Width = L.Years == Age::Young ? C.In(0.93, 1.02) : C.In(0.97, 1.13);
			if (L.bFemale)
			{
				Woman();
			}
			else
			{
				Man();
			}
			return L;
		}

	private:
		void Wear(const std::string& Name, const Colour& Main, const Colour& Second = Black) { L.Pieces.push_back({Name, Main, Second}); }
		Colour Hair()
		{
			if (L.Years == Age::Old)
			{
				const double G = C.In(0.16, 0.62);
				return {G, G * 0.98, G * 0.95};
			}
			const double D = C.In(0.5, 1.5);
			return {0.016 * D, 0.0115 * D, 0.009 * D};
		}

		// The head goes on first: whose, which of its three faces, and whether anything will cover it.
		void Head(bool bCovered)
		{
			static const std::vector<std::string> Men = {"01", "02", "04", "08"}, OldMen = {"03", "05"}, Any = {"01", "02", "04", "08", "05"};
			static const std::vector<std::string> Hidden = {"01", "02", "04"}, Seen = {"01", "02"};
			const std::string Who = L.bFemale ? C.Of(bCovered ? Hidden : Seen) : C.Of(L.Years == Age::Old ? OldMen : L.Years == Age::Young ? Men : Any);
			// (The curly one wears it cropped, as his scalp is drawn: his curls came out as one black lump.)
			const Piece P{"head_" + Who + (bCovered || Who == "04" ? "_covered_" : "_bare_") + std::to_string(static_cast<int>(C.Next() * 3.0) % 3), Hair(), Hair()};
			L.Pieces.insert(L.Pieces.begin(), P);
			if (!L.bFemale)
			{
				// Beards: fuller in the peninsula and among the old, seldom in Beirut.
				static const double Much[] = {0.75, 0.62, 0.55, 0.40, 0.45, 0.45, 0.45, 0.35, 0.50, 0.45, 0.42, 0.75};
				const double M = Much[static_cast<size_t>(Where)];
				L.Beard = C.Is(M) ? C.In(0.55, 1.0) : C.Is(0.5) ? C.In(0.15, 0.4) : 0.0;
				if (L.Years == Age::Young)
				{
					L.Beard *= 0.6;
				}
			}
		}

		void Under() { Wear("under", C.Of(Trousers), C.Of(Shoes)); }

		// A shirt, a jacket or a vest over trousers; whose photographs, and in what colour.
		void Everyday(bool bSmart)
		{
			const size_t K = C.Share(bSmart ? std::vector<double>{0, 0.1, 0.7, 0, 0, 0.2} : L.Years == Age::Old ? std::vector<double>{0.05, 0.25, 0.30, 0, 0.15, 0.25} : std::vector<double>{0.24, 0.13, 0.06, 0.13, 0.08, 0.36});
			static const char* const Tops[] = {"above_01", "above_02", "above_03", "above_04", "above_05", "above_08"};
			static const std::vector<Colour>* const Cloths[] = {&Polo, &Knit, &Wool, &Coat, &Vest, &Shirt};
			static const std::vector<std::string> Legs = {"below_02", "below_04", "below_05", "below_08"};
			Wear(bSmart || K == 2 ? "below_03" : C.Of(Legs), C.Of(Trousers), C.Of(Shoes));
			Wear(Tops[K], C.Of(*Cloths[K]));
		}

		void Headcloth(bool bRed, bool bOver, bool bCords = true)
		{
			// (A chequered cloth's second colour is its pattern's.)
			const bool bCheck = bRed || !bCords;
			static const std::vector<std::string> Ways = {"", "", "_thrown", "_back"};
			const Colour Ink = Where == City::Damascus || Where == City::Baghdad || Where == City::Amman || Where == City::Beirut ? (Where == City::Amman && C.Is(0.75) ? Red : Black) : Red;
			if (!bCords)
			{
				Wear("shemagh_loose", White, Ink);
			}
			else
			{
				Wear((bCheck ? "shemagh" : "ghutra") + (bOver ? "_over" : C.Of(Ways)), C.Of(WhiteCloth), Ink);
			}
		}

		void Man()
		{
			if (Job == Work::Waiter)
			{
				Head(false);
				Wear("below_08", {0.012, 0.012, 0.014}, Shoes[0]);
				Wear("above_08", C.Is(0.6) ? Shirt[1] : C.Of(Shirt));
				Wear("apron", C.Is(0.5) ? Colour{0.02, 0.02, 0.022} : Colour{0.16, 0.03, 0.03});
				return;
			}
			const bool bOld = L.Years == Age::Old;
			switch (Where)
			{
			case City::Riyadh:
			case City::Town:
				switch (C.Share({bOld ? 0.38 : 0.05, 0.62, 0.12, Job == Work::Sweeper || Job == Work::Baker ? 3.0 : 0.13}))
				{
				case 0:
					Robed("thobe", C.Of(WhiteCloth));
					Wear("bisht", C.Of(Bisht), Gold);
					Headcloth(C.Is(0.45), true);
					break;
				case 1:
					Robed("thobe", C.Is(0.82) ? C.Of(WhiteCloth) : C.Of(WinterThobe));
					Headcloth(C.Is(0.64), false);
					break;
				case 2:
					Robed("thobe", C.Of(WhiteCloth));
					Wear("kufi", White);
					break;
				default:
					Head(false);
					Everyday(false);
				}
				break;
			case City::Gulf:
				switch (C.Share({bOld ? 0.22 : 0.02, 0.50, 0.08, Job == Work::Sweeper || Job == Work::Baker ? 3.0 : 0.38}))
				{
				case 0:
					Robed("kandura", C.Of(WhiteCloth));
					Wear("bisht", C.Of(Bisht), Gold);
					Headcloth(false, true);
					break;
				case 1:
					Robed("kandura", C.Is(0.84) ? C.Of(WhiteCloth) : C.Of(Dishdasha));
					Headcloth(C.Is(0.16), false);
					break;
				case 2:
					Robed("kandura", C.Of(WhiteCloth));
					Wear("turban", C.Of(WhiteCloth));      // (the cloth wound round, as the young wear it)
					break;
				default:
					Head(false);
					Everyday(C.Is(0.3));
				}
				break;
			case City::Jeddah:
				switch (C.Share({bOld ? 0.60 : 0.10, bOld ? 0.15 : 0.08, 0.42, 0.18, 0.22}))
				{
				case 0:
					Robed("thobe", C.Is(0.6) ? C.Of(WhiteCloth) : Cream);
					Wear("waistcoat", C.Of(Wool));
					Wear("turban", C.Of(Turban));
					break;
				case 1:
					Robed("thobe", C.Of(WhiteCloth));
					Wear("turban", C.Of(Turban));
					break;
				case 2:
					Robed("thobe", C.Of(WhiteCloth));
					Headcloth(C.Is(0.5), false);
					break;
				case 3:
					Robed("thobe", C.Of(WhiteCloth));
					Wear("kufi", C.Is(0.7) ? White : Turban[1]);
					break;
				default:
					Head(false);
					Everyday(false);
				}
				break;
			case City::Cairo:
				switch (C.Share({bOld ? 0.42 : 0.20, bOld ? 0.22 : 0.05, bOld ? 0.35 : 0.75, 0.10}))
				{
				case 0:
					Robed("galabiya", C.Of(Galabiya), C.Is(0.65));
					if (bCap)
					{
						Wear("kufi", C.Is(0.7) ? White : C.Of(Wool));
					}
					break;
				case 1:
					Robed("galabiya", C.Of(Galabiya));
					Wear("turban", White);
					break;
				case 2:
					Head(false);
					Everyday(false);
					break;
				default:
					Head(false);
					Everyday(true);
				}
				break;
			case City::Khartoum:
				switch (C.Share({bOld ? 0.80 : 0.42, 0.20, bOld ? 0.05 : 0.38}))
				{
				case 0:
					Robed("jalabiya", C.Of(WhiteCloth));
					Wear("imma", C.Is(0.85) ? White : Cream);
					break;
				case 1:
					Robed("jalabiya", C.Is(0.75) ? C.Of(WhiteCloth) : C.Of(Galabiya));
					Wear("kufi", White);
					break;
				default:
					Head(false);
					Everyday(false);
				}
				break;
			case City::Damascus:
			case City::Amman:
				switch (C.Share({bOld ? 0.40 : 0.03, bOld ? 0.18 : 0.03, bOld ? 0.35 : 0.80, 0.14}))
				{
				case 0:
					Robed("thobe", C.Of(Dishdasha));
					Wear("jacket", C.Of(Wool));
					Headcloth(true, true);
					break;
				case 1:
					Robed("thobe", C.Of(Dishdasha));
					Wear("waistcoat", C.Of(Wool));
					Headcloth(true, false, false);
					break;
				case 2:
					if (bOld && C.Is(0.4))
					{
						Head(true);
						Everyday(false);
						Wear("kufi", White);
						break;
					}
					Head(false);
					Everyday(false);
					break;
				default:
					Head(false);
					Everyday(true);
				}
				break;
			case City::Beirut:
				if (bOld && C.Is(0.18))
				{
					Head(true);
					Everyday(true);
					Wear("fez", Red);
					break;
				}
				Head(false);
				Everyday(C.Is(bOld ? 0.5 : 0.16));
				break;
			case City::Baghdad:
				switch (C.Share({bOld ? 0.36 : 0.10, bOld ? 0.22 : 0.14, bOld ? 0.05 : 0.40, bOld ? 0.40 : 0.22}))
				{
				case 0:
					Robed("thobe", C.Of(Dishdasha));
					Wear("jacket", C.Of(Wool));
					Headcloth(true, true);
					break;
				case 1:
					Robed("thobe", C.Of(Dishdasha));
					Headcloth(true, false, C.Is(0.7));
					break;
				case 2:
					Head(false);
					Everyday(false);
					break;
				default:
					Head(false);
					Everyday(true);      // (the readers of the book market, in their jackets)
				}
				break;
			case City::Tripoli:
			case City::Algiers:
				switch (C.Share({bOld ? 0.34 : 0.03, bOld ? 0.34 : 0.09, bOld ? 0.05 : 0.10, bOld ? 0.24 : 0.78}))
				{
				case 0:
					Robed("thobe", C.Is(0.5) ? Cream : C.Of(Dishdasha));
					Wear("barnous", C.Is(0.5) ? Colour{0.58, 0.53, 0.43} : C.Of(Wool));
					Wear("fez", C.Is(0.7) ? Red : Black);
					break;
				case 1:
					Robed("thobe", C.Of(WhiteCloth));
					Wear("waistcoat", C.Of(Wool));
					Wear("fez", Where == City::Tripoli && C.Is(0.5) ? Black : Red);
					break;
				case 2:
					Robed("thobe", C.Of(WhiteCloth));
					Wear("kufi", White);
					break;
				default:
					Head(false);
					Everyday(C.Is(0.12));
				}
				break;
			}
		}

		void Robed(const std::string& Name, const Colour& Cloth, bool bCapped = true)
		{
			bCap = bCapped;
			Head(bCapped);
			Under();
			Wear(Name, Cloth);
		}

		void Scarved(bool bShort = false)
		{
			static const std::vector<std::string> Ways = {"hijab", "hijab_thrown", "hijab_short"};
			Wear(bShort ? "hijab_short" : C.Of(Ways), C.Of(Scarf));
		}

		void Modern(bool bScarf)
		{
			Head(bScarf);
			static const std::vector<std::string> Legs = {"below_01", "below_01", "below_04"};
			Wear(Where == City::Beirut && !bScarf && C.Is(0.25) ? "below_02" : C.Of(Legs), C.Is(0.5) ? Trousers[4] : C.Of(Trousers), C.Of(Shoes));
			const size_t K = bScarf ? 1 + C.Share({0.5, 0.5}) : C.Share({0.4, 0.35, 0.25});
			static const char* const Tops[] = {"above_01", "above_02", "above_04"};
			Wear(Tops[K], K == 2 ? C.Of(Coat) : C.Of(K == 1 ? Knit : Frock));
			if (bScarf)
			{
				Scarved(C.Is(0.6));
			}
		}

		void Woman()
		{
			// Black abaya with a veil or a scarf; a soft-coloured one; a long dress; a long coat; a tunic over
			// trousers; a jacket or a shirt with a scarf, or bare-headed; the toub, or its white sister the haik.
			static const double Ways[][8] = {
				{0.42, 0.40, 0.12, 0.02, 0.00, 0.04, 0.00, 0.00},    // Riyadh
				{0.08, 0.46, 0.14, 0.06, 0.00, 0.10, 0.16, 0.00},    // the Gulf
				{0.24, 0.34, 0.28, 0.06, 0.00, 0.08, 0.00, 0.00},    // Jeddah
				{0.05, 0.10, 0.03, 0.26, 0.06, 0.34, 0.16, 0.00},    // Cairo
				{0.02, 0.04, 0.02, 0.10, 0.00, 0.12, 0.00, 0.70},    // Khartoum
				{0.03, 0.06, 0.02, 0.05, 0.36, 0.20, 0.28, 0.00},    // Damascus
				{0.04, 0.08, 0.05, 0.10, 0.32, 0.24, 0.17, 0.00},    // Amman
				{0.00, 0.03, 0.02, 0.04, 0.12, 0.18, 0.61, 0.00},    // Beirut
				{0.06, 0.42, 0.05, 0.10, 0.12, 0.15, 0.10, 0.00},    // Baghdad
				{0.02, 0.10, 0.08, 0.20, 0.08, 0.32, 0.10, 0.10},    // Tripoli
				{0.02, 0.05, 0.05, 0.14, 0.10, 0.26, 0.28, 0.10},    // Algiers
				{0.55, 0.40, 0.05, 0.00, 0.00, 0.00, 0.00, 0.00},    // the town
			};
			const double* W = Ways[static_cast<size_t>(Where)];
			const size_t K = C.Share(std::vector<double>(W, W + 8));
			if (K == 5 || K == 6)
			{
				if (K == 5 && C.Is(0.55))
				{
					Head(true);
					Under();
					L.Pieces.back().Main = C.Is(0.5) ? Trousers[4] : C.Of(Trousers);
					Wear("tunic", C.Of(Frock));
					Scarved();
				}
				else
				{
					Modern(K == 5);
				}
			}
			else
			{
				Head(true);
				Under();
				const Colour Cloth = K <= 1 ? C.Of(Abaya) : K == 2 ? C.Of(SoftAbaya) : K == 3 ? C.Of(Frock) : K == 4 ? C.Of(Manteau) : Where == City::Khartoum ? C.Of(Toub) : Cream;
				Wear(K <= 2 ? "abaya" : K == 4 ? "coat" : "dress", K == 7 && C.Is(0.5) ? C.Of(Frock) : Cloth);
				if (K == 0)
				{
					Wear("niqab", Cloth);
				}
				else if (K == 1 || K == 2)
				{
					static const std::vector<std::string> Hijabs = {"hijab", "hijab_thrown"};
					Wear(C.Of(Hijabs), C.Is(K == 1 ? 0.7 : 0.3) ? Cloth : C.Of(Scarf));
				}
				else if (K == 7)
				{
					Wear("toub", Cloth);
				}
				else
				{
					Scarved();
				}
			}
			L.Carry = C.Is(0.35) ? "bag" : "";
		}

		City Where;
		Work Job;
		Chance C;
		Look L;
		bool bCap = false;
	};

	double Apart(const Colour& A, const Colour& B)
	{
		// (As the eye has it: the dark ones spread out.)
		const auto Seen = [](double V) { return std::sqrt(std::max(V, 0.0)); };
		return std::abs(Seen(A.R) - Seen(B.R)) + std::abs(Seen(A.G) - Seen(B.G)) + std::abs(Seen(A.B) - Seen(B.B));
	}
}

City CityOf(const std::string& Name)
{
	std::string N;
	for (const char Ch : Name)
	{
		N += static_cast<char>(Ch >= 'A' && Ch <= 'Z' ? Ch - 'A' + 'a' : Ch);
	}
	static const std::pair<const char*, City> Known[] = {{"riyadh", City::Riyadh}, {"olaya", City::Riyadh}, {"dubai", City::Gulf}, {"deira", City::Gulf}, {"abudhabi", City::Gulf}, {"abu_dhabi", City::Gulf},
		{"jeddah", City::Jeddah}, {"cairo", City::Cairo}, {"khartoum", City::Khartoum}, {"damascus", City::Damascus}, {"amman", City::Amman}, {"beirut", City::Beirut},
		{"baghdad", City::Baghdad}, {"tripoli", City::Tripoli}, {"algiers", City::Algiers}};
	for (const auto& [Part, Which] : Known)
	{
		if (N.find(Part) != std::string::npos)
		{
			return Which;
		}
	}
	return City::Town;
}

bool Alike(const Look& A, const Look& B)
{
	if (A.bFemale != B.bFemale || A.Pieces.size() != B.Pieces.size())
	{
		return false;
	}
	for (size_t I = 0; I < A.Pieces.size(); ++I)
	{
		if (A.Pieces[I].Name != B.Pieces[I].Name)
		{
			return false;
		}
	}
	double Far = 0.0;
	for (size_t I = 1; I < A.Pieces.size(); ++I)
	{
		Far = std::max({Far, Apart(A.Pieces[I].Main, B.Pieces[I].Main), Apart(A.Pieces[I].Second, B.Pieces[I].Second)});
	}
	return Far < 0.25;
}

std::vector<Look> Dress(City Where, const std::vector<Work>& Works, uint64_t Seed)
{
	std::vector<Look> All;
	for (size_t I = 0; I < Works.size(); ++I)
	{
		Look Best;
		for (uint64_t Try = 0; Try < 24; ++Try)
		{
			Best = Tailor(Where, Works[I], Math::Mix(Seed + I * 131ull) + Try * 7919ull).Make();
			const bool bSeen = std::any_of(All.begin(), All.end(), [&Best](const Look& L) { return Alike(L, Best); });
			// (And never the same face twice running: they are the ones seen together.)
			const bool bTwin = !All.empty() && All.back().Pieces[0].Name == Best.Pieces[0].Name;
			if (!bSeen && !bTwin)
			{
				break;
			}
		}
		All.push_back(Best);
	}
	return All;
}

std::vector<std::string> Wardrobe()
{
	std::set<std::string> All = {"m_bag", "f_bag", "m_bread", "m_tea", "m_glass", "m_broom"};
	for (int K = 0; K <= static_cast<int>(City::Town); ++K)
	{
		for (int J = 0; J <= static_cast<int>(Work::Baker); ++J)
		{
			for (const Look& L : Dress(static_cast<City>(K), std::vector<Work>(400, static_cast<Work>(J)), 1))
			{
				for (const Piece& P : L.Pieces)
				{
					All.insert((L.bFemale ? "f_" : "m_") + P.Name);
				}
			}
		}
	}
	return {All.begin(), All.end()};
}

} // namespace Wow::People
