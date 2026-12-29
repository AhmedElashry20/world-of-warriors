// Every piece the people wear or carry, each by its name, made on the person it is cut for.
#pragma once

#include "skirt.h"

#include <map>
#include <memory>

// One sex: its bones, the pose clothes are draped in, and the bodies to cut on.
struct Model
{
	bool female = false;
	std::string folder;
	Skeleton bones;
	Pose rest, stand;                 // stand: at ease, arms down
	std::map<std::string, std::unique_ptr<Body>> bodies;
	std::map<std::string, std::unique_ptr<Mesh>> men;

	Model(const std::string& avatars, bool isFemale);
	const Body& body(const std::string& name);
	const Mesh& man(const std::string& name);          // its mannequin
};

struct Robe
{
	Sheet sheet;                      // as it lies on him standing
	Sheet raw;                        // as it was cut
	std::vector<Hold> byBody, holds;
	Mesh mesh;                        // the sheet alone, at rest
};

// `over`: what is worn beneath it.
Robe drape(Model& m, const std::string& on, const Cut& c, const std::vector<const Mesh*>& over = {}, int still = 45);
// A band standing round the neck's rim (tall and thick in metres), open in front by `gap`.
Mesh collar(const Robe& r, const Model& m, double tall, double thick, double gap, double colour);

// Writes how far each corner is from the garment's open edges (not its hem) and from its front's middle.
void rims(const Robe& r, const Cut& c, Mesh& m);

// Everything worn or carried, by name; `make` cuts it (seconds each, so they are shared between cores).
struct Piece
{
	std::string name;
	bool female;
	std::string avatar;          // whose photographs it is drawn with ("" cloth alone)
	std::function<Mesh(Model&)> make;
};
std::vector<Piece> wardrobe();
// The robe each clip's skirt is swung with.
Robe plain(Model& m, double cell);
