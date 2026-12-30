#include "WowTouch.h"

#include "WowCombat.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>

namespace Wow::Touch
{

namespace
{
	double Clamp(double V, double Lo, double Hi) { return V < Lo ? Lo : (V > Hi ? Hi : V); }
	double Clean(double V, double Lo, double Hi, double Fallback) { return std::isfinite(V) ? Clamp(V, Lo, Hi) : Fallback; }
	uint32_t Bit(Btn B) { return 1u << static_cast<uint32_t>(B); }

	struct Name4
	{
		double Look, Aim, Swift, Firing;
	};
	const Name4 Presets[3] = {{0.35, 0.4, 0.25, 0.75}, {0.55, 0.55, 0.5, 0.85}, {0.85, 0.7, 0.8, 0.95}};
	bool Close(double A, double B) { return std::fabs(A - B) < 1e-6; }
}

double Vec::Length() const { return std::sqrt(X * X + Y * Y); }

const std::vector<Spot>& Spots()
{
	// The test bed's places (as the phone shooters lay them out): the big fire button under the right
	// thumb with aim above it, jump, crouch and prone along the bottom right, a second fire button over
	// the stick. Those it has not (goggles, food and drink of the Life mode) sit where its falcon sat.
	static const std::vector<Spot> All = {
		{Btn::Fire, "fire", 0.86, 0.6, 70.0, false},
		{Btn::FireLeft, "fire_l", 0.11, 0.44, 44.0, false},
		{Btn::Aim, "aim", 0.945, 0.4, 42.0, false},
		{Btn::Jump, "jump", 0.95, 0.76, 40.0, false},
		{Btn::Crouch, "crouch", 0.815, 0.9, 35.0, false},
		{Btn::Prone, "prone", 0.9, 0.895, 38.0, false},
		{Btn::Reload, "reload", 0.725, 0.9, 33.0, false},
		{Btn::Grenade, "grenade", 0.735, 0.72, 30.0, false},
		{Btn::Kind, "smoke", 0.695, 0.6, 24.0, false},
		{Btn::Swap, "swap", 0.78, 0.47, 30.0, false},
		{Btn::Fists, "fists", 0.78, 0.355, 25.0, false},
		{Btn::Use, "use", 0.655, 0.72, 32.0, false},
		{Btn::Heal, "heal", 0.6, 0.6, 27.0, false},
		{Btn::Boost, "boost", 0.6, 0.475, 24.0, false},
		{Btn::NightVision, "goggles", 0.69, 0.475, 24.0, false},
		{Btn::Eat, "eat", 0.52, 0.6, 24.0, false},
		{Btn::Drink, "drink", 0.52, 0.475, 24.0, false},
		{Btn::Pause, "pause", 0.715, 0.07, 27.0, false},
		{Btn::Map, "map", 0.785, 0.07, 27.0, true},
		{Btn::View, "view", 0.645, 0.07, 27.0, true},
		{Btn::Look, "look", 0.79, 0.24, 28.0, true},
		{Btn::LeanLeft, "lean_l", 0.22, 0.4, 27.0, false},
		{Btn::LeanRight, "lean_r", 0.3, 0.4, 27.0, false},
		{Btn::Bag, "bag", 0.575, 0.07, 27.0, false},
		{Btn::Talk, "talk", 0.06, 0.21, 27.0, false},
	};
	return All;
}

const Spot& SpotOf(Btn B)
{
	const std::vector<Spot>& All = Spots();
	const int I = static_cast<int>(B);
	return All[static_cast<std::size_t>(I >= 0 && I < Buttons ? I : 0)];
}

Btn ByName(const std::string& Name)
{
	for (const Spot& S : Spots())
	{
		if (Name == S.Name)
		{
			return S.Which;
		}
	}
	return Btn::None;
}

bool Layout::operator==(const Layout& O) const
{
	if (Own.size() != O.Own.size())
	{
		return false;
	}
	for (const auto& [Name, C] : Own)
	{
		const auto It = O.Own.find(Name);
		if (It == O.Own.end() || !Close(C.X, It->second.X) || !Close(C.Y, It->second.Y) || !Close(C.Size, It->second.Size) || !Close(C.Alpha, It->second.Alpha))
		{
			return false;
		}
	}
	return true;
}

std::string Layout::Save() const
{
	std::string Out;
	for (const auto& [Name, C] : Own)
	{
		if (C.Same())
		{
			continue;
		}
		char Buf[96];
		std::snprintf(Buf, sizeof(Buf), ":%.4f,%.4f,%.2f,%.2f;", C.X, C.Y, C.Size, C.Alpha);
		Out += Name + Buf;
	}
	return Out;
}

Layout Layout::Load(const std::string& Text)
{
	Layout Out;
	std::size_t At = 0;
	while (At < Text.size())
	{
		std::size_t End = Text.find(';', At);
		End = End == std::string::npos ? Text.size() : End;
		const std::string One = Text.substr(At, End - At);
		At = End + 1;
		const std::size_t Colon = One.find(':');
		if (Colon == std::string::npos || ByName(One.substr(0, Colon)) == Btn::None)
		{
			continue;
		}
		double N[4] = {-1.0, -1.0, 1.0, 1.0};
		const char* P = One.c_str() + Colon + 1;
		int Read = 0;
		for (; Read < 4; ++Read)
		{
			char* Next = nullptr;
			N[Read] = std::strtod(P, &Next);
			if (Next == P)
			{
				break;
			}
			P = *Next == ',' ? Next + 1 : Next;
		}
		if (Read < 4 || !std::isfinite(N[0]) || !std::isfinite(N[1]))
		{
			continue;
		}
		Changed C;
		if (N[0] >= 0.0 && N[1] >= 0.0)
		{
			C.X = Clamp(N[0], InsideX, 1.0 - InsideX);
			C.Y = Clamp(N[1], InsideY, 1.0 - InsideY);
		}
		C.Size = Clean(N[2], SizeMin, SizeMax, 1.0);
		C.Alpha = Clean(N[3], AlphaMin, 1.0, 1.0);
		Out.Own[One.substr(0, Colon)] = C;
	}
	return Out;
}

void Options::Clean()
{
	const Options D;
	Size = Touch::Clean(Size, 0.7, 1.4, D.Size);
	Opacity = Touch::Clean(Opacity, 0.3, 1.0, D.Opacity);
	Look = Touch::Clean(Look, 0.15, 1.5, D.Look);
	Aim = Touch::Clean(Aim, 0.2, 1.0, D.Aim);
	Scope = Touch::Clean(Scope, 0.1, 1.0, D.Scope);
	Firing = Touch::Clean(Firing, 0.3, 1.5, D.Firing);
	Swiftness = Touch::Clean(Swiftness, 0.0, 1.0, D.Swiftness);
	GyroSpeed = Touch::Clean(GyroSpeed, 0.3, 3.0, D.GyroSpeed);
}

void Preset(Options& O, int Which)
{
	const Name4& P = Presets[Which < 0 ? 0 : (Which > 2 ? 2 : Which)];
	O.Look = P.Look;
	O.Aim = P.Aim;
	O.Swiftness = P.Swift;
	O.Firing = P.Firing;
}

int PresetOf(const Options& O)
{
	for (int I = 0; I < 3; ++I)
	{
		if (Close(O.Look, Presets[I].Look) && Close(O.Aim, Presets[I].Aim) && Close(O.Swiftness, Presets[I].Swift) && Close(O.Firing, Presets[I].Firing))
		{
			return I;
		}
	}
	return -1;
}

double SwiftGain(double UnitsPerSecond, double Swiftness)
{
	if (!std::isfinite(UnitsPerSecond))
	{
		return 1.0;
	}
	const double T = Clamp((UnitsPerSecond - SwiftFrom) / (SwiftFull - SwiftFrom), 0.0, 1.0);
	return 1.0 + SwiftMost * Clamp(Swiftness, 0.0, 1.0) * T * T * (3.0 - 2.0 * T);
}

Vec GyroTurn(double RightAxis, double UpAxis, double Dt, const Options& O, bool bAiming)
{
	if (O.Gyro == GyroWhen::Off || (O.Gyro == GyroWhen::Aiming && !bAiming) || !std::isfinite(RightAxis) || !std::isfinite(UpAxis))
	{
		return {};
	}
	// Turned left (about the screen's upright axis) the view goes left; its top tilted towards the
	// face, up.
	const Vec Rate{-UpAxis, RightAxis};
	if (Rate.Length() < GyroStill)
	{
		return {};
	}
	return Rate * (Clamp(Dt, 0.0, 0.1) * O.GyroSpeed);
}

const Changed* Pad::OwnOf(Btn B) const
{
	const std::map<std::string, Changed>& From = bEditing ? Draft.Own : Set.Places.Own;
	const auto It = From.find(SpotOf(B).Name);
	return It == From.end() ? nullptr : &It->second;
}

double FitFor(double Millimetres)
{
	// (A phone's glass is 58 to 72 mm high; from there on the same button is as large in the hand.)
	return std::isfinite(Millimetres) && Millimetres > 72.0 ? Clamp(80.0 / Millimetres, 0.5, 1.0) : 1.0;
}

Vec Pad::Reach(double X, double Y) const
{
	// Held to its own side and to the bottom; the bar at the top to the top.
	const double Down = Y < 0.15 ? Y * Fit : 1.0 - (1.0 - Y) * Fit;
	const double Across = X < 0.5 ? X * Fit : 1.0 - (1.0 - X) * Fit;
	return {Mirror(Across) * W, Down * 720.0};
}

Vec Pad::Home() const { return Reach(StickX, StickY); }

Vec Pad::StickAt() const { return StickFinger >= 0 ? StickFrom : Home(); }

Vec Pad::Where(Btn B) const
{
	const Spot& S = SpotOf(B);
	const Changed* C = OwnOf(B);
	// (A place the player chose is a place on his screen: never mirrored.)
	if (C && C->X >= 0.0)
	{
		return {C->X * W, C->Y * 720.0};
	}
	// The bar at the top stands clear of the middle, where the compass and the score are, on any width.
	return Reach(S.X, S.Y);
}

double Pad::Radius(Btn B) const
{
	const Changed* C = OwnOf(B);
	const double Drop = B == Btn::Jump && Is.Drop != 0 && Is.bCanLeave && !bEditing ? DropSize : 1.0;
	return SpotOf(B).Radius * Fit * Set.Size * (C ? C->Size : 1.0) * Drop;
}

double Pad::Alpha(Btn B) const
{
	const Changed* C = OwnOf(B);
	return Set.Opacity * (C ? C->Alpha : 1.0);
}

double Pad::Give(Btn B, double Time) const
{
	const int I = static_cast<int>(B);
	if (I < 0 || I >= Buttons || !bPressed[I])
	{
		return 0.0;
	}
	return Clamp(1.0 - (Time - PressedAt[I]) / PressSeconds, 0.0, 1.0);
}

bool Pad::Shows(Btn B) const
{
	if (B == Btn::FireLeft && !Set.bLeftFire)
	{
		return false;
	}
	if (bEditing)
	{
		return true;
	}
	// The whole map open: its own bar closes it, and the stick still walks.
	if (Is.bMapOpen)
	{
		return false;
	}
	if (Is.bOut)
	{
		return B == Btn::Pause || B == Btn::Map || (B == Btn::Talk && Is.bVoice);
	}
	if (Is.Drop != 0)
	{
		return (B == Btn::Jump && Is.bCanLeave) || B == Btn::Map || B == Btn::Pause || B == Btn::Look || B == Btn::View || (B == Btn::Talk && Is.bVoice);
	}
	if (Is.bDriving)
	{
		return B == Btn::Use || B == Btn::Map || B == Btn::Pause || B == Btn::View || (B == Btn::Talk && Is.bVoice);
	}
	if (SpotOf(B).bExtra && !Set.bMore)
	{
		return false;
	}
	switch (B)
	{
	case Btn::Use: return Is.bUse;
	case Btn::Heal: return Is.bCanHeal;
	case Btn::Boost: return Is.bCanBoost;
	case Btn::NightVision: return Is.bGoggles;
	case Btn::Eat: return Is.bEat;
	case Btn::Drink: return Is.bDrink;
	case Btn::Bag: return Is.bLife || Set.bMore;
	case Btn::Kind: return bReady;
	case Btn::Talk: return Is.bVoice;
	default: return true;
	}
}

bool Pad::Lit(Btn B) const
{
	switch (B)
	{
	case Btn::Fire:
	case Btn::FireLeft: return bFire || bCook;
	case Btn::Aim: return bAim;
	case Btn::Crouch: return bCrouch;
	case Btn::Prone: return bProne;
	case Btn::LeanLeft: return Lean < 0;
	case Btn::LeanRight: return Lean > 0;
	case Btn::Grenade: return bReady;
	case Btn::Kind: return Kind != 0;
	case Btn::Talk: return bTalking;
	case Btn::Look: return bFreeLook;
	case Btn::Jump: return Is.Drop != 0 && Is.bCanLeave;
	default: return false;
	}
}

Btn Pad::At(Vec Point) const
{
	// The nearest by its own size, not the first in the list: two that touch are told apart fairly.
	Btn Best = Btn::None;
	double BestShare = 1.15;
	for (const Spot& S : Spots())
	{
		if (!Shows(S.Which))
		{
			continue;
		}
		const double Share = (Point - Where(S.Which)).Length() / std::max(Radius(S.Which), 1.0);
		if (Share <= BestShare)
		{
			Best = S.Which;
			BestShare = Share;
		}
	}
	return Best;
}

void Pad::Down(int Id, Vec Point, double Time)
{
	if (Id < 0 || !std::isfinite(Point.X) || !std::isfinite(Point.Y))
	{
		return;
	}
	// (The same finger down twice: its lift was lost to another window.)
	if (Held.count(Id) != 0 || StickFinger == Id)
	{
		Up(Id, Point, Time);
	}
	const Btn Hit = At(Point);
	if (bEditing)
	{
		if (Hit != Btn::None)
		{
			// (Taken where it is touched: it does not jump to have its middle under the finger.)
			Picked = Hit;
			Held[Id] = {Hit, Point, Time, Where(Hit) - Point};
		}
		return;
	}
	if (Hit != Btn::None)
	{
		Held[Id] = {Hit, Point, Time, {}};
		Press(Hit, Time);
		return;
	}
	const double Side = Set.bLeftHanded ? W - Point.X : Point.X;
	if (Side < W * StickPart && StickFinger < 0 && !Is.bOut && Is.Drop != 1)
	{
		// The stick touched again ends a locked run.
		bLocked = bRun = bOverLock = false;
		Moved = {};
		StickFinger = Id;
		StickFrom = Point;
		return;
	}
	Held[Id] = {Btn::None, Point, Time, {}};
}

void Pad::Press(Btn B, double Time)
{
	const int I = static_cast<int>(B);
	PressedAt[I] = Time;
	bPressed[I] = true;
	switch (B)
	{
	case Btn::Fire:
	case Btn::FireLeft:
		if (bReady)
		{
			bCook = bCookTap = true;
		}
		else
		{
			bFire = bFireTap = true;
		}
		break;
	case Btn::Aim:
		bAim = Set.bHoldAim ? true : !bAim;
		break;
	case Btn::Crouch:
		bCrouch = !bCrouch;
		bProne = false;
		break;
	case Btn::Prone:
		bProne = !bProne;
		bCrouch = false;
		break;
	case Btn::Jump: Taps |= Input::Jump; break;
	case Btn::Reload: Taps |= Input::Reload; break;
	case Btn::Fists:
		// A strike with the fists.
		Taps |= Input::Melee;
		break;
	case Btn::Use: Taps |= Input::Use; Holding |= Input::Use; break;
	case Btn::Heal: Taps |= Input::Heal; Holding |= Input::Heal; break;
	case Btn::Boost: Taps |= Input::Boost; Holding |= Input::Boost; break;
	case Btn::Swap:
		// Round the weapons carried: the first long gun, the second, the pistol.
		if (bPistol)
		{
			bPistol = bSecond = false;
		}
		else if (bSecond || !Is.bSecondGun)
		{
			bSecond = false;
			bPistol = true;
		}
		else
		{
			bSecond = true;
		}
		bReady = false;
		Presses |= Bit(B);
		break;
	case Btn::Grenade: bReady = !bReady; break;
	case Btn::Kind: Kind = (Kind + 1) % 3; break;
	case Btn::LeanLeft: Lean = Lean < 0 ? 0 : -1; break;
	case Btn::LeanRight: Lean = Lean > 0 ? 0 : 1; break;
	case Btn::Look: bFreeLook = true; break;
	case Btn::Talk: bTalking = true; break;
	default: Presses |= Bit(B); break;
	}
}

void Pad::Move(int Id, Vec Point, double Time)
{
	if (!std::isfinite(Point.X) || !std::isfinite(Point.Y))
	{
		return;
	}
	if (Id == StickFinger && !bEditing)
	{
		const Vec Raw = (Point - StickFrom) * (1.0 / (StickRadius * Fit));
		const double L = Raw.Length();
		Moved = L > 1.0 ? Raw * (1.0 / L) : Raw;
		// Running needs the thumb well past the top of the ring: a full push is a jog.
		bRun = Raw.Y < -RunPast;
		bOverLock = Raw.Y < -LockPast;
		return;
	}
	const auto It = Held.find(Id);
	if (It == Held.end())
	{
		return;
	}
	const Vec By = Point - It->second.Last;
	It->second.Last = Point;
	if (bEditing)
	{
		// (To the four places it is kept with, so what is kept is what was seen.)
		const auto Kept = [](double V) { return std::round(V * 1e4) / 1e4; };
		Changed& C = Draft.Own[SpotOf(It->second.On).Name];
		C.X = Kept(Clamp((Point.X + It->second.Grip.X) / W, InsideX, 1.0 - InsideX));
		C.Y = Kept(Clamp((Point.Y + It->second.Grip.Y) / 720.0, InsideY, 1.0 - InsideY));
		return;
	}
	Turn(Id, By, Time);
}

void Pad::Turn(int Id, Vec By, double Time)
{
	Finger& F = Held[Id];
	if (F.On == Btn::Look)
	{
		Free = Free + Vec{By.X, -By.Y} * (LookPerUnit * Set.Look);
		return;
	}
	// The fire buttons turn the view while they are held (the thumb holds the recoil down); so does
	// aim, when it is held to aim.
	if (F.On != Btn::None && F.On != Btn::Fire && F.On != Btn::FireLeft && !(F.On == Btn::Aim && Set.bHoldAim))
	{
		return;
	}
	double K = LookPerUnit * Set.Look;
	if (bAim)
	{
		K *= Is.bScoped ? Set.Scope : Set.Aim;
	}
	if (bFire)
	{
		K *= Set.Firing;
	}
	// A slow drag aims finely, a flick turns round.
	const double Span = Clamp(Time - F.At, 0.004, 0.1);
	F.At = Time;
	K *= SwiftGain(By.Length() / Span, Set.Swiftness);
	Look = Look + Vec{By.X, -By.Y} * K;
}

void Pad::Up(int Id, Vec, double)
{
	if (Id == StickFinger)
	{
		StickFinger = -1;
		bLocked = bOverLock;
		bRun = bLocked;
		bOverLock = false;
		Moved = bLocked ? Vec{0.0, -1.0} : Vec{};
		return;
	}
	const auto It = Held.find(Id);
	if (It == Held.end())
	{
		return;
	}
	const Btn B = It->second.On;
	Held.erase(It);
	if (bEditing)
	{
		return;
	}
	const auto StillOn = [this](Btn Which) {
		return std::any_of(Held.begin(), Held.end(), [Which](const auto& P) { return P.second.On == Which; });
	};
	switch (B)
	{
	case Btn::Fire:
	case Btn::FireLeft:
		if (!StillOn(Btn::Fire) && !StillOn(Btn::FireLeft))
		{
			bFire = false;
			if (bCook)
			{
				// Let go: it is thrown, and the weapon comes back up.
				bCook = bReady = false;
			}
		}
		break;
	case Btn::Aim: bAim = Set.bHoldAim ? false : bAim; break;
	case Btn::Use: Holding &= ~Input::Use; break;
	case Btn::Heal: Holding &= ~Input::Heal; break;
	case Btn::Boost: Holding &= ~Input::Boost; break;
	case Btn::Look: bFreeLook = false; Free = {}; break;
	case Btn::Talk: bTalking = false; break;
	default: break;
	}
}

bool Pad::IsDown(Btn B) const
{
	return std::any_of(Held.begin(), Held.end(), [B](const auto& P) { return P.second.On == B; });
}

void Pad::ReleaseAll()
{
	Held.clear();
	StickFinger = -1;
	Moved = {};
	Look = Free = {};
	bRun = bOverLock = bLocked = false;
	bFire = bFireTap = bCook = bCookTap = bReady = bFreeLook = bTalking = false;
	Taps = Holding = Presses = 0;
}

void Pad::Follow(bool bIsCrouched, bool bIsProne, bool bIsPistol)
{
	bCrouch = bIsCrouched;
	bProne = bIsProne;
	bPistol = bIsPistol;
	bSecond = bSecond && !bIsPistol;
}

uint32_t Pad::TakeButtons()
{
	if (bEditing || Is.bOut)
	{
		Taps = 0;
		bFireTap = bCookTap = false;
		return 0;
	}
	uint32_t B = Taps | Holding;
	Taps = 0;
	if (bFire || bFireTap || (Set.Fire == FireBy::Itself && Is.bOnEnemy && !bReady))
	{
		B |= Input::Fire;
	}
	if (bAim || ((bFire || bFireTap) && Set.Fire == FireBy::Aiming))
	{
		B |= Input::Aim;
	}
	bFireTap = false;
	if (bCook || bCookTap)
	{
		B |= Input::Grenade;
	}
	bCookTap = false;
	// (The kind chosen is told while one is in hand: the rules throw what the frame says.)
	if (bReady || (B & Input::Grenade) != 0)
	{
		B |= Kind == 1 ? Input::Smoke : (Kind == 2 ? Input::Flash : 0u);
	}
	if (bCrouch)
	{
		B |= Input::Crouch;
	}
	if (bProne)
	{
		B |= Input::Prone;
	}
	if (bPistol)
	{
		B |= Input::Secondary;
	}
	else if (bSecond)
	{
		B |= Input::Weapon2;
	}
	if (Lean != 0)
	{
		B |= Lean < 0 ? Input::LeanLeft : Input::LeanRight;
	}
	if (bRun && !bAim && !bCrouch && !bProne && (B & Input::Fire) == 0)
	{
		B |= Input::Sprint;
	}
	return B;
}

Vec Pad::TakeLook()
{
	const Vec L = Look;
	Look = {};
	return L;
}

Vec Pad::TakeFreeLook()
{
	const Vec L = Free;
	Free = {};
	return L;
}

bool Pad::TakePress(Btn B)
{
	const bool bWas = (Presses & Bit(B)) != 0;
	Presses &= ~Bit(B);
	return bWas;
}

}  // namespace Wow::Touch
