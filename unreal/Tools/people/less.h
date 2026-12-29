// The same mesh with fewer triangles, for further away. No corner is moved or mixed (a corner's bones are
// numbers that must not be averaged): edges are closed onto one of their ends, the least missed first.
#pragma once

#include "mesh.h"

Mesh fewer(const Mesh& m, size_t triangles);
