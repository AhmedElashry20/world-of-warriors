// The local network's air: small words said to every device on it and heard from them (UDP broadcast on
// one port, Wow::Online::WordPort). What the words mean is Rules/WowOnlineRules.h's. Several games on one
// computer hear each other too.
//   -WowLan=loop: only this computer's own games (each on a port of its own from WordPort on): for
//   trials where broadcasting is not allowed.
#pragma once

#include "CoreMinimal.h"

#include <string>

class FSocket;
class FInternetAddr;

class FWowLanAir
{
public:
	~FWowLanAir() { Close(); }
	bool Open();
	void Close();
	bool IsOpen() const { return Socket != nullptr; }
	// The system would not let the last word out (no network, or the player has not allowed this game to
	// use the local one).
	bool IsMuffled() const { return bMuffled; }
	void Say(const std::string& Word);
	// The words that came since the last call, and from which address.
	void Hear(TFunctionRef<void(const std::string& /*Word*/, const FString& /*From*/)> Each);

private:
	void FindRoads();
	FSocket* Socket = nullptr;
	TArray<TSharedRef<FInternetAddr>> Roads;
	double RoadsAt = 0.0;
	bool bLoop = false;
	bool bMuffled = false;
	TArray<uint8> Buffer;
};
