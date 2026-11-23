#include "WowSpeech.h"

#include <algorithm>

namespace Wow::Speech
{

std::string StartingLanguage(const std::string* Saved, bool bChosen, const std::vector<std::string>& Languages)
{
	if (bChosen && Saved != nullptr && std::find(Languages.begin(), Languages.end(), *Saved) != Languages.end())
	{
		return *Saved;
	}
	return "ar";
}

std::string SoldierVoice(std::int64_t Id, const std::vector<std::string>& Soldiers)
{
	if (Soldiers.empty())
	{
		return "";
	}
	const std::int64_t N = static_cast<std::int64_t>(Soldiers.size());
	const std::int64_t I = ((Id % N) + N) % N;
	return Soldiers[static_cast<std::size_t>(I)];
}

bool ShoutGap::Allow(std::int64_t Id, std::int64_t NowMs)
{
	const auto It = Last.find(Id);
	if (It != Last.end() && NowMs - It->second < ShoutGapMs)
	{
		return false;
	}
	Last[Id] = NowMs;
	return true;
}

} // namespace Wow::Speech
