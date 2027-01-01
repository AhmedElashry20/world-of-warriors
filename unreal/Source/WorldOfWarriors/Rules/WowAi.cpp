// World of Warriors: enemy AI rules (see WowAi.h). Standard C++ only.
#include "WowAi.h"
#include "WowCombat.h"

#include <algorithm>
#include <cmath>

namespace Wow::Ai
{
namespace
{
	double TacticalFactor(double Tactical)
	{
		return Math::Clamp(1.0 - (Tactical - 5.0) * Senses::TacticalPerPoint, Senses::TacticalFloor, 1.0);
	}
}

const char* StateName(State S)
{
	switch (S)
	{
	case State::Patrol: return "patrol";
	case State::Investigate: return "investigate";
	case State::Combat: return "combat";
	case State::Retreat: return "retreat";
	case State::Search: return "search";
	}
	return "?";
}

double SightRangeFor(const Contact& C, bool bNight, double SightScale)
{
	if (!C.bAlive || C.bSpawnProtected)
	{
		return 0.0;
	}
	double R = Senses::SightRange * (bNight ? (C.bFiring ? Senses::FlashNight : Senses::NightSight) : 1.0);
	if (C.Stance == 1)
	{
		R *= Senses::CrouchSight;
	}
	else if (C.Stance == 2)
	{
		R *= Senses::ProneSight;
	}
	const double Air = std::isfinite(SightScale) ? Math::Clamp(SightScale, 0.0, 1.0) : 1.0;
	return R * TacticalFactor(C.Tactical) * Air;
}

double StepsHeardWithin(const Contact& C)
{
	if (!C.bAlive || C.Speed < 0.3)
	{
		return 0.0;
	}
	const double R = C.bSprinting ? Senses::StepsSprint : (C.Stance != 0 ? Senses::StepsQuiet : Senses::StepsRun);
	return R * TacticalFactor(C.Tactical);
}

bool CanSee(const Vec3& Eye, double Yaw, const Contact& C, bool bNight, bool bAlreadyFighting, const IAiWorld& World, double SightScale, double* Height)
{
	const double Range = SightRangeFor(C, bNight, SightScale);
	if (Range <= 0.0)
	{
		return false;
	}
	const Vec3 Chest = C.Position + Vec3{0.0, C.ChestHeight, 0.0};
	const Vec3 To = Chest - Eye;
	const double D = To.Length();
	const bool bNotice = D < Senses::NoticeRange;
	if (D > Range && !bNotice)
	{
		return false;
	}
	const Vec3 Forward = Math::RotateYaw({0.0, 0.0, -1.0}, Yaw);
	const Vec3 FlatTo = Vec3{To.X, 0.0, To.Z}.Normalized();
	const double Angle = std::acos(Math::Clamp(Forward.Dot(FlatTo), -1.0, 1.0));
	const bool bInCone = Angle < Senses::SightCone * (bNight ? Senses::NightCone : 1.0);
	// Someone already being fought stays in view a little longer, out of the cone too.
	if (!(bInCone || bNotice || (bAlreadyFighting && D < Range * 0.5)))
	{
		return false;
	}
	const bool bChest = World.Clear(Eye, Chest);
	if (Height)
	{
		*Height = bChest ? C.ChestHeight : C.EyeHeight;
	}
	return bChest || World.Clear(Eye, C.Position + Vec3{0.0, C.EyeHeight, 0.0});
}

void Notice::Tick(double Dt, const Vec3& Eye, double Yaw, const Contact& C, bool bNight, const IAiWorld& World, double SightScale, double HearScale)
{
	if (!std::isfinite(Dt) || Dt <= 0.0)
	{
		return;
	}
	const double D = (C.Position + Vec3{0.0, C.ChestHeight, 0.0} - Eye).Length();
	if (CanSee(Eye, Yaw, C, bNight, false, World, SightScale))
	{
		const double Range = std::max(SightRangeFor(C, bNight, SightScale), Senses::NoticeRange + 1.0);
		const double Far = Math::Clamp((D - Senses::NoticeRange) / (Range - Senses::NoticeRange), 0.0, 1.0);
		const double Moves = C.bSprinting ? 1.5 : (C.Speed < 0.3 ? 0.6 : 1.0);
		S = std::min(1.0, S + Dt * Moves / (Quickest + (Slowest - Quickest) * Far));
		At = C.Position;
	}
	else if (C.bAlive && D < StepsHeardWithin(C) * HearScale)
	{
		S = std::max(S, std::min(EarMost, S + Dt * EarMost / ByEar));
		At = C.Position;
	}
	else
	{
		S = std::max(0.0, S - Dt / Forgets);
	}
}

Brain::Brain(uint64_t Seed) : Rng(Math::Mix(Seed)) {}

void Brain::Fresh()
{
	const Math::Random Kept = Rng;
	const double MySkill = Skill;
	const Rounds MyRounds = Round;
	*this = Brain(1);
	Rng = Kept;
	Skill = MySkill;
	Round = MyRounds;
}

void Brain::SetState(State S)
{
	Mode = S;
	InState = 0.0;
	Wait = 0.0;
	FireLeft = 0.0;
	bCovered = false;
	bHiding = false;
	CoverCheck = 0.0;
	Prone = 0.0;
	bStrafe = false;
	StrafeLeft = 0.0;
	HoldLeft = 0.0;
	bPlanned = false;
	bVia = false;
	bAsked = false;
	if (S != State::Combat)
	{
		Held = 0.0;
		Press = 0.0;
	}
	if (S == State::Investigate || S == State::Search)
	{
		Unseen = 0.0;
	}
}

void Brain::HearShot(const Vec3& From, const Vec3& Me, bool bMate)
{
	if (Mode == State::Combat || Mode == State::Retreat)
	{
		return;
	}
	if (bMate || (From - Me).Length() > Senses::Hearing)
	{
		// Too far to know more than about where, or one of its own: worth coming nearer.
		if (Mode == State::Patrol)
		{
			Round.HearFar(From, Me, Rng);
		}
		return;
	}
	LastKnown = From;
	SetState(State::Investigate);
}

bool Brain::HearReport(const Vec3& At, const Vec3& Me)
{
	if (Mode == State::Combat || Mode == State::Retreat || (At - Me).Length() > ReportRange)
	{
		return false;
	}
	// (On the way there already: it goes on, to the newer place.)
	const bool bGoing = Mode == State::Investigate && (At - LastKnown).Length() < 25.0;
	LastKnown = At;
	if (!bGoing)
	{
		SetState(State::Investigate);
	}
	return true;
}

void Brain::TakeDamage(double Amount, double MaxHealth, const Vec3& From)
{
	Morale = std::max(0.0, Morale - Amount / std::max(MaxHealth, 1.0) * WoundMorale);
	Prone = std::min(Prone, 0.6);
	if (Mode != State::Combat && Mode != State::Retreat)
	{
		// Shot at from somewhere unseen: it knows the direction.
		LastKnown = From;
		SetState(State::Investigate);
	}
	else if (Mode == State::Combat && !bVisible && Quiet > 0.4)
	{
		// Fighting one it does not see: the one who hits it is the one to face.
		LastKnown = From;
		Unseen = 0.0;
		CoverCheck = 0.0;
		bAsked = false;
	}
}

void Brain::FriendDown(const Vec3& Where, const Vec3& Me)
{
	if ((Where - Me).Length() < 30.0)
	{
		Morale = std::max(0.0, Morale - FriendDownMorale);
	}
}

void Brain::Flashed(double Fuse)
{
	AwayLeft = std::max(0.0, Fuse) + 0.2;
	Rush = RushFor;
}

void Brain::Smoked(const Vec3& At)
{
	// Four metres behind it, seen from the enemy.
	const Vec3 Away = Vec3{At.X - LastKnown.X, 0.0, At.Z - LastKnown.Z}.Normalized();
	HideAt = At + Away * 4.0;
	HideLeft = 9.0;
}

void Brain::GiveUpWay()
{
	Round.Drop();
	bCovered = false;
	bVia = false;
	Rush = 0.0;
	HideLeft = 0.0;
	CoverCheck = std::max(CoverCheck, 2.0);
	if (Mode == State::Investigate || Mode == State::Retreat)
	{
		SetState(State::Search);
		bStay = true;
	}
	else if (Mode == State::Search)
	{
		SetState(State::Patrol);
	}
	else if (Mode == State::Patrol)
	{
		++PatrolIndex;
	}
}

// Who it sees and hears now.
void Brain::Look(const Vec3& Me, const Vec3& Eye, double Yaw, bool bNight, const std::vector<Contact>& Enemies, const IAiWorld& World)
{
	const Contact* Best = nullptr;
	double BestD = 1e300;
	double BestHeight = 1.3;
	const Contact* Heard = nullptr;
	for (const Contact& C : Enemies)
	{
		double Height = 1.3;
		// (One knocked down is no danger: he counts as three times as far.)
		const double D = (C.Position - Me).Length() * (C.bHelpless ? 3.0 : 1.0);
		if (BlindLeft <= 0.0 && D < BestD && CanSee(Eye, Yaw, C, bNight, Mode == State::Combat && C.Id == Target, World, SightScale, &Height))
		{
			Best = &C;
			BestD = D;
			BestHeight = Height;
		}
		if (Heard == nullptr && D < StepsHeardWithin(C) * (std::isfinite(HearScale) ? Math::Clamp(HearScale, 0.0, 1.0) : 1.0))
		{
			Heard = &C;
		}
	}
	bVisible = Best != nullptr;
	if (Best)
	{
		if (Best->Id != Target || (Mode != State::Combat && Mode != State::Retreat))
		{
			Seen = 0.0;
			React = (ReactionLeast + (Reaction - ReactionLeast) * Rng.Unit()) / std::max(Skill, 0.1);
			// (A weak shot now and then fights without a thought of cover; a good one never.)
			bCareless = Rng.Unit() < Math::Clamp(0.9 - Skill, 0.0, 0.6);
			bFoeBot = Best->bBot;
			Aim.Meet(BestD, Aiming(), Rng);
			CoverCheck = 0.0;
		}
		Target = Best->Id;
		LastKnown = Best->Position;
		FoeSpeed = Best->Speed;
		FoeChest = BestHeight;
		Unseen = 0.0;
		Quiet = 0.0;
		if (Mode != State::Combat && Mode != State::Retreat)
		{
			SetState(State::Combat);
		}
	}
	else if (Heard != nullptr && (Mode == State::Patrol || Mode == State::Search))
	{
		LastKnown = Heard->Position;
		SetState(State::Investigate);
	}
}

// On to `To` by the ways there are; false: it is there, or there is none.
bool Brain::Go(const Vec3& Me, const Vec3& To, const IAiWorld& World, Intent& Out, double Within)
{
	if (!bAsked || (To - Asked).Length() > 1.0)
	{
		bAsked = true;
		Asked = To;
		bFound = World.Stand(To, 9.0, Found);
	}
	if (!bFound || Flat(Me, Found) <= Within)
	{
		return false;
	}
	Out.bMove = true;
	Out.MoveTo = Found;
	return true;
}

// Standing guard: it looks down whichever way is open the furthest, another every few seconds.
double Brain::WatchOff(double Clock)
{
	const double T = std::fmod(std::max(0.0, Clock), 2.0 * (WatchTurn + WatchRest));
	const auto Turned = [](double Share) { return WatchHalf * std::cos(Math::Pi * Share); };
	if (T < WatchRest)
	{
		return WatchHalf;
	}
	if (T < WatchRest + WatchTurn)
	{
		return Turned((T - WatchRest) / WatchTurn);
	}
	return T < 2.0 * WatchRest + WatchTurn ? -WatchHalf : -Turned((T - 2.0 * WatchRest - WatchTurn) / WatchTurn);
}

void Brain::Hold(double Dt, const Vec3& Eye, const IAiWorld& World, Intent& Out)
{
	if (bWary)
	{
		// (And a moment longer, after it has lost interest.)
		HoldLook = WaryAt + Vec3{0.0, 1.2, 0.0} - Eye;
		HoldLeft = 1.5;
	}
	HoldLeft -= Dt;
	if (bGuard)
	{
		if (!bWatch || Flat(WatchFrom, Eye) > 1.5 || Flat(WatchOf, GuardAt) > 1.0)
		{
			// Away from what it guards, or as near to that as there is something to see.
			bWatch = true;
			WatchFrom = Eye;
			WatchOf = GuardAt;
			WatchClock = Rng.Unit() * 2.0 * (WatchTurn + WatchRest);
			const Vec3 Off{Eye.X - GuardAt.X, 0.0, Eye.Z - GuardAt.Z};
			const Vec3 Away = Off.Length() > 0.5 ? Off.Normalized() : Vec3{0.0, 0.0, -1.0};
			double Best = -INFINITY;
			for (const double Turn : {0.0, 0.5, -0.5, 1.0, -1.0})
			{
				const Vec3 Way = Math::RotateYaw(Away, Turn);
				double Open = 0.0;
				for (const double R : {5.0, 10.0, 18.0, 28.0})
				{
					if (!World.Clear(Eye, Eye + Way * R))
					{
						break;
					}
					Open = R;
				}
				if (Open - 8.0 * std::abs(Turn) > Best)
				{
					Best = Open - 8.0 * std::abs(Turn);
					WatchWay = Way;
				}
			}
		}
		WatchClock += Dt;
		if (HoldLeft <= 0.0)
		{
			HoldLook = Math::RotateYaw(WatchWay, WatchOff(WatchClock)) * 20.0;
		}
	}
	else if (HoldLeft <= 0.0)
	{
		HoldLeft = Rng.Range(1.1, 2.6);
		double Best = -1.0;
		for (int K = 0; K < 5; ++K)
		{
			const Vec3 Way = Math::RotateYaw({0.0, 0.0, -1.0}, Rng.Unit() * Math::Tau);
			double Open = 0.0;
			for (const double R : {6.0, 14.0, 28.0, 45.0})
			{
				if (!World.Clear(Eye, Eye + Way * R))
				{
					break;
				}
				Open = R;
			}
			if (Open > Best)
			{
				Best = Open;
				HoldLook = Way * 20.0;
			}
		}
	}
	Out.bLook = true;
	Out.LookAt = Eye + HoldLook;
}

// The hands: the sights, the bursts, the magazine.
void Brain::Shoot(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, Intent& Out)
{
	const double Dist = Flat(Me, LastKnown);
	const double Hand = Aiming();
	Aim.Step(Dt, Dist, bVisible ? FoeSpeed : 0.0, Body.Speed, Hand, Rng);
	Out.Target = Target;
	Out.bLook = true;
	Out.LookAt = LastKnown + Vec3{0.0, bVisible ? FoeChest : 1.3, 0.0};
	Out.AimYaw = Aim.Yaw();
	Out.AimPitch = Aim.Pitch();
	Out.bAim = Dist > AimBeyond;
	if (Body.Ammo <= 0 || (Body.Ammo < std::min(8, Body.Magazine / 3) && (!bVisible || bHiding)))
	{
		Out.bReload = true;
		return;
	}
	if (!bVisible || BlindLeft > 0.0 || Body.bReloading || Seen < React || (bHiding && Dist > Near))
	{
		return;
	}
	if (Pause > 0.0)
	{
		Pause -= Dt;
		return;
	}
	// Only roughly on him: not while the view is still turning there.
	const double Want = std::atan2(-(Out.LookAt.X - Eye.X), -(Out.LookAt.Z - Eye.Z)) + Out.AimYaw;
	if (std::fabs(Math::Wrap(Yaw - Want, -Math::Pi, Math::Pi)) > 0.09)
	{
		return;
	}
	if (FireLeft <= 0.0)
	{
		FireLeft = Dist > 25.0 ? Rng.Range(0.18, 0.45) : (Dist > 10.0 ? Rng.Range(0.3, 0.7) : Rng.Range(0.5, 1.0));
		Aim.Burst(Dist, Hand, Rng);
	}
	FireLeft -= Dt;
	Out.bFire = true;
	if (FireLeft <= 0.0)
	{
		Pause = Dist > 10.0 ? Rng.Range(0.5, 1.1) : Rng.Range(0.2, 0.5);
	}
}

// Where to be in a fight. `Goal`: a place to be taken whatever happens (null: none).
void Brain::Fight(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, const Vec3* Goal, const IAiWorld& World, Intent& Out)
{
	const double Dist = Flat(Me, LastKnown);
	const Vec3 To = Vec3{LastKnown.X - Me.X, 0.0, LastKnown.Z - Me.Z}.Normalized();
	Press = std::max(0.0, Press - Dt);
	Prone = std::max(0.0, Prone - Dt);
	BreakLeft = std::max(0.0, BreakLeft - Dt);

	// On to the place to be taken, firing on the walk by turns.
	if (Goal && Flat(Me, *Goal) > ObjectiveWithin)
	{
		const bool bClose = bVisible && Dist < PushNear;
		CloseFight = bClose ? CloseFight + Dt : 0.0;
		if (CloseFight > PushFightMax)
		{
			CloseFight = 0.0;
			BreakLeft = PushBreak;
		}
		if (Body.Health >= PushHurt && (BreakLeft > 0.0 || !bClose) && Go(Me, *Goal, World, Out))
		{
			bCovered = false;
			bHiding = false;
			Prone = 0.0;
			PushClock += Dt;
			if (bVisible && Dist < PushFire && std::fmod(PushClock, PushBeat * 2.0) < PushBeat)
			{
				Shoot(Dt, Me, Eye, Yaw, Out);
				Out.bAim = false;
			}
			else
			{
				Out.Target = Target;
				Out.bAlong = true;
				Out.bSprint = true;
			}
			return;
		}
	}
	else
	{
		CloseFight = 0.0;
	}

	// Cover: the one it has while it still is one, else the nearest.
	CoverCheck -= Dt;
	if (CoverCheck <= 0.0 && Press <= 0.0)
	{
		CoverCheck = 2.5;
		if (bCareless || Dist < Near)
		{
			bCovered = false;
		}
		else if (!bCovered || (CoverIs = Cover::Of(CoverAt, LastKnown, World)) == Cover::Kind::None)
		{
			bCovered = Cover::Find(Me, LastKnown, World, CoverAt, CoverIs);
			bOnWay = bCovered;
			bBound = false;
			bHiding = false;
			Peek = 0.0;
		}
		if (!bCovered && bVisible && Dist > ProneBeyond && Prone <= 0.0 && Rng.Unit() < 0.4)
		{
			Prone = Rng.Range(4.0, 9.0);
		}
	}
	// The same cover long enough: out of it and at him, one time in two round his side.
	Held = bCovered ? Held + Dt : std::max(0.0, Held - Dt * 2.0);
	BoundRest = std::max(0.0, BoundRest - Dt);
	if (Held > BoundAfter && BoundRest <= 0.0 && Dist > BoundBeyond && Body.Health >= PushHurt && !bOnWay)
	{
		// The next one, ten to twenty metres on; tried again a little later when there is none (and
		// when there is none for long, out of this one all the same: two who shoot at each other from
		// far off behind good walls would stay there for good).
		BoundRest = 1.5;
		const Vec3 Side{-To.Z, 0.0, To.X};
		const Vec3 Ahead = Me + To * Rng.Range(12.0, std::min(20.0, Dist - Near)) + Side * Rng.Range(-8.0, 8.0);
		Vec3 Ground;
		Vec3 Next;
		Cover::Kind What = Cover::Kind::None;
		if (World.Stand(Ahead, 5.0, Ground) && Cover::Find(Ground, LastKnown, World, Next, What) && Flat(Next, LastKnown) < Dist - 6.0 && World.Stand(Next, 2.0, Next))
		{
			CoverAt = Next;
			CoverIs = What;
			bOnWay = true;
			bBound = true;
			Held = 0.0;
			CoverCheck = 8.0;
		}
	}
	if (Held > (Body.Health >= PushHurt ? HoldMost : HoldHurt))
	{
		Held = 0.0;
		bCovered = false;
		Press = PressFor;
		CoverCheck = PressFor;
		bPressFlank = Rng.Unit() < 0.5;
		const Vec3 Back = To * -1.0;
		PressVia = LastKnown + Math::RotateYaw(Back, Rng.Range(0.7, 1.2) * (Rng.Unit() < 0.5 ? -1.0 : 1.0)) * std::min(14.0, Dist * 0.7);
	}
	if (Press > 0.0 && (!bVisible || Dist > Near * 1.5))
	{
		bHiding = false;
		Shoot(Dt, Me, Eye, Yaw, Out);
		if (bPressFlank && Go(Me, PressVia, World, Out))
		{
			return;
		}
		bPressFlank = false;
		if (!Go(Me, LastKnown, World, Out))
		{
			Press = 0.0;
		}
		return;
	}
	if (bCovered)
	{
		if (Flat(Me, CoverAt) > (bOnWay ? 0.6 : 1.4))
		{
			// (At a run, unless he is in sight: then it backs into cover firing.)
			bOnWay = true;
			bHiding = false;
			Shoot(Dt, Me, Eye, Yaw, Out);
			Out.bMove = true;
			Out.MoveTo = CoverAt;
			bBound = bBound && Dist > PushNear;
			if (bBound)
			{
				Out.bFire = false;
			}
			if (!bVisible || bBound || (Dist > PushNear * 1.5 && Seen < React))
			{
				Out.bAlong = Flat(Me, CoverAt) > 2.0;
				Out.bSprint = Out.bAlong;
				Out.bAim = false;
			}
			return;
		}
		bOnWay = false;
		bBound = false;
		Peek -= Dt;
		if (Peek <= 0.0)
		{
			bHiding = !bHiding || (Body.Ammo < std::min(8, Body.Magazine / 3));
			Peek = bHiding ? Rng.Range(1.0, 2.0) : Rng.Range(1.5, 3.0);
		}
		Shoot(Dt, Me, Eye, Yaw, Out);
		Out.bCrouch = bHiding && CoverIs == Cover::Kind::Low;
		Out.Lean = bHiding ? 0 : (CoverIs == Cover::Kind::LeanRight ? 1 : (CoverIs == Cover::Kind::LeanLeft ? -1 : 0));
		return;
	}
	bHiding = false;
	Shoot(Dt, Me, Eye, Yaw, Out);
	if (Prone > 0.0)
	{
		Out.bProne = true;
		return;
	}
	if (!bVisible)
	{
		// Gone from sight: after him.
		Go(Me, LastKnown, World, Out);
		return;
	}
	// In the open: to one side or the other, nearer or further, a step or two at a time.
	StrafeLeft -= Dt;
	if (StrafeLeft <= 0.0)
	{
		StrafeLeft = Rng.Range(0.6, 1.6);
		const double Way = std::floor(Rng.Unit() * 3.0) - 1.0;
		const Vec3 Side{-To.Z, 0.0, To.X};
		Vec3 Want = Side * Way;
		if (Dist > Far)
		{
			Want = Want + To;
		}
		else if (Dist < Near * 0.6)
		{
			Want = Want - To;
		}
		bStrafe = Want.Length() > 0.1 && World.Stand(Me + Want.Normalized() * 3.0, 1.0, StrafeTo);
	}
	if (bStrafe && Flat(Me, StrafeTo) > 0.4)
	{
		Out.bMove = true;
		Out.bStep = true;
		Out.MoveTo = StrafeTo;
	}
	else
	{
		// Still for a moment: lower, for the long ones.
		Out.bCrouch = Dist > 20.0;
	}
}

Intent Brain::Think(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, double HealthShare, bool bNight,
	const std::vector<Contact>& Enemies, const std::vector<Vec3>& Patrol, const IAiWorld& World)
{
	InState += Dt;
	Morale = std::min(1.0, Morale + MoraleRecovery * Dt);
	BlindLeft = std::max(0.0, BlindLeft - Dt);
	Quiet += Dt;

	LookLeft -= Dt;
	if (LookLeft <= 0.0)
	{
		LookLeft = LookEvery;
		Look(Me, Eye, Yaw, bNight, Enemies, World);
	}
	else if (bVisible)
	{
		// Between two looks the eye stays on him.
		const auto Him = std::find_if(Enemies.begin(), Enemies.end(), [this](const Contact& C) { return C.Id == Target && C.bAlive; });
		bVisible = Him != Enemies.end() && BlindLeft <= 0.0;
		LastKnown = bVisible ? Him->Position : LastKnown;
	}

	Intent Out;
	Out.Mode = Mode;
	// A live grenade beside it: away, whatever else is going on.
	const Vec3* Danger = nullptr;
	for (const Vec3& G : Dangers)
	{
		if ((G - Me).Length() < GrenadeFlee && (!Danger || (G - Me).Length() < (*Danger - Me).Length()))
		{
			Danger = &G;
		}
	}
	if (Danger)
	{
		Vec3 Off{Me.X - Danger->X, 0.0, Me.Z - Danger->Z};
		Off = Off.Length() < 0.1 ? Math::RotateYaw({0.0, 0.0, 1.0}, Yaw) : Off.Normalized();
		// (Straight away from it, or as near to that as there is ground; between walls a shorter way, and at the last one
		// that goes round something. Any that leaves him further from it is better than to stand there.)
		const double Now = Flat(*Danger, Me);
		struct Way { double Far, Within; };
		for (const Way& W : {Way{6.0, 1.5}, Way{3.5, 1.0}, Way{7.0, 4.0}})
		{
			for (const double Turn : {0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1, 2.8, -2.8})
			{
				Vec3 There;
				if (!Out.bMove && World.Stand(Me + Math::RotateYaw(Off, Turn) * W.Far, W.Within, There) && Flat(*Danger, There) > Now + 1.0)
				{
					Out.bMove = true;
					Out.MoveTo = There;
				}
			}
		}
		bCovered = false;
		Out.bAlong = true;
		Out.bSprint = true;
		return Out;
	}

	// Falling back when the fight goes badly.
	if (Mode == State::Combat && Morale < RetreatBelow && HealthShare < 0.5)
	{
		Vec3 Away{Me.X - LastKnown.X, 0.0, Me.Z - LastKnown.Z};
		if (Away.Length() < 0.01)
		{
			Away = Math::RotateYaw({0.0, 0.0, 1.0}, Yaw);
		}
		RetreatTo = Me + Away.Normalized() * RetreatDistance;
		SetState(State::Retreat);
	}

	// Hurt and out of sight: it treats itself where it is, low.
	if (HideLeft > 0.0)
	{
		HideLeft = Body.Health >= Care::HealBelow ? 0.0 : HideLeft - Dt;
	}
	const bool bHeals = (Body.bTreating && !bVisible)
		|| Care::WantsHeal(Body.Health, Body.bBleeding, Body.bLimbHurt, Body.bHasCure, Body.bBusy, Mode, Quiet);
	const bool bPill = !bHeals && Care::WantsPills(Body.Pills, Body.Boost, Body.bBusy, bVisible, Body.Health, Mode, Quiet);
	if ((bHeals || bPill) && !(Mode == State::Retreat && Flat(Me, RetreatTo) > ArriveWithin && InState < RetreatMax * 0.7))
	{
		Out.bHeal = bHeals;
		Out.bPills = bPill;
		Out.bCrouch = true;
		if (Mode != State::Patrol)
		{
			Out.bLook = true;
			Out.LookAt = LastKnown + Vec3{0.0, 1.3, 0.0};
		}
		return Out;
	}

	const Vec3* Goal = bObjective && !Patrol.empty() ? &Patrol[PatrolIndex % Patrol.size()] : nullptr;
	switch (Mode)
	{
	case State::Patrol:
	{
		Vec3 To;
		bool bGo = false;
		if (!Goal && Round.IsSet())
		{
			bGo = Round.Where(Me, Dt, World, Rng, To) && Go(Me, To, World, Out, Rounds::There);
			Out.bSprint = bGo && Flat(Me, To) > (Round.OnRumour() ? 30.0 : (bNight ? 25.0 : 12.0));
			Out.bCrouch = Round.IsWatching();
		}
		else if (!Patrol.empty())
		{
			To = Patrol[PatrolIndex % Patrol.size()];
			if (Wait > 0.0)
			{
				Wait -= Dt;
				if (Wait <= 0.0 && !Goal)
				{
					++PatrolIndex;
				}
			}
			else if (!Go(Me, To, World, Out))
			{
				Wait = Goal ? 0.5 : Rng.Range(2.0, 5.0);
			}
			else
			{
				bGo = true;
				Out.bSprint = bObjective && Flat(Me, To) > HurryBeyond;
			}
			// At the place it was sent to it keeps low; a guard stands.
			Out.bCrouch = !bGo && Goal && !bGuard;
		}
		if (bGo)
		{
			Out.bAlong = true;
			Out.Glance = Out.bSprint ? 0.0 : std::sin(InState * 1.1) * 0.6;
		}
		else
		{
			Hold(Dt, Eye, World, Out);
		}
		break;
	}
	case State::Investigate:
	{
		if (!bPlanned)
		{
			// From far it comes in from a side, one time in two.
			bPlanned = true;
			const double D = Flat(Me, LastKnown);
			if (D > 35.0 && Rng.Unit() < 0.5)
			{
				const Vec3 Back = Vec3{Me.X - LastKnown.X, 0.0, Me.Z - LastKnown.Z}.Normalized();
				const Vec3 Want = LastKnown + Math::RotateYaw(Back, Rng.Range(0.7, 1.2) * (Rng.Unit() < 0.5 ? -1.0 : 1.0)) * 18.0;
				bVia = World.Stand(Want, 9.0, Via);
			}
		}
		// (The place to be taken comes before a noise further off than this.)
		if (Goal && Flat(Me, *Goal) > ObjectiveWithin && Flat(Me, LastKnown) > Far && Go(Me, *Goal, World, Out))
		{
			Out.bAlong = true;
			Out.bSprint = true;
			break;
		}
		if (bVia && !Go(Me, Via, World, Out, 4.0))
		{
			bVia = false;
		}
		if (InState > InvestigateFor || (!bVia && !Go(Me, LastKnown, World, Out)))
		{
			SetState(State::Search);
			Hold(Dt, Eye, World, Out);
			break;
		}
		Out.bSprint = Flat(Me, LastKnown) > 20.0;
		if (Out.bSprint || !World.Clear(Eye, LastKnown + Vec3{0.0, 1.4, 0.0}))
		{
			Out.bAlong = true;
			Out.Glance = Out.bSprint ? 0.0 : std::sin(InState * 1.4) * 0.5;
		}
		else
		{
			Out.bLook = true;
			Out.LookAt = LastKnown + Vec3{0.0, 1.4, 0.0};
		}
		break;
	}
	case State::Combat:
	{
		if (bVisible)
		{
			Seen += Dt;
		}
		else if (!bHiding)
		{
			Unseen += Dt;
			if (Unseen > LoseAfter && AwayLeft <= 0.0 && Rush <= 0.0)
			{
				SetState(State::Search);
				Hold(Dt, Eye, World, Out);
				break;
			}
		}
		if (AwayLeft > 0.0)
		{
			// Its stun grenade is about to go off there: not into its own eyes.
			AwayLeft -= Dt;
			Out.Target = Target;
			Out.bLook = true;
			Out.LookAt = Eye + Vec3{Me.X - LastKnown.X, 0.0, Me.Z - LastKnown.Z};
			break;
		}
		if (Rush > 0.0)
		{
			Rush = bVisible ? 0.0 : Rush - Dt;
			if (Rush > 0.0 && Go(Me, LastKnown, World, Out))
			{
				Out.Target = Target;
				Out.bAlong = true;
				Out.bSprint = true;
				break;
			}
			Rush = 0.0;
		}
		if (HideLeft > 0.0 && !bVisible && Go(Me, HideAt, World, Out, 1.0))
		{
			Out.Target = Target;
			Out.bAlong = true;
			break;
		}
		Fight(Dt, Me, Eye, Yaw, Goal, World, Out);
		break;
	}
	case State::Retreat:
	{
		const bool bThere = !Go(Me, RetreatTo, World, Out);
		if (Morale > RallyAbove || InState > RetreatMax)
		{
			SetState(State::Search);
			bStay = true;  // (it does not run straight back in)
			Hold(Dt, Eye, World, Out);
			Out.bMove = false;
			break;
		}
		if (bThere && bVisible)
		{
			// He came after it: no further.
			SetState(State::Combat);
			Morale = std::max(Morale, RetreatBelow);
		}
		// Only fires back at someone very close.
		if (bVisible && (bThere || Flat(Me, LastKnown) < Near))
		{
			Seen += Dt;
			Shoot(Dt, Me, Eye, Yaw, Out);
			break;
		}
		Out.Target = Target;
		Out.bSprint = !bThere;
		Out.bAlong = !bThere;
		Out.bCrouch = bThere;
		Out.bLook = bThere;
		Out.LookAt = LastKnown + Vec3{0.0, 1.3, 0.0};
		break;
	}
	case State::Search:
	{
		if (Goal && Flat(Me, *Goal) > ObjectiveWithin && Go(Me, *Goal, World, Out))
		{
			Out.bAlong = true;
			Out.bSprint = true;
			SetState(State::Patrol);
			break;
		}
		if (!bPlanned)
		{
			// To the last place it knows of first (or looking about where it is), with time to get there.
			bPlanned = true;
			SearchAt = bStay ? Me : LastKnown;
			const double Way = Flat(Me, SearchAt);
			Wait = 3.0 + Way / 4.0;
			SearchMost = SearchFor + Way / 5.0;
			bStay = false;
		}
		if (InState > SearchMost)
		{
			SetState(State::Patrol);
			Hold(Dt, Eye, World, Out);
			break;
		}
		Wait -= Dt;
		if (Wait <= 0.0)
		{
			// The next place to check, round where the player was last known to be.
			const double A = Rng.Unit() * Math::Tau;
			const double R = Rng.Range(2.0, 8.0);
			SearchAt = LastKnown + Vec3{std::cos(A) * R, 0.0, std::sin(A) * R};
			Wait = Rng.Range(3.0, 5.0);
		}
		if (Go(Me, SearchAt, World, Out))
		{
			Out.bAlong = true;
			Out.Glance = std::sin(InState * 1.6) * 0.7;
		}
		else
		{
			Hold(Dt, Eye, World, Out);
		}
		// Not going on with half a magazine.
		Out.bReload = Body.Ammo < Body.Magazine / 2;
		break;
	}
	}
	if (Mode == State::Patrol && Body.Ammo < Body.Magazine * 2 / 3)
	{
		Out.bReload = true;
	}
	Out.Mode = Mode;
	return Out;
}

Thrower::Thrower(uint64_t Seed) : Rng(Math::Mix(Seed ^ 0x7468726f77ull)) {}

ThrowPlan Thrower::Aim(const Vec3& Hand, const Vec3& At, const IAiWorld& World, double Skill)
{
	const Vec3 Flat{At.X - Hand.X, 0.0, At.Z - Hand.Z};
	const double Yaw = std::atan2(-Flat.X, -Flat.Z);
	for (const bool bHigh : {false, true})
	{
		const Vec3 Solved = GrenadeSim::AimToLand(Hand, At, 9.8, bHigh);
		if (Solved.Z == 0.0)
		{
			continue;
		}
		// The arc must be clear up to its last stretch (the last one falls in behind the cover).
		const std::vector<Vec3> Arc = GrenadeSim::FlightPoints(Hand, Yaw, Solved.X, Solved.Y, 10);
		bool bClear = true;
		for (size_t I = 0; I + 2 < Arc.size() && bClear; ++I)
		{
			bClear = World.Clear(Arc[I], Arc[I + 1]);
		}
		if (!bClear)
		{
			continue;
		}
		ThrowPlan P;
		P.bThrow = true;
		P.Yaw = Yaw;
		P.Pitch = Solved.X;
		P.Flight = Solved.Y;
		P.At = At;
		// Cooked so it goes off soon after landing; a less skilled bot cooks less (more time to run).
		const double Full = Math::Clamp(GrenadeSim::Fuse - Solved.Y - FuseAtLanding, 0.0, MaxCook);
		P.Cook = Full * Math::Clamp(Skill, 0.0, 1.0);
		return P;
	}
	return {};
}

ThrowPlan Thrower::Decide(double Dt, const Brain& B, const Vec3& Hand, int Grenades, const std::vector<Vec3>& Friends,
	const IAiWorld& World, int Flashes, int Smokes)
{
	Wait = std::max(0.0, Wait - Dt);
	SmokeWait = std::max(0.0, SmokeWait - Dt);
	if (B.Mode != State::Combat || B.Target == 0 || B.IsBlind())
	{
		return {};
	}
	const Vec3 To{B.LastKnown.X - Hand.X, 0.0, B.LastKnown.Z - Hand.Z};
	const double D = To.Length();
	// Badly hurt, the enemy about, and something to treat itself with: a smoke halfway, high, so it
	// comes down steeply and stays where it lands.
	if (Smokes > 0 && SmokeWait <= 0.0 && B.Body.Health < SmokeBelow && B.Body.bHasCure && B.QuietFor() < Care::HealHidden && D > SmokeNear && D < SmokeFar)
	{
		SmokeWait = SmokeEvery;
		const Vec3 Spot = Vec3{Hand.X, B.LastKnown.Y + 0.1, Hand.Z} + To.Normalized() * Math::Clamp(D * 0.5, SmokeShort, D - 6.0);
		const Vec3 Solved = GrenadeSim::AimToLand(Hand, Spot, 9.8, true);
		if (Solved.Z != 0.0)
		{
			ThrowPlan P;
			P.bThrow = true;
			P.Kind = ThrowKind::Smoke;
			P.Yaw = std::atan2(-To.X, -To.Z);
			P.Pitch = Solved.X;
			P.Flight = Solved.Y;
			P.At = Spot;
			P.Cook = 0.05;
			return P;
		}
	}
	if ((Grenades <= 0 && Flashes <= 0) || Wait > 0.0 || B.QuietFor() < HiddenFor)
	{
		return {};
	}
	const bool bFrag = Grenades > 0 && D >= MinRange && D <= MaxRange;
	const bool bFlash = Flashes > 0 && D >= FlashNear && D <= FlashFar;
	if (!bFrag && !bFlash)
	{
		return {};
	}
	const bool bMates = std::any_of(Friends.begin(), Friends.end(), [&B](const Vec3& F) { return (F - B.LastKnown).Length() < FriendClear; });
	if (bMates)
	{
		return {};
	}
	const double Roll = Rng.Unit();
	if (Roll >= 1.0 - std::exp(-Rate * Dt))
	{
		return {};
	}
	ThrowPlan P = Aim(Hand, B.LastKnown + Vec3{0.0, 0.1, 0.0}, World, B.Skill);
	P.Kind = bFlash && (!bFrag || Rng.Unit() < FlashShare) ? ThrowKind::Flash : ThrowKind::Frag;
	// Thrown or not (nothing clear), the bot waits before thinking of it again.
	Wait = P.bThrow ? Cooldown : Cooldown * 0.25;
	return P;
}

namespace
{
	bool OutOfSight(State S, double UnseenFor)
	{
		return S != State::Combat || UnseenFor >= Care::HealHidden;
	}
}

bool Care::WantsHeal(double Health, bool bBleeding, bool bLimbHurt, bool bHasCure, bool bBusy, State S, double UnseenFor)
{
	const bool bWounded = bBleeding || bLimbHurt;
	if ((Health >= HealBelow && !bWounded) || !bHasCure || bBusy)
	{
		return false;
	}
	return OutOfSight(S, UnseenFor);
}

bool Care::WantsPills(int Pills, double Boost, bool bBusy, bool bEnemyInSight, double Health, State S, double UnseenFor)
{
	if (Pills <= 0 || Boost >= PillsBelow || bBusy || bEnemyInSight)
	{
		return false;
	}
	if (Health >= PillsHurt && S != State::Combat && S != State::Search)
	{
		return false;
	}
	return OutOfSight(S, UnseenFor);
}

} // namespace Wow::Ai
