// A quick picture of posed people, drawn here without the engine: to judge a cut or a pose in seconds.
#pragma once

#include "mesh.h"

struct Shown
{
	std::vector<V3> p, n;                  // posed
	const Mesh* mesh = nullptr;
	const Picture* head = nullptr;
	const Picture* body = nullptr;
	const Picture* hair = nullptr;
	const Picture* tufts = nullptr;        // (locks)
	V3 hairs{0.03, 0.02, 0.015};           // their colour
	double beard = 0;
	std::array<V3, 4> colours{};           // the person's cloth colours (0..1, as seen)
	V3 at;                                 // where he stands
	double yaw = 0;
};

Picture look(const std::vector<Shown>& all, const V3& eye, const V3& to, double fov, int w, int h);
