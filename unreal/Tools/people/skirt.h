// The skirt's bones: found from cloth that has really fallen and swung, so that the game moves a robe
// with a few bones and it still swings as cloth does.
#pragma once

#include "sew.h"

// How a robe's cloth is shared between the body and the skirt's bones, from where it was cut.
std::vector<Hold> holdsWithSkirt(const Sheet& sheet, const std::vector<Hold>& byBody, const Skeleton& s);
// The sheet as it lies in `base`, undone to the bones' rest: a mesh the bones move.
// `m`, posed in `base`, back to the bones' rest.
void undo(Mesh& m, const Pose& base);
Mesh meshOf(const Sheet& sheet, const std::vector<Hold>& holds, const Pose& base, double colour);
// The skirt's bones in the pose of the frame, from how the cloth went from `lay` (in `base`) to where it is.
void skirtFrom(const Skeleton& s, const std::vector<Hold>& holds, const std::vector<V3>& lay, const Pose& base, const std::vector<V3>& now, Pose& p);
// The clip with its skirt: `sheet` falls and swings on the man through it.
void swing(Clip& clip, const Skeleton& s, const Mesh& man, Sheet sheet, const std::vector<Hold>& byBody, const std::vector<Hold>& holds, const std::vector<V3>& lay, const Pose& base,
	const std::function<void(Fall&, int)>& also = {});
