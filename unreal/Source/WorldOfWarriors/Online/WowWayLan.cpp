// Friends and rooms on the same network, with no internet and no server between them: every device says
// once a second what the others should know (Wow::Online: Party, Room, Friend, Call), and hosts its own
// room.
#include "Engine/World.h"
#include "GameFramework/GameStateBase.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/CommandLine.h"
#include "Misc/PackageName.h"
#include "Misc/Parse.h"
#include "Online/WowLanAir.h"
#include "Online/WowOnline.h"
#include "Online/WowTogether.h"
#include "Online/WowWays.h"
#include "WorldOfWarriors.h"

#include <algorithm>

using namespace Wow::Online;

namespace
{

std::string Utf8(const FString& S) { return std::string(TCHAR_TO_UTF8(*S)); }
FString Wide(const std::string& S) { return UTF8_TO_TCHAR(S.c_str()); }
uint64 NewRandom()
{
	const FGuid G = FGuid::NewGuid();
	return Wow::Math::Mix((static_cast<uint64>(G.A) << 32 | G.D) ^ (static_cast<uint64>(G.C) << 13));
}

constexpr double LookFor = 2.6;  // a quick match: rooms are heard once a second

class FWowWayLan final : public FWowWay
{
public:
	explicit FWowWayLan(UWowOnline& In) : FWowWay(In)
	{
		RoomId = Utf8(FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower().Left(16));
		Air.Open();
	}

	virtual EWowWay Kind() const override { return EWowWay::Lan; }
	virtual bool IsOn() const override { return Air.IsOpen(); }

	virtual void Tick(double Now) override
	{
		if (!Air.IsOpen())
		{
			return;
		}
		Air.Hear([this, Now](const std::string& Word, const FString& From) { Take(Word, From, Now); });
		Mine.Me(Utf8(Online.Name()), Online.Hand());
		bool bNew = Mine.Step(Now);
		bNew |= Heard.Forget(Now);
		for (const std::string& W : Mine.Say(Now))
		{
			Air.Say(W);
		}
		if (Now - Said >= WordEvery)
		{
			Said = Now;
			SayRoom();
			const bool bServer = IsRunningDedicatedServer();
			if (!bServer && (!Online.IsPlaying() || Mine.Now() == Party::State::In))
			{
				Friend F;
				F.Id = Utf8(Online.Device());
				F.Name = Utf8(Online.Name());
				F.Kind = Online.Hand();
				F.bBusy = Online.IsPlaying() || Mine.Mates().size() > 1;
				Air.Say(NearWord(F));
			}
			for (auto It = Calls.CreateIterator(); It; ++It)
			{
				if (--It.Value() < 0 || Mine.Now() != Party::State::In)
				{
					It.RemoveCurrent();
					continue;
				}
				Air.Say(CallWord({Utf8(It.Key()), Mine.Code(), Utf8(Online.Device()), Utf8(Online.Name())}));
			}
		}
		if (bNew || bDirty)
		{
			bDirty = false;
			Read();
		}
		std::string To;
		if (Mine.TakeGo(To))
		{
			if (To.empty())
			{
				if (Online.IsPlaying())
				{
					Online.LeaveMatch();
				}
			}
			else
			{
				// (A private room the leader opened: whoever is in the squad knows it by the squad's code.)
				Online.GoTo(Wide(To), Mine.IsLeader() ? FString() : TEXT("?code=") + Wide(Mine.Code()));
			}
		}
		if (bQuick && Now - QuickAt > 0.3)
		{
			Look(Now);
		}
	}

	virtual void Close() override
	{
		if (Air.IsOpen())
		{
			Air.Say(Mine.Leave());
			Air.Close();
		}
	}

