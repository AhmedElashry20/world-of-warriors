// What the tailor passes round: a skinned mesh in the scene's metres, a posed body, a picture.
#pragma once

#include "fbx.h"

#include <functional>
#include <string>
#include <thread>

struct Hold
{
	int bone[4] = {0, 0, 0, 0};
	double share[4] = {1, 0, 0, 0};
};
Hold held(std::vector<std::pair<int, double>> all);    // the four strongest, summing to one

// What a face is drawn with.
enum Slot
{
	HEAD,       // the photographed head
	BODY,       // the photographed body: hands, shoes, everyday clothes
	HAIR,       // cards with holes: lashes, brows, hair
	CLOTH,      // everything the tailor sews: colour and weave by the vertex
	THING,      // what is carried: its colour by the vertex, its roughness in the fourth
	STRAND,     // locks of hair and beard: n the way they lie; r how full a beard shows them, g their tint, b root to tip, a their turn to go
	SLOTS
};

struct Mesh
{
	std::vector<V3> p, n;
	std::vector<double> u, v;          // the picture's (HEAD, BODY, HAIR), or metres of cloth
	std::vector<double> u1, v1;        // CLOTH: the place on the garment's drawing (0..1), or -1
	std::vector<std::array<double, 4>> c;    // r: which of the person's colours (0..1), g: shade, b: weave, a: trim
	std::vector<Hold> hold;
	std::vector<std::array<int, 3>> tri;
	std::vector<uint8_t> slot;         // by triangle

	int add(const V3& at, const V3& normal, double uu, double vv, const Hold& h, std::array<double, 4> colour = {0, 1, 0, 0}, double uu1 = -1, double vv1 = -1)
	{
		p.push_back(at);
		n.push_back(normal);
		u.push_back(uu);
		v.push_back(vv);
		u1.push_back(uu1);
		v1.push_back(vv1);
		c.push_back(colour);
		hold.push_back(h);
		return static_cast<int>(p.size()) - 1;
	}
	void face(int a, int b, int d, uint8_t s)
	{
		tri.push_back({a, b, d});
		slot.push_back(s);
	}
	void append(const Mesh& o);
	void normals(uint8_t only = 255);      // from the faces (of one slot), corners at one place together
};

// How every bone moves what hangs on it, in one pose: posed = by[bone] * rest.
using Pose = std::vector<M34>;
void pose(const Mesh& m, const Pose& by, std::vector<V3>& p, std::vector<V3>& n);

struct Picture
{
	int w = 0, h = 0;
	std::vector<uint8_t> px;     // r g b a
	Picture() = default;
	Picture(int ww, int hh, std::array<uint8_t, 4> fill = {0, 0, 0, 255}) : w(ww), h(hh), px(static_cast<size_t>(ww) * static_cast<size_t>(hh) * 4)
	{
		for (size_t i = 0; i < px.size(); i += 4)
		{
			std::copy(fill.begin(), fill.end(), px.begin() + static_cast<long>(i));
		}
	}
	uint8_t* at(int x, int y) { return &px[(static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)) * 4]; }
	const uint8_t* at(int x, int y) const { return &px[(static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)) * 4]; }
	// (Between the pixels, 0..1, going round at the edges.)
	std::array<double, 4> see(double u, double v) const;
};
bool readPicture(const std::string& path, Picture& out);      // any the Mac's own sips reads
bool writePng(const std::string& path, const Picture& p);

// `count` pieces of work over the machine's cores.
void share(int count, const std::function<void(int)>& work);
