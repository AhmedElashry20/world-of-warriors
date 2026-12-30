#include "Online/WowPinger.h"

#include "AddressInfoTypes.h"
#include "IPAddress.h"
#include "SocketSubsystem.h"
#include "Sockets.h"
#include "Async/Async.h"

namespace
{
constexpr uint32 Mark = 0x574F5750;  // "WOWP"
struct FPingWord
{
	uint32 Mark = 0;
	uint32 Token = 0;
	uint16 Place = 0;
	uint16 Number = 0;
	uint32 Rest = 0;
};
static_assert(sizeof(FPingWord) == 16, "as it travels");
}

FWowPinger::~FWowPinger()
{
	if (Socket)
	{
		Socket->Close();
		ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM)->DestroySocket(Socket);
	}
}

void FWowPinger::Ask(const TArray<FWowRegion>& Places)
{
	ISocketSubsystem* Sockets = ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM);
	if (!Socket && Sockets)
	{
		Socket = Sockets->CreateSocket(NAME_DGram, TEXT("WowPing"), FNetworkProtocolTypes::IPv4);
		if (Socket)
		{
			Socket->SetNonBlocking(true);
		}
	}
	Asked.Reset();
	Token = FGuid::NewGuid().A;
	NextAt = 0.0;
	for (const FWowRegion& R : Places)
	{
		TSharedPtr<FPlace> P = MakeShared<FPlace>();
		P->Id = R.Id;
		Asked.Add(P);
		// (A name is looked up beside the game, never in it.)
		TWeakPtr<FPlace> Weak = P;
		const int32 Port = R.Port;
		Sockets->GetAddressInfoAsync([Weak, Port](FAddressInfoResult Found) {
			AsyncTask(ENamedThreads::GameThread, [Weak, Port, Found]() {
				const TSharedPtr<FPlace> Place = Weak.Pin();
				if (Place && Found.Results.Num() > 0)
				{
					Place->Where = Found.Results[0].Address->Clone();
					Place->Where->SetPort(Port);
				}
			});
		}, *R.Host, nullptr, EAddressInfoFlags::Default, FNetworkProtocolTypes::IPv4, ESocketType::SOCKTYPE_Datagram);
	}
}

bool FWowPinger::Listen(TArray<FWowRegion>& Places)
{
	if (!Socket || Asked.IsEmpty())
	{
		return false;
	}
	const double Now = FPlatformTime::Seconds();
	int32 Sent = 0;
	if (Now >= NextAt)
	{
		bool bMore = false;
		for (int32 I = 0; I < Asked.Num(); ++I)
		{
			FPlace& P = *Asked[I];
			if (!P.Where || P.Sent.Num() >= Times)
			{
				bMore |= !P.Where;
				continue;
			}
			FPingWord W;
			W.Mark = Mark;
			W.Token = Token;
			W.Place = static_cast<uint16>(I);
			W.Number = static_cast<uint16>(P.Sent.Num());
			P.Sent.Add(FPlatformTime::Seconds());
			Socket->SendTo(reinterpret_cast<const uint8*>(&W), sizeof(W), Sent, *P.Where);
			bMore |= P.Sent.Num() < Times;
		}
		NextAt = Now + 0.15;
		if (!bMore)
		{
			// Measured again after a while: a phone moves from the house's network to the street's.
			for (const TSharedPtr<FPlace>& P : Asked)
			{
				if (P->Sent.Num() >= Times && Now - P->Sent.Last() > 60.0)
				{
					P->Sent.Reset();
					P->Trips.Reset();
				}
			}
		}
	}
	bool bNew = false;
	FPingWord W;
	int32 Got = 0;
	const TSharedRef<FInternetAddr> From = ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM)->CreateInternetAddr();
	while (Socket->RecvFrom(reinterpret_cast<uint8*>(&W), sizeof(W), Got, *From) && Got > 0)
	{
		if (Got != sizeof(W) || W.Mark != Mark || W.Token != Token || !Asked.IsValidIndex(W.Place))
		{
			continue;
		}
		FPlace& P = *Asked[W.Place];
		if (!P.Sent.IsValidIndex(W.Number) || P.Sent[W.Number] <= 0.0 || !P.Where || *P.Where != *From)
		{
			continue;
		}
		P.Trips.Add((FPlatformTime::Seconds() - P.Sent[W.Number]) * 1000.0);
		P.Sent[W.Number] = 0.0;
		P.Trips.Sort();
		if (FWowRegion* R = Places.FindByPredicate([&P](const FWowRegion& X) { return X.Id == P.Id; }))
		{
			const int32 Ms = FMath::RoundToInt32(P.Trips[P.Trips.Num() / 2]);
			bNew |= R->PingMs != Ms;
			R->PingMs = Ms;
		}
	}
	return bNew;
}
