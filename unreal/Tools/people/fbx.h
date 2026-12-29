// Reads what the tailor needs of a binary FBX: the Rocketbox people (a skinned mesh in its materials'
// parts) and their motion (each bone's place, frame by frame).
#pragma once

#include "maths.h"

#include <map>
#include <string>

struct Bone
{
	std::string name;
	int parent = -1;
	M34 rest;   // in the world, as the mesh was bound to it
};

struct Corner
{
	int point = 0;
	V3 normal;
	double u = 0, v = 0;
};

struct Figure
{
	std::vector<Bone> bones;
	std::vector<V3> points;                                      // in the world, at rest
	std::vector<std::vector<std::pair<int, double>>> weights;    // by point: (bone, share)
	std::vector<std::string> parts;                              // the materials' names
	std::vector<std::vector<std::array<Corner, 3>>> faces;       // by part
};

struct Motion
{
	std::vector<std::string> names;
	std::vector<int> parents;
	double seconds = 0;
	int frames = 0;
	std::vector<std::vector<M34>> world;    // by frame, by bone
};

bool readFigure(const std::string& path, Figure& out);
bool readMotion(const std::string& path, Motion& out);
void dumpFbx(const std::string& path, int deep);