	// ---- The squad ----
	virtual void MakeSquad() override
	{
		Mine.Make(NewCode(NewRandom()), Self(), Utf8(UWowOnline::Version()), FPlatformTime::Seconds());
		bDirty = true;
		Read();
	}
	virtual void JoinSquad(const FString& Code) override
	{
		Mine.Join(Utf8(Code), Self(), Utf8(UWowOnline::Version()), FPlatformTime::Seconds());
		Read();
	}
	virtual void LeaveSquad() override
	{
		// (Said three times: a word may be lost, and nobody asks for it again.)
		const std::string Bye = Mine.Leave();
		for (int32 I = 0; I < 3; ++I)
		{
			Air.Say(Bye);
		}
		Calls.Reset();
		Read();
	}
	virtual bool CanKick() const override { return true; }
	virtual void KickMate(const FString& Id) override
	{
		Mine.Kick(Utf8(Id));
		Read();
	}
	virtual const FWowSquad& Squad() const override { return View; }
	virtual void SquadGoes(const FString& Address) override { Mine.Go(Utf8(Address)); }
	void Call(const FString& Id) { Calls.Add(Id, 5); }

	// ---- Rooms ----
	virtual void AddRooms(TArray<FWowRoom>& Out) const override
	{
		for (const Room& R : Heard.All())
		{
			if (R.Id == RoomId)
			{
				continue;
			}
			FWowRoom V;
			V.Way = EWowWay::Lan;
			V.Id = Wide(R.Id);
			V.Name = Wide(R.Name);
			V.Mode = Wide(R.Mode);
			V.City = Wide(R.City);
			V.PoolKey = Wide(R.PoolKey);
			V.Players = R.Players;
			V.Size = R.Size;
			V.bPrivate = !R.Lock.empty();
			V.bOtherVersion = Wide(R.Version) != UWowOnline::Version();
			V.Address = FString::Printf(TEXT("%s:%d"), *Wide(R.From), R.Port);
			Out.Add(V);
		}
	}
	virtual void OpenRoom(const FWowWish& Wish) override
	{
		bQuick = false;
		// A squad's private room has the squad's own code: one code to read out, not two.
		const bool bSquad = Mine.Now() == Party::State::In;
		Online.Host(Wish, !Wish.bPrivate ? FString() : (bSquad ? Wide(Mine.Code()) : Wide(NewCode(NewRandom()))));
	}
	virtual bool JoinByCode(const FString& Code) override
	{
		const Room* R = Heard.ByCode(Utf8(Code));
		if (!R)
		{
			return false;
		}
		Online.GoTo(FString::Printf(TEXT("%s:%d"), *Wide(R->From), R->Port), TEXT("?code=") + Code);
		return true;
	}
	virtual void JoinRoom(const FWowRoom& R) override { Online.GoTo(R.Address); }
	virtual void Quick(const FWowWish& Wish) override
	{
		QuickWish = Wish;
		bQuick = true;
		QuickFrom = QuickAt = FPlatformTime::Seconds();
	}
	virtual void StopLooking() override { bQuick = false; }

private:
	Mate Self() const { return {Utf8(Online.Device()), Utf8(Online.Name()), Online.Hand(), 0.0}; }

	void Take(const std::string& Word, const FString& From, double Now)
	{
		if (Mine.Hear(Word, Utf8(From), Now))
		{
			bDirty = true;
			return;
		}
		Room R;
		Friend F;
		Wow::Online::Call C;
		if (ReadRoom(Word, R))
		{
			R.From = Utf8(From);
			if (R.Id != RoomId && Heard.Hear(R, Now))
			{
				Online.Changed();
			}
		}
		else if (ReadNear(Word, F))
		{
			F.From = Utf8(From);
			if (F.Id != Utf8(Online.Device()) && Online.FriendsForWay().Hear(F, Now))
			{
				Online.Changed();
			}
		}
		else if (ReadCall(Word, C) && C.To == Utf8(Online.Device()))
		{
			Online.Called(C);
		}
	}

