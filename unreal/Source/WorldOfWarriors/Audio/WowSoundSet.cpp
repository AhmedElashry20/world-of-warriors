#include "Audio/WowSoundSet.h"

#include "Sound/SoundBase.h"

USoundBase* UWowSoundSet::Find(const FName& Key) const
{
	USoundBase* const* S = Sounds.Find(Key);
	return S ? *S : nullptr;
}
