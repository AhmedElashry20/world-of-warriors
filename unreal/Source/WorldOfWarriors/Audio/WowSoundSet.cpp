#include "Audio/WowSoundSet.h"

#include "Sound/SoundBase.h"

USoundBase* UWowSoundSet::Find(const FName& Key) const
{
	const USoundBase** S = Sounds.Find(Key);
	return S ? S->Get() : nullptr;
}
