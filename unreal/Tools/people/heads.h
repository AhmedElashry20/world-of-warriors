// Heads and what is worn on them.
#pragma once

#include "wardrobe.h"

// The skull under the hair: how far outside it a point is, and the point of it a way leads to.
struct Skull
{
	V3 middle, half;
	V3 on(const V3& way, double off) const;      // `way` from the middle
	double outside(const V3& p) const;
	V3 pushed(const V3& p, double off) const;    // the point of it (and `off` beyond) on the way to `p`
};
Skull skullOf(const Skeleton& s);

// How one face differs from the photographed one (metres, 0 as it is).
struct Face
{
	double nose = 0, bridge = 0, jaw = 0, chin = 0, cheek = 0, brow = 0, lips = 0, wide = 0, full = 0;
};
// The head of an avatar: `covered`: its hair pressed flat, for a cloth to lie on.
// `hidden`: its ears too. Its second colour: where hair grows, in the way he wears it with this face.
struct Style;
Mesh headOf(Model& m, const std::string& avatar, bool covered, const Face& f, const Style& how, bool locked, uint64_t seed);
// The body's parts of an avatar that show: its hands, its shoes and shins, what it wears above, below.
enum Shows { HANDS = 1, FEET = 2, ABOVE = 4, BELOW = 8, ALL = 16 };
Mesh skinOf(Model& m, const std::string& avatar, int shows, double thin = 1);

// A cloth laid over the head and let fall.
struct Cover
{
	bool corner = true;          // folded to a triangle (its long edge over the brow, its point behind); else a whole length
	double wide = 0.92;          // half its edge over the brow (m)
	double deep = 0.92;          // from the brow back and down
	double cell = 0.0165;
	double face = 0;             // how far its edge is held round the face: 0 the brow only, 1 closed under the chin
	double brow = 0.052;         // how far over the eyes
	int ends = 0;                // 0 falling in front, 1 one thrown over the other shoulder, 2 both behind
	bool cords = true;           // pressed to the skull all round, as under an agal
	bool wrapped = false;        // (a whole length:) one side drawn across the breast to the other shoulder
	double under = 0.011;        // the thickness of what he wears beneath
	double stiff = 1.5e-6;
	double colour = 0, weave = 0;
};
Mesh covering(Model& m, const std::string& on, const Cover& c);
Mesh agal(Model& m, double colour);
// A cloth across the face, to under the eyes.
Mesh veil(Model& m, double colour);
// A turban of so many turns of cloth: thick as `roll` (m), standing `high` over the skull's crown.
Mesh turban(Model& m, int turns, double roll, double high, double lean, double colour, bool tail);
Mesh cap(Model& m, double low, double high, bool flat, double colour);
