// Hair and beards of single locks: cards of a few dozen hairs each, rooted where they grow and combed as they fall.
#pragma once

#include "heads.h"

struct Style
{
	double top = 0.022, side = 0.009;     // how long over the crown, and over the ears (m)
	double lift = 0.6;                    // how far it stands up from the scalp at its root (radians)
	double back = 0;                      // how far the front's line has gone back (m)
	double bald = 0;                      // 1: only round the sides
	enum Way { CROWN, PART, SWEPT, CURLS, TAIL, BUN, BOB } way = CROWN;
	int cards = 900;
	double wide = 0.0085;
};
// The way an avatar's hair is worn with each of his three faces.
Style styleOf(const std::string& avatar, int face);

// How much hair grows at `r` (from the middle between the eyes, metres), 0..1.
double grows(const V3& r, bool female, const Style& s);

// Locks on the head `m` (its hair pressed flat), and those of its beard (shown by how full it is).
void locks(Mesh& m, const Skeleton& s, const Style& how, bool beard, uint64_t seed);

// The same head's locks further off: fewer, and each wider.
Mesh fewerLocks(const Mesh& m, double part);
// A mesh without its locks, and the locks alone.
Mesh onlyOf(const Mesh& m, bool strands);

// The hairs of a card: four tufts side by side, roots at the top.
Picture tufts();
