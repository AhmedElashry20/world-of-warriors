// The people's bones, their bodies on them, and their motion.
#pragma once

#include "mesh.h"

// The skirt of a robe hangs on bones of its own: this many round it, this many down it.
constexpr int ROUND = 12;
constexpr int DOWN = 5;

struct Skeleton
{
	bool female = false;
	std::vector<Bone> bones;          // ours: a root on the ground, the body's, the skirt's
	std::vector<std::string> from;    // what each is called in the Rocketbox files (empty: ours alone)
	std::vector<M34> back;            // the rests' inverses
	int skirt = 0;                    // the first of the skirt's bones (row by row, front first, towards his left)

	int find(const std::string& name) const;
	V3 at(const std::string& name) const { return bones[static_cast<size_t>(find(name))].rest.o; }
	// Whether bone `b` is `name` or hangs from it.
	bool under(int b, const std::string& name) const;
};

struct Body
{
	Mesh mesh;                        // the photographed person, every part of him
	Picture head, skin, hair;
};

// A clip on our bones: how each moves what hangs on it, 30 times a second.
struct Clip
{
	std::string name;
	bool loop = true;
	double pace = 0;                  // metres a second (the feet's; the root itself stays)
	std::vector<Pose> frames;
};

Skeleton skeletonOf(const Figure& f, bool female);
Body bodyOf(const std::string& folder, const std::string& name, const Skeleton& bones, bool female);
bool clipOf(const std::string& path, const Skeleton& bones, Clip& out);
// The skirt's bones where the legs alone would have them (for a pose that has had no cloth on it).
void skirtByLegs(const Skeleton& bones, Pose& p);
