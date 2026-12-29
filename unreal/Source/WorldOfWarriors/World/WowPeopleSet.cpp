#include "World/WowPeopleSet.h"

int32 UWowPeopleSet::ClipOf(FName Name, bool bFemale) const
{
	return Clips.IndexOfByPredicate([&](const FWowPeopleClip& C) { return C.Name == Name && C.bFemale == bFemale; });
}
