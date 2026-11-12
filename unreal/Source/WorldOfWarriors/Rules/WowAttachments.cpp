#include "WowAttachments.h"

#include <cmath>

namespace Wow::Attachments
{

int Magazine(int Base, int Mods)
{
	return Base + ((Mods & Extended) ? static_cast<int>(std::ceil(Base * ExtendedShare)) : 0);
}

double KickUp(int Mods)
{
	return ((Mods & Compensator) ? CompensatorKick : 1.0) * ((Mods & Grip) ? GripKick : 1.0);
}

double KickSide(int Mods)
{
	return (Mods & Compensator) ? CompensatorKick : 1.0;
}

double HeardShare(int Mods)
{
	return (Mods & Suppressor) ? SuppressedReach : 1.0;
}

int Fit(int Mods, int Bit)
{
	if (Bit & Muzzle)
	{
		Mods &= ~Muzzle;
	}
	return Mods | Bit;
}

const char* Id(int Bit)
{
	switch (Bit)
	{
	case Suppressor:
		return "suppressor";
	case Compensator:
		return "compensator";
	case Extended:
		return "extended_mag";
	case Grip:
		return "vertical_grip";
	default:
		return "";
	}
}

} // namespace Wow::Attachments
