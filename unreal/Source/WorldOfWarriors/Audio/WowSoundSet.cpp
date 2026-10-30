#include "Audio/WowSoundSet.h"

#include "Sound/SoundBase.h"

USoundBase* UWowSoundSet::Find(const FName& Key) const
{
	const TObjectPtr<USoundBase>* S = Sounds.Find(Key);
	return S ? S->Get() : nullptr;
}