	// The squad as the screens show it.
	void Read()
	{
		const bool bAsked = View.bAsking;
		View = FWowSquad();
		View.bIn = Mine.Now() == Party::State::In;
		View.bAsking = Mine.Now() == Party::State::Asking;
		View.Code = Wide(Mine.Code());
		for (std::size_t I = 0; I < Mine.Mates().size(); ++I)
		{
			const Mate& M = Mine.Mates()[I];
			View.Mates.Add({Wide(M.Id), Wide(M.Name), M.Kind, I == 0, M.Id == Utf8(Online.Device())});
		}
		if (Mine.Now() == Party::State::None && Mine.Problem() != Party::Trouble::None)
		{
			static const TCHAR* Keys[] = {TEXT(""), TEXT("online.err_squad"), TEXT("online.err_squad_full"), TEXT("online.err_version"), TEXT("online.err_squad_kicked")};
			const FString Key = Keys[static_cast<int32>(Mine.Problem())];
			Mine = Party();
			View = FWowSquad();
			if (bAsked)
			{
				Online.CodeFailed(Key);
			}
			else
			{
				Online.SetTrouble(Key);
			}
		}
		Online.Changed();
	}

	void SayRoom()
	{
		const UWorld* World = Online.GetTickableGameObjectWorld();
		const FString Where = Online.HostedAddress();
		const UWowTogether* T = Where.IsEmpty() ? nullptr : UWowTogether::Get(World);
		if (!T)
		{
			return;
		}
		Room R;
		R.Id = RoomId;
		R.Name = Utf8(Online.Name());
		const FString Mode = World->URL.GetOption(TEXT("game="), TEXT("tdm"));
		R.Mode = Utf8(Mode);
		R.City = Utf8(FPackageName::GetShortName(World->GetOutermost()->GetName()));
		R.Version = Utf8(UWowOnline::Version());
		R.PoolKey = T->Pool.Key();
		R.Lock = T->Code().IsEmpty() ? std::string() : CodeLock(Utf8(T->Code()), R.Id);
		R.Players = T->People();
		R.Size = T->Size();
		R.Port = FCString::Atoi(*Where.Mid(1));
		Air.Say(RoomWord(R));
	}

	// A quick match: the fullest room of the kind, else one of our own with bots until others come.
	void Look(double Now)
	{
		QuickAt = Now;
		Want W;
		W.Mode = Utf8(QuickWish.Mode);
		W.City = Utf8(QuickWish.City);
		W.Version = Utf8(UWowOnline::Version());
		W.Kind = Online.Hand();
		// (A squad with different ones plays among those of its most exact.)
		for (const Mate& M : Mine.Mates())
		{
			W.Kind = std::max(W.Kind, M.Kind);
		}
		W.bMixed = QuickWish.bMixed || Online.IsMixed();
		W.Seats = Online.SquadSize();
		std::vector<Room> Others;
		for (const Room& R : Heard.All())
		{
			if (R.Id != RoomId)
			{
				Others.push_back(R);
			}
		}
		if (const Room* R = RoomFor(Others, W))
		{
			bQuick = false;
			Online.GoTo(FString::Printf(TEXT("%s:%d"), *Wide(R->From), R->Port));
			return;
		}
		if (Now - QuickFrom > LookFor)
		{
			bQuick = false;
			FWowWish Own = QuickWish;
			Own.bPrivate = false;
			Own.bBots = true;
			Online.Host(Own, FString());
		}
	}

	FWowLanAir Air;
	Party Mine;
	FWowSquad View;
	RoomList Heard;
	TMap<FString, int32> Calls;  // whom, how many times more
	std::string RoomId;
	double Said = 0.0;
	bool bDirty = false;
	bool bQuick = false;
	double QuickFrom = 0.0;
	double QuickAt = 0.0;
	FWowWish QuickWish;
};

}

TUniquePtr<FWowWay> WowWays::Lan(UWowOnline& Online) { return MakeUnique<FWowWayLan>(Online); }

void WowWays::Call(FWowWay& Lan, const FString& Id)
{
	if (Lan.Kind() == EWowWay::Lan)
	{
		static_cast<FWowWayLan&>(Lan).Call(Id);
	}
}
