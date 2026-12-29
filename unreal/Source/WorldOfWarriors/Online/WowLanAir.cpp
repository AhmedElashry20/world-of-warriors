#include "Online/WowLanAir.h"

#include "Common/UdpSocketBuilder.h"
#include "Interfaces/IPv4/IPv4Address.h"
#include "Interfaces/IPv4/IPv4Endpoint.h"
#include "IPAddress.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Rules/WowOnline.h"
#include "SocketSubsystem.h"
#include "Sockets.h"
#include "WorldOfWarriors.h"

namespace
{
constexpr int32 LoopPorts = 8;
constexpr int32 HeardAtOnce = 64;  // in a frame: a flood waits (and is dropped by the system)
}

bool FWowLanAir::Open()
{
	Close();
	FString Kind;
	FParse::Value(FCommandLine::Get(), TEXT("WowLan="), Kind);
	bLoop = Kind == TEXT("loop");
	for (int32 I = 0; I < (bLoop ? LoopPorts : 1) && !Socket; ++I)
	{
		FUdpSocketBuilder B(TEXT("WowLan"));
		B.AsNonBlocking().WithReceiveBufferSize(256 * 1024).BoundToPort(Wow::Online::WordPort + I);
		if (bLoop)
		{
			B.BoundToAddress(FIPv4Address(127, 0, 0, 1));
		}
		else
		{
			B.AsReusable().WithBroadcast();
		}
		Socket = B.Build();
	}
	Buffer.SetNumUninitialized(static_cast<int32>(Wow::Online::WordMost) + 1);
	if (!Socket)
	{
		UE_LOG(LogWow, Warning, TEXT("Online: the local network's port %d could not be opened"), Wow::Online::WordPort);
		return false;
	}
	RoadsAt = 0.0;
	FindRoads();
	return true;
}

void FWowLanAir::Close()
{
	if (Socket)
	{
		Socket->Close();
		ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM)->DestroySocket(Socket);
		Socket = nullptr;
	}
}

// Where a word goes: everybody on the network this device is on (looked up again now and then: a phone
// changes networks), by the general address and by each network's own.
void FWowLanAir::FindRoads()
{
	const double Now = FPlatformTime::Seconds();
	if (RoadsAt > 0.0 && Now - RoadsAt < 10.0)
	{
		return;
	}
	RoadsAt = Now;
	Roads.Reset();
	const auto Add = [this](const FIPv4Address& A, int32 Port) {
		const TSharedRef<FInternetAddr> To = FIPv4Endpoint(A, static_cast<uint16>(Port)).ToInternetAddr();
		if (!Roads.ContainsByPredicate([&To](const TSharedRef<FInternetAddr>& R) { return *R == *To; }))
		{
			Roads.Add(To);
		}
	};
	if (bLoop)
	{
		for (int32 I = 0; I < LoopPorts; ++I)
		{
			Add(FIPv4Address(127, 0, 0, 1), Wow::Online::WordPort + I);
		}
		return;
	}
	Add(FIPv4Address(255, 255, 255, 255), Wow::Online::WordPort);
	TArray<TSharedPtr<FInternetAddr>> Mine;
	if (ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM)->GetLocalAdapterAddresses(Mine))
	{
		for (const TSharedPtr<FInternetAddr>& A : Mine)
		{
			FIPv4Address V;
			if (A && FIPv4Address::Parse(A->ToString(false), V) && !V.IsLoopbackAddress() && !V.IsLinkLocalAddress())
			{
				Add(FIPv4Address(V.A, V.B, V.C, 255), Wow::Online::WordPort);  // (a house's network is a /24)
			}
		}
	}
}

void FWowLanAir::Say(const std::string& Word)
{
	if (!Socket || Word.empty() || Word.size() > Wow::Online::WordMost)
	{
		return;
	}
	FindRoads();
	bool bOut = false;
	for (const TSharedRef<FInternetAddr>& To : Roads)
	{
		int32 Sent = 0;
		bOut |= Socket->SendTo(reinterpret_cast<const uint8*>(Word.data()), static_cast<int32>(Word.size()), Sent, *To) && Sent == static_cast<int32>(Word.size());
	}
	if (bMuffled == bOut)
	{
		bMuffled = !bOut;
		UE_LOG(LogWow, Log, TEXT("Online: the local network %s"), bOut ? TEXT("is open") : TEXT("cannot be reached"));
	}
}

void FWowLanAir::Hear(TFunctionRef<void(const std::string&, const FString&)> Each)
{
	if (!Socket)
	{
		return;
	}
	const TSharedRef<FInternetAddr> From = ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM)->CreateInternetAddr();
	int32 Got = 0;
	for (int32 I = 0; I < HeardAtOnce && Socket->RecvFrom(Buffer.GetData(), Buffer.Num(), Got, *From); ++I)
	{
		if (Got > 0 && Got <= static_cast<int32>(Wow::Online::WordMost))
		{
			Each(std::string(reinterpret_cast<const char*>(Buffer.GetData()), static_cast<std::size_t>(Got)), From->ToString(false));
		}
	}
}
