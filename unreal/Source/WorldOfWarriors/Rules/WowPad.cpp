#include "WowPad.h"

#include "WowCombat.h"

#include <algorithm>
#include <cmath>

namespace Wow::Pads
{

namespace
{
	double Limit(double V, double Lo, double Hi, double Fallback) { return std::isfinite(V) ? std::min(std::max(V, Lo), Hi) : Fallback; }
	uint32_t Bit(Key K) { return 1u << static_cast<uint32_t>(K); }
	uint32_t Bit(Act A) { return 1u << static_cast<uint32_t>(A); }
	bool IsKey(int K) { return K >= 0 && K < Keys; }

	// The rule's bit of an act that is one while it is held.
	uint32_t RuleBit(Act A)
	{
		switch (A)
		{
		case Act::Jump: return Input::Jump;
		case Act::Reload: return Input::Reload;
		case Act::Use: return Input::Use;
		case Act::Fire: return Input::Fire;
		case Act::Grenade: return Input::Grenade;
		case Act::Melee: return Input::Melee;
		case Act::Heal: return Input::Heal;
		case Act::Boost: return Input::Boost;
		default: return 0u;
		}
	}
}

void StickSet::Clean()
{
	const StickSet D;
	Inner = Limit(Inner, 0.0, 0.4, D.Inner);
	Outer = Limit(Outer, 0.0, 0.3, D.Outer);
	Shape = static_cast<Curve>(static_cast<int>(Limit(static_cast<double>(Shape), 0.0, 2.0, 1.0)));
}

Push Shape(Push Raw, const StickSet& S)
{
	if (!std::isfinite(Raw.X) || !std::isfinite(Raw.Y))
	{
		return {};
	}
	const double L = std::sqrt(Raw.X * Raw.X + Raw.Y * Raw.Y);
	const double Reach = 1.0 - S.Outer;
	if (L <= S.Inner || L <= 0.0 || Reach <= S.Inner)
	{
		return {};
	}
	const double T = std::min((L - S.Inner) / (Reach - S.Inner), 1.0);
	double Out = T;
	if (S.Shape == Curve::Eased)
	{
		// A share of the even push left in, so the first of it is felt.
		Out = 0.25 * T + 0.75 * T * T;
	}
	else if (S.Shape == Curve::Swift)
	{
		// Slow to two thirds of the way, then quickly to the end.
		Out = T < 0.65 ? T * 0.46 : 0.299 + (T - 0.65) * (0.701 / 0.35);
	}
	return {Raw.X / L * Out, Raw.Y / L * Out};
}

void LookSet::Clean()
{
	const LookSet D;
	Yaw = Limit(Yaw, 40.0, 420.0, D.Yaw);
	Pitch = Limit(Pitch, 30.0, 300.0, D.Pitch);
	Aim = Limit(Aim, 0.15, 1.0, D.Aim);
	Scope = Limit(Scope, 0.1, 1.0, D.Scope);
	Rush = Limit(Rush, 0.0, 1.5, D.Rush);
}

Push Looker::Step(Push S, const LookSet& L, double Ads, bool bScoped, double Dt)
{
	Dt = Limit(Dt, 0.0, 0.1, 0.0);
	const double Out = std::sqrt(S.X * S.X + S.Y * S.Y);
	// (No rush while aiming: it would throw the sights past what they are being brought to.)
	AtRim = Out >= RushAt && Ads < 0.5 ? AtRim + Dt : 0.0;
	const double Rush = 1.0 + L.Rush * Limit((AtRim - RushAfter) / RushOver, 0.0, 1.0, 0.0);
	const double Share = 1.0 + (Limit(Ads, 0.0, 1.0, 0.0)) * ((bScoped ? L.Scope : L.Aim) - 1.0);
	// (Only sideways: looking up and down fast helps nobody.)
	return {S.X * L.Yaw * Share * Rush * Dt, S.Y * L.Pitch * Share * Dt * (L.bInvert ? -1.0 : 1.0)};
}

const char* EngineName(Key K)
{
	static const char* const Names[] = {"Gamepad_FaceButton_Bottom", "Gamepad_FaceButton_Right", "Gamepad_FaceButton_Left", "Gamepad_FaceButton_Top",
		"Gamepad_LeftShoulder", "Gamepad_RightShoulder", "Gamepad_LeftTrigger", "Gamepad_RightTrigger", "Gamepad_LeftThumbstick", "Gamepad_RightThumbstick",
		"Gamepad_DPad_Up", "Gamepad_DPad_Down", "Gamepad_DPad_Left", "Gamepad_DPad_Right", "Gamepad_Special_Left", "Gamepad_Special_Right"};
	const int I = static_cast<int>(K);
	return IsKey(I) ? Names[I] : "";
}

Key ByEngineName(const std::string& Name)
{
	for (int I = 0; I < Keys; ++I)
	{
		if (Name == EngineName(static_cast<Key>(I)))
		{
			return static_cast<Key>(I);
		}
	}
	return Key::None;
}

const char* NameOf(Act A)
{
	static const char* const Names[] = {"none", "jump", "crouch", "prone", "reload", "use", "swap", "pistol", "aim", "fire", "grenade", "tactical", "kind", "sprint", "melee",
		"lean_l", "lean_r", "heal", "boost", "goggles", "eat", "drink", "sheet", "map", "view"};
	const int I = static_cast<int>(A);
	return I >= 0 && I < static_cast<int>(Act::Count) ? Names[I] : Names[0];
}

const std::vector<Line>& LayoutOf(int Which)
{
	static const std::vector<Line> Standard = {
		{Key::Down, How::Press, Act::Jump}, {Key::Right, How::Tap, Act::Crouch}, {Key::Right, How::Hold, Act::Prone},
		{Key::Left, How::Tap, Act::Reload}, {Key::Left, How::Hold, Act::Use}, {Key::Up, How::Tap, Act::Swap}, {Key::Up, How::Hold, Act::Pistol},
		{Key::L1, How::Press, Act::Tactical}, {Key::R1, How::Press, Act::Grenade}, {Key::L2, How::Press, Act::Aim}, {Key::R2, How::Press, Act::Fire},
		{Key::L3, How::Press, Act::Sprint}, {Key::L3, How::Aimed, Act::LeanLeft}, {Key::R3, How::Press, Act::Melee}, {Key::R3, How::Aimed, Act::LeanRight},
		{Key::PadUp, How::Press, Act::Heal}, {Key::PadRight, How::Tap, Act::View}, {Key::PadRight, How::Hold, Act::Boost},
		{Key::PadDown, How::Tap, Act::Eat}, {Key::PadDown, How::Hold, Act::Drink}, {Key::PadLeft, How::Tap, Act::Kind}, {Key::PadLeft, How::Hold, Act::Goggles},
		{Key::View, How::Tap, Act::Sheet}, {Key::View, How::Hold, Act::Map},
	};
	static const std::vector<std::vector<Line>> All = [] {
		const auto Changed = [](std::vector<std::pair<Key, Key>> Pairs) {
			std::vector<Line> L = Standard;
			for (Line& One : L)
			{
				for (const auto& [A, B] : Pairs)
				{
					if (One.Which == A)
					{
						One.Which = B;
						break;
					}
					if (One.Which == B)
					{
						One.Which = A;
						break;
					}
				}
			}
			return L;
		};
		// The strike on the button and the stances on the stick: down without the thumb leaving it.
		std::vector<Line> Tactical = Standard;
		for (Line& One : Tactical)
		{
			if (One.Which == Key::Right)
			{
				One = One.By == How::Tap ? Line{Key::R3, How::Tap, Act::Crouch} : Line{Key::R3, How::Hold, Act::Prone};
			}
			else if (One.Which == Key::R3 && One.By == How::Press)
			{
				One = {Key::Right, How::Press, Act::Melee};
			}
		}
		std::vector<Line> Bumpers = Changed({{Key::L1, Key::L2}, {Key::R1, Key::R2}});
		// The left hand aims and fires, the right thumb's buttons stay.
		std::vector<Line> Left = Changed({{Key::L2, Key::R2}, {Key::L1, Key::R1}});
		return std::vector<std::vector<Line>>{Standard, Tactical, Bumpers, Left};
	}();
	return All[static_cast<std::size_t>(Which >= 0 && Which < Layouts ? Which : 0)];
}

Key KeyFor(Act A, int LayoutIndex, How* By)
{
	for (const Line& L : LayoutOf(LayoutIndex))
	{
		if (L.Does == A)
		{
			if (By)
			{
				*By = L.By;
			}
			return L.Which;
		}
	}
	return Key::None;
}

std::array<int, static_cast<std::size_t>(Key::Count)> Options::Same()
{
	std::array<int, static_cast<std::size_t>(Key::Count)> Out{};
	for (int I = 0; I < Keys; ++I)
	{
		Out[static_cast<std::size_t>(I)] = I;
	}
	return Out;
}

void Options::Swap(Key Logical, Key Pressed)
{
	// (The menu button always opens the menu: the way back out of a layout gone wrong.)
	if (!IsKey(static_cast<int>(Logical)) || !IsKey(static_cast<int>(Pressed)) || Logical == Key::Menu || Pressed == Key::Menu)
	{
		return;
	}
	int& Mine = Swapped[static_cast<std::size_t>(Logical)];
	for (int& Other : Swapped)
	{
		if (Other == static_cast<int>(Pressed))
		{
			std::swap(Mine, Other);
			return;
		}
	}
}

void Options::Clean()
{
	Move.Clean();
	Look.Clean();
	Turn.Clean();
	TriggerAt = Limit(TriggerAt, 0.05, 0.9, 0.25);
	Layout = Layout >= 0 && Layout < Layouts ? Layout : 0;
	std::array<int, static_cast<std::size_t>(Key::Count)> Seen{};
	bool bWhole = Swapped[static_cast<std::size_t>(Key::Menu)] == static_cast<int>(Key::Menu);
	for (const int K : Swapped)
	{
		bWhole = bWhole && IsKey(K) && Seen[static_cast<std::size_t>(IsKey(K) ? K : 0)]++ == 0;
	}
	if (!bWhole)
	{
		Swapped = Same();
	}
}

void Buttons::Begin(Act A)
{
	switch (A)
	{
	case Act::Aim: bAim = Set.bToggleAim ? !bAim : true; break;
	case Act::Crouch:
		if (Set.bToggleCrouch)
		{
			// Lying, it comes up to a crouch; crouched, it stands.
			const bool bUp = bCrouch;
			bCrouch = bProne || !bUp;
			bProne = false;
		}
		else
		{
			bCrouch = true;
			bProne = false;
		}
		break;
	case Act::Prone:
		bProne = !bProne;
		bCrouch = false;
		break;
	case Act::Jump:
		// Down, the button stands up first, as the genre has it.
		if ((bCrouch || bProne) && !bInAir)
		{
			bCrouch = bProne = false;
			return;
		}
		Taps |= Input::Jump;
		Holding |= Input::Jump;
		break;
	case Act::Sprint: bSprint = Set.bToggleSprint ? !bSprint : true; break;
	case Act::LeanLeft: Lean = Set.bToggleLean && Lean < 0 ? 0 : -1; break;
	case Act::LeanRight: Lean = Set.bToggleLean && Lean > 0 ? 0 : 1; break;
	case Act::Tactical:
		Taps |= Input::Grenade;
		Holding |= Input::Grenade;
		break;
	case Act::Kind: Kind = Kind == 1 ? 2 : 1; break;
	case Act::Swap:
		if (bPistol)
		{
			bPistol = bSecond = false;
		}
		else if (bSecond || !bSecondGun)
		{
			bSecond = false;
			bPistol = true;
		}
		else
		{
			bSecond = true;
		}
		Presses |= Bit(A);
		break;
	case Act::Pistol:
		bPistol = true;
		bSecond = false;
		Presses |= Bit(Act::Swap);
		break;
	default:
		if (const uint32_t B = RuleBit(A))
		{
			Taps |= B;
			Holding |= B;
		}
		else
		{
			Presses |= Bit(A);
		}
		break;
	}
}

void Buttons::End(Act A)
{
	switch (A)
	{
	case Act::Aim: bAim = Set.bToggleAim ? bAim : false; break;
	case Act::Crouch: bCrouch = Set.bToggleCrouch ? bCrouch : false; break;
	case Act::Sprint: bSprint = Set.bToggleSprint ? bSprint : false; break;
	case Act::LeanLeft:
	case Act::LeanRight: Lean = Set.bToggleLean ? Lean : 0; break;
	case Act::Tactical: Holding &= ~Input::Grenade; break;
	default: Holding &= ~RuleBit(A); break;
	}
}

void Buttons::Step(uint32_t Pressed, double Forward, double Dt)
{
	Taps = 0;
	// The player's own changes: what stands under each button.
	uint32_t Down = 0;
	for (int I = 0; I < Keys; ++I)
	{
		const int P = Set.Swapped[static_cast<std::size_t>(I)];
		Down |= IsKey(P) && (Pressed & (1u << static_cast<uint32_t>(P))) != 0 ? 1u << static_cast<uint32_t>(I) : 0u;
	}
	const std::vector<Line>& Lines = LayoutOf(Set.Layout);
	const auto Find = [&Lines](Key K, How By) {
		for (const Line& L : Lines)
		{
			if (L.Which == K && L.By == By)
			{
				return L.Does;
			}
		}
		return Act::None;
	};
	bool bTactical = false;
	for (int I = 0; I < Keys; ++I)
	{
		const Key K = static_cast<Key>(I);
		const std::size_t At = static_cast<std::size_t>(I);
		const bool bDown = (Down & Bit(K)) != 0, bBefore = (Was & Bit(K)) != 0;
		const Act Held = Find(K, How::Hold), Tapped = Find(K, How::Tap);
		// A crouch held instead of tapped cannot share its button's tap: it begins at once.
		const bool bAtOnce = Tapped == Act::Crouch && !Set.bToggleCrouch;
		if (bDown && !bBefore)
		{
			For[At] = 0.0;
			const Act Aimed = bAim ? Find(K, How::Aimed) : Act::None;
			const Act Plain = Find(K, How::Press);
			Doing[At] = Aimed != Act::None ? Aimed : (Plain != Act::None ? Plain : (bAtOnce ? Tapped : Act::None));
			if (Doing[At] != Act::None)
			{
				Begin(Doing[At]);
			}
			else if (Held == Act::None && Tapped != Act::None)
			{
				// Nothing to wait for: it acts as it goes down.
				Doing[At] = Tapped;
				Begin(Tapped);
			}
		}
		else if (bDown)
		{
			const double Before = For[At];
			For[At] += std::max(Dt, 0.0);
			if (Doing[At] == Act::None && Held != Act::None && Before < HoldSeconds && For[At] >= HoldSeconds)
			{
				Doing[At] = Held;
				Begin(Held);
			}
		}
		else if (bBefore)
		{
			if (Doing[At] != Act::None)
			{
				End(Doing[At]);
			}
			else if (Tapped != Act::None && For[At] < HoldSeconds)
			{
				Begin(Tapped);
				End(Tapped);
			}
			Doing[At] = Act::None;
		}
		bTactical = bTactical || Doing[At] == Act::Tactical;
	}
	Was = Down;
	// A run ends with the stick; so does a lean with the aim it was made in.
	if (Set.bToggleSprint && Forward < 0.4)
	{
		bSprint = false;
	}
	if (!bAim)
	{
		Lean = 0;
	}
	Now = Taps | Holding;
	Now |= bAim ? Input::Aim : 0u;
	Now |= bCrouch ? Input::Crouch : 0u;
	Now |= bProne ? Input::Prone : 0u;
	Now |= bPistol ? Input::Secondary : (bSecond ? Input::Weapon2 : 0u);
	Now |= Lean < 0 ? Input::LeanLeft : (Lean > 0 ? Input::LeanRight : 0u);
	if (bTactical)
	{
		Now |= Kind == 1 ? Input::Smoke : Input::Flash;
	}
	if ((bSprint || (Set.bAutoSprint && Forward > 0.95)) && !bAim && !bCrouch && !bProne && (Now & Input::Fire) == 0)
	{
		Now |= Input::Sprint;
	}
}

bool Buttons::Take(Act A)
{
	const bool bWas = (Presses & Bit(A)) != 0;
	Presses &= ~Bit(A);
	return bWas;
}

bool Buttons::Holds(Act A) const
{
	return std::find(Doing.begin(), Doing.end(), A) != Doing.end();
}

void Buttons::Follow(bool bIsCrouched, bool bIsProne, bool bIsPistol)
{
	bCrouch = bIsCrouched;
	bProne = bIsProne;
	bPistol = bIsPistol;
	bSecond = bSecond && !bIsPistol;
}

void Buttons::ReleaseAll()
{
	Was = Now = Taps = Holding = Presses = 0;
	Doing.fill(Act::None);
	For.fill(0.0);
	bAim = bSprint = false;
	Lean = 0;
}

Kind KindOf(const std::string& Device)
{
	std::string D;
	for (const char C : Device)
	{
		D += static_cast<char>(C >= 'A' && C <= 'Z' ? C - 'A' + 'a' : C);
	}
	const auto Has = [&D](const char* What) { return D.find(What) != std::string::npos; };
	if (Has("dualsense") || Has("dualshock") || Has("ps4") || Has("ps5") || Has("playstation") || Has("sony"))
	{
		return Kind::Shapes;
	}
	if (Has("xbox") || Has("xinput") || Has("gameinput") || Has("microsoft"))
	{
		return Kind::Letters;
	}
	return Kind::Plain;
}

}  // namespace Wow::Pads
