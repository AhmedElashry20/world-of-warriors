// How far each region is: a few small words to its echo (backend/ops/echo.py) and the time until each
// comes back. Nothing about the player is in them.
#pragma once

#include "CoreMinimal.h"
#include "Online/WowWay.h"

class FSocket;
class FInternetAddr;

class FWowPinger
{
public:
	~FWowPinger();
	void Ask(const TArray<FWowRegion>& Places);
	// Sends what is due and takes what came; true when a region's ping changed.
	bool Listen(TArray<FWowRegion>& Places);

private:
	struct FPlace
	{
		FString Id;
		TSharedPtr<FInternetAddr> Where;
		TArray<double> Sent;    // when each was sent; 0: come back
		TArray<double> Trips;   // milliseconds
	};
	TArray<TSharedPtr<FPlace>> Asked;
	FSocket* Socket = nullptr;
	uint32 Token = 0;
	double NextAt = 0.0;
	static constexpr int32 Times = 6;
};
