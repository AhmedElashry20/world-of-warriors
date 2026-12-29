// Cuts cloth to a person and lets it fall on him: a garment is a loose shape round the body, turned
// into a sheet of small triangles, longer round than the shape is (so that it folds), then dropped.
#pragma once

#include "body.h"

struct Cut
{
	std::string name;
	bool torso = true;
	double chest = 0.03, waist = 0.05, hip = 0.05;   // how far it stands off the body (m)
	double hem = 0.10;                                // where it ends over the ground
	double flare = 0.05;                              // how much wider (radius) at the hem than at the hips
	double sleeve = 1.0;                              // of the arm: 0 none, 1 to the wrist
	double shoulder = 0.030, elbow = 0.030, cuff = 0.022;    // how far the sleeve stands off the arm
	double neck = 0.0;                                // the neck's opening: lower (m) than the collar's usual place
	double deep = 0.0;                                // how much lower in front than behind
	double slit = 0.0;                                // open down the breast this far (m)
	double open = 0.0;                                // the front: a gap this wide (half, m) all the way down
	double full = 1.12;                               // how much more cloth round than the shape's own
	double tall = 1.02;                               // and along
	double cell = 0.018;                              // the triangles' size
	double stiff = 0.35;                              // 0 silk .. 1 felt
	double weight = 1.0;
	double off = 0.004;                               // how far it lies off what is under it
	double colour = 0;                                // which of the person's four colours (0, .25, .5, .75)
	bool buttoned = false;                            // an open front that keeps its place
};

// What cloth lies on: a posed surface, moving.
struct Under
{
	std::vector<std::array<int, 3>> tri;
	std::vector<V3> now, next;        // its corners at the start and the end of the step
	std::vector<V3> n;
	std::vector<double> gap;          // how far off it cloth is held, by corner
};

struct Sheet
{
	std::vector<V3> x, was;
	std::vector<double> free;         // 0: held
	std::vector<std::array<int, 3>> tri;
	struct Link { int a, b; double rest, soft; };
	std::vector<Link> links;
	std::vector<V3> shape;            // where it was cut (the body's rest)
	std::vector<double> u, v, part;   // metres of cloth; part: 0 body, 1 his left sleeve, 2 the right
	std::vector<double> edge;         // 1 at an opening's rim
	double off = 0.004, weight = 1;
	std::vector<int> peg;             // the held corner each hangs from, and how much cloth lies between
	std::vector<double> rope;

	// Call once it is known which corners are held.
	void ropes();

	// One step of `dt` with the surfaces under it moving from now to next.
	void fall(double dt, int parts, const std::vector<Under*>& on, const V3& wind = {});
};

// The body's own surface as something to lie on. (`skip`: bones cloth may pass through, a head's.)
Under underOf(const Mesh& m, const std::function<bool(int)>& keep);
void movedTo(Under& u, const Mesh& m, const Pose& p, const std::vector<int>& which);

// Whose bones move each of these points of a garment (part: 0 the trunk's, 1 his left arm's, 2 the right's).
std::vector<Hold> holdsBy(const std::vector<V3>& at, const std::vector<double>& part, const Body& b, const Skeleton& s);
// The body as cloth feels it: smooth and closed, without the pockets and hems of what he already wears.
Mesh mannequin(const Body& b, const Skeleton& s);

Sheet cut(const Cut& c, const Body& b, const Skeleton& s);

// Between two poses, joint by joint.
Pose between(const Skeleton& s, const Pose& a, const Pose& b, double t);

// Cloth on a moving man, from his rest pose on.
struct Fall
{
	const Skeleton& s;
	const Mesh& body;
	Sheet& sheet;
	const std::vector<Hold>& holds;   // who moves the held corners
	Pose now;
	Under under;
	std::vector<Under> more;          // what else it lies on: a seat, the robe beneath
	V3 wind;

	Fall(const Skeleton& skeleton, const Mesh& man, Sheet& cloth, const std::vector<Hold>& byBody);
	void to(const Pose& p, int parts = 10);                          // a thirtieth of a second
	void glide(const Pose& p, int frames, int still, int parts = 10);
};
