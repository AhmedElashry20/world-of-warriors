// The pictures: the photographs made ready for other colours of skin, hair and cloth, and the weaves.
#pragma once

#include "wardrobe.h"

// Where a beard grows (red) and hair (green), and what is a shoe (blue), by the corner.
void marked(Mesh& m, const Skeleton& s, bool head, bool female);
// Everything the material needs, into `folder`.
void paint(Model& men, Model& women, const std::string& folder);
