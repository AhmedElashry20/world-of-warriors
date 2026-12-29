// The heads-up display's numbers: the crosshair's gap, the hit mark, the side a hit came from, the
// small map, ammunition and health, the score table's order.
#include "../Source/WorldOfWarriors/Rules/WowHudMath.h"
#include "harness.h"

using namespace Wow;

TEST(hud_crosshair)
{
	Near(Hud::SpreadToScreen(0.0, 640.0, 90.0), 0.0, "no spread: closed", 1e-9);
	Near(Hud::SpreadToScreen(45.0, 640.0, 90.0), 640.0, "the view's own half angle reaches its side", 1e-6);
	Near(Hud::SpreadToScreen(2.4, 640.0, 90.0), 26.82, "a rifle at the hip, 1280 wide", 0.01);
	Check(Hud::SpreadToScreen(2.4, 640.0, 60.0) > Hud::SpreadToScreen(2.4, 640.0, 90.0), "a narrower view shows it wider");
	Near(Hud::CrosshairSeen(0.0), 1.0, "seen at the hip", 1e-9);
	Near(Hud::CrosshairSeen(0.6), 0.0, "gone before the sight is up", 1e-9);
}

TEST(hud_hit_mark)
{
	Check(Hud::HitSize(Hud::Hit::Body, 0.0) > 1.5, "comes in from outside");
	Near(Hud::HitSize(Hud::Hit::Body, 0.2), 1.0, "and rests", 1e-9);
	Check(Hud::HitSize(Hud::Hit::Kill, 0.5) > 1.2, "a kill's drifts on");
	Near(Hud::HitAlpha(Hud::Hit::Head, 0.1), 1.0, "whole at first", 1e-9);
	Near(Hud::HitAlpha(Hud::Hit::Head, Hud::HitLife(Hud::Hit::Head)), 0.0, "gone at its end", 1e-9);
	Check(Hud::HitLife(Hud::Hit::Kill) > Hud::HitLife(Hud::Hit::Head) && Hud::HitLife(Hud::Hit::Head) > Hud::HitLife(Hud::Hit::Armour), "the more it did, the longer");
}

TEST(hud_side_of_a_hit)
{
	const Vec3 Me{10.0, 1.0, 10.0};
	Near(Hud::SideOf(Me, 0.0, {10.0, 1.0, 0.0}), 0.0, "ahead", 1e-9);
	Near(Hud::SideOf(Me, 0.0, {20.0, 5.0, 10.0}), 90.0, "from the right", 1e-9);
	Near(Hud::SideOf(Me, 0.0, {0.0, 1.0, 10.0}), -90.0, "from the left", 1e-9);
	Near(std::fabs(Hud::SideOf(Me, 0.0, {10.0, 1.0, 20.0})), 180.0, "from behind", 1e-9);
	// Turned a quarter to the left (west), what was ahead (north) is on the right.
	Near(Hud::SideOf(Me, Math::Pi * 0.5, {10.0, 1.0, 0.0}), 90.0, "turned left", 1e-9);
	Near(Hud::SideOf(Me, 1.0, Me), 0.0, "from nowhere: ahead", 1e-9);
	Near(Hud::HurtAlpha(0.0), 1.0, "shown whole", 1e-9);
	Near(Hud::HurtAlpha(Hud::HurtShown), 0.0, "and gone", 1e-9);
}

TEST(hud_small_map)
{
	const Vec2 Me{100.0, 50.0};
	Vec2 P = Hud::OnMap({100.0, 0.0}, Me, 0.0, 50.0);
	Near(P.X, 0.0, "north of one facing north: straight up", 1e-9);
	Near(P.Y, -1.0, "at the edge", 1e-9);
	P = Hud::OnMap({150.0, 50.0}, Me, 90.0, 50.0);
	Near(P.X, 0.0, "east of one facing east: straight up", 1e-9);
	Near(P.Y, -1.0, "at the edge too", 1e-9);
	P = Hud::OnMap({150.0, 50.0}, Me, 90.0, 50.0, true);
	Near(P.X, 1.0, "north up: east is right", 1e-9);
	Vec2 Far{3.0, -1.5};
	Check(Hud::HoldAtEdge(Far, 0.1), "past the edge");
	Near(Far.X, 0.9, "held at it", 1e-9);
	Near(Far.Y, -0.45, "the same way", 1e-9);
	Vec2 Near1{0.2, 0.1};
	Check(!Hud::HoldAtEdge(Near1, 0.1) && Near1.X == 0.2, "inside: as it is");
}

TEST(hud_ammunition_and_health)
{
	Check(Hud::AmmoState(30, 30, 90) == Hud::Ammo::Fine, "full");
	Check(Hud::AmmoState(7, 30, 90) == Hud::Ammo::Low, "a quarter: low");
	Check(Hud::AmmoState(0, 30, 90) == Hud::Ammo::Empty, "empty, more to load");
	Check(Hud::AmmoState(0, 30, 0) == Hud::Ammo::None, "nothing at all");
	Check(Hud::HealthLevel(1.0) == Hud::Level::Good && Hud::HealthLevel(0.4) == Hud::Level::Half && Hud::HealthLevel(0.1) == Hud::Level::Low, "health");
	Hud::Trail T;
	T.Step(100.0, 0.1);
	T.Step(60.0, 0.1);
	Near(T.Shown, 100.0, "what was lost waits", 1e-9);
	for (int I = 0; I < 20; ++I)
	{
		T.Step(60.0, 0.1);
	}
	Near(T.Shown, 60.0, "then runs down", 1e-9);
	T.Step(80.0, 0.1);
	Near(T.Shown, 80.0, "healed: at once", 1e-9);
	Near(Hud::GrenadeDanger(0.0), 1.0, "at one's feet", 1e-9);
	Near(Hud::GrenadeDanger(Hud::GrenadeNear), 0.0, "far enough", 1e-9);
}

TEST(hud_score_table)
{
	Check(Hud::Above({300, 2, 5, 1}, {200, 4, 0, 2}), "the score first");
	Check(Hud::Above({300, 3, 5, 1}, {300, 2, 0, 2}), "then the kills");
	Check(Hud::Above({300, 3, 1, 1}, {300, 3, 2, 2}), "then fewer deaths");
	Check(Hud::Above({0, 0, 0, 1}, {0, 0, 0, -3}) && !Hud::Above({0, 0, 0, -3}, {0, 0, 0, 1}), "then players before bots");
}
