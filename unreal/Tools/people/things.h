// What the people carry, made in the hand that holds it.
#pragma once

#include "wardrobe.h"

struct Carried
{
	std::string name, act;       // and the clip it is carried in
	Mesh mesh;
};
std::vector<Carried> things(const Skeleton& s, const std::vector<Clip>& acts);
