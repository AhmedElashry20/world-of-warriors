// Friends, rooms and matches through the game's own service (backend/README.md, "Finding a match"), the
// way that reaches everybody everywhere: squads and rooms by code, a match among the nearest servers,
// and a ticket for the one found. It asks through the device's account (Online/WowAccountSubsystem.h);
// a build without it has no such way.
#include "Online/WowOnline.h"
#include "Online/WowWays.h"
#include "WorldOfWarriors.h"

#if __has_include("Online/WowAccountSubsystem.h")

#include "Dom/JsonObject.h"
#include "Engine/GameInstance.h"
#include "Online/WowAccountSubsystem.h"

using namespace Wow::Online;

namespace
{

constexpr double SquadEvery = 2.0;    // while in the menus: who came, whether the leader looks for a match
constexpr double SquadSlow = 20.0;    // while playing: only so that the squad is not forgotten
constexpr double PlacesEvery = 30.0;  // the list of regions, asked again until it is there

class FWowWayService final : public FWowWay
{
public:
	explicit FWowWayService(UWowOnline& In) : FWowWay(In) {}

	virtual EWowWay Kind() const override { return EWowWay::Service; }
	virtual bool IsOn() const override
	{
		const UWowAccountSubsystem* A = Account();
		return A && A->IsOn();
	}

	virtual void Tick(double Now) override
	{
		if (!IsOn())
		{
			return;
		}
		const FWowAccount& Mine = Account()->Account();
		if (Mine.Soldiers.Num() && Mine.Soldiers[0].Name != Online.Name())
		{
			// The soldier's name is the account's: the servers show that one.
			Online.SetName(Mine.Soldiers[0].Name);
		}
		if (!bPlaces && Now > PlacesAt && !Online.IsPlaying())
		{
			PlacesAt = Now + PlacesEvery;
			AskPlaces();
		}
		if (!Search.IsEmpty() && Now > SearchAt)
		{
			SearchAt = Now + 10.0;  // (its answer says when to ask next)
			AskSearch();
		}
		if (View.bIn && Now > SquadAt)
		{
			SquadAt = Now + (Online.IsPlaying() ? SquadSlow : SquadEvery);
			AskSquad();
		}
	}

	virtual void Close() override
	{
		if (IsOn())
		{
			StopLooking();
		}
	}

	// ---- The squad ----
	virtual void MakeSquad() override
	{
		View = FWowSquad();
		View.bAsking = true;
		Ask(TEXT("POST"), TEXT("/match/squads"), Me(), [this](int32 Code, const FJsonObject* A, const FString& Error) {
			View.bAsking = false;
			if (!A || !Error.IsEmpty())
			{
				Online.CodeFailed(Error);
				return;
			}
			ReadSquad(*A);
		});
	}
	virtual void JoinSquad(const FString& Said) override
	{
		View = FWowSquad();
		View.bAsking = true;
		Ask(TEXT("POST"), TEXT("/match/squads/") + Said + TEXT("/join"), Me(), [this](int32 Code, const FJsonObject* A, const FString& Error) {
			View.bAsking = false;
			if (!A || !Error.IsEmpty())
			{
				Online.CodeFailed(Error);
				return;
			}
			ReadSquad(*A);
		});
	}
	virtual void LeaveSquad() override
	{
		if (View.bIn)
		{
			Ask(TEXT("POST"), TEXT("/match/squads/") + View.Code + TEXT("/leave"), MakeShared<FJsonObject>(), nullptr);
		}
		View = FWowSquad();
		++SquadTurn;
		Followed.Reset();
		Search.Reset();
	}
	virtual const FWowSquad& Squad() const override { return View; }

	// ---- Matches ----
	virtual void OpenRoom(const FWowWish& Wish) override
	{
		TSharedRef<FJsonObject> B = Me();
		B->SetStringField(TEXT("mode"), Wish.Mode);
		B->SetStringField(TEXT("city"), CityId(Wish.City));
		B->SetStringField(TEXT("time"), Wish.Time);
		B->SetNumberField(TEXT("size"), Wish.Size);
		B->SetBoolField(TEXT("bots"), Wish.bBots);
		Online.SetLooking(FWowSeek::EState::Starting, Online.SquadSize());
		Begin(TEXT("/match/rooms"), B);
	}
	virtual bool JoinByCode(const FString& Said) override
	{
		Online.SetLooking(FWowSeek::EState::Looking, Online.SquadSize());
		Begin(TEXT("/match/rooms/") + Said + TEXT("/join"), Me());
		return true;
	}
	virtual void JoinRoom(const FWowRoom& Room) override { JoinByCode(Room.Id); }
	virtual void Quick(const FWowWish& Wish) override
	{
		TSharedRef<FJsonObject> B = Me();
		B->SetStringField(TEXT("mode"), Wish.Mode);
		B->SetStringField(TEXT("city"), CityId(Wish.City));
		B->SetBoolField(TEXT("mixed"), Wish.bMixed || Online.IsMixed());
		if (View.bIn)
		{
			B->SetStringField(TEXT("squad"), View.Code);
		}
		Begin(TEXT("/match/search"), B);
	}
	virtual void StopLooking() override
	{
		if (!Search.IsEmpty())
		{
			Ask(TEXT("POST"), TEXT("/match/search/") + Search + TEXT("/cancel"), MakeShared<FJsonObject>(), nullptr);
		}
		Search.Reset();
		++SearchTurn;
	}

private:
	using FTaken = TFunction<void(int32 Code, const FJsonObject* Answer, const FString& Error)>;

	UWowAccountSubsystem* Account() const { return Online.GetGameInstance() ? Online.GetGameInstance()->GetSubsystem<UWowAccountSubsystem>() : nullptr; }

	// An answer may come when this is gone, or no longer wanted: `Taken` runs for neither.
	void Ask(const TCHAR* Verb, const FString& Path, const TSharedPtr<FJsonObject>& Body, FTaken Taken)
	{
		if (UWowAccountSubsystem* A = Account())
		{
			A->Call(Verb, Path, Body, FWowFrontAnswer::CreateLambda(
				[Here = TWeakPtr<int32>(Alive), Taken = MoveTemp(Taken)](int32 Code, const TSharedPtr<FJsonObject>& Answer, const FString& Error) {
					if (Taken && Here.IsValid())
					{
						Taken(Code, Answer.Get(), Error);
					}
				}));
		}
	}

	// What the service needs of a player: the version, the controls, how far each region is. (A region
	// the player chose is the only one told: the others count as far.)
	TSharedRef<FJsonObject> Me() const
	{
		TSharedRef<FJsonObject> B = MakeShared<FJsonObject>();
		B->SetStringField(TEXT("version"), UWowOnline::Version());
		B->SetStringField(TEXT("control"), UTF8_TO_TCHAR(HandKey(Online.Hand())));
		TSharedRef<FJsonObject> Pings = MakeShared<FJsonObject>();
		for (const FWowRegion& R : Online.MeasuredRegions())
		{
			if (R.PingMs >= 0 && (Online.Region().IsEmpty() || Online.Region() == R.Id))
			{
				Pings->SetNumberField(R.Id, R.PingMs);
			}
		}
		B->SetObjectField(TEXT("pings"), Pings);
		return B;
	}

	// "RiyadhOlaya" is the service's "riyadh_olaya": the ids it gave, compared without their lines.
	FString CityId(const FString& Map) const
	{
		for (const FString& Id : Cities)
		{
			if (Id.Replace(TEXT("_"), TEXT("")).Equals(Map, ESearchCase::IgnoreCase))
			{
				return Id;
			}
		}
		return Map == TEXT("any") ? Map : Map.ToLower();
	}

	void AskPlaces()
	{
		Ask(TEXT("GET"), TEXT("/match/options?version=") + UWowOnline::Version(), nullptr, [this](int32, const FJsonObject* A, const FString& Error) {
			const TArray<TSharedPtr<FJsonValue>>* List = nullptr;
			if (!A || !Error.IsEmpty() || !A->TryGetArrayField(TEXT("regions"), List))
			{
				return;
			}
			bPlaces = true;
			TArray<FWowRegion> Places;
			for (const TSharedPtr<FJsonValue>& V : *List)
			{
				const TSharedPtr<FJsonObject>* O = nullptr;
				if (V.IsValid() && V->TryGetObject(O))
				{
					FWowRegion R;
					(*O)->TryGetStringField(TEXT("id"), R.Id);
					(*O)->TryGetStringField(TEXT("host"), R.Host);
					(*O)->TryGetNumberField(TEXT("port"), R.Port);
					Places.Add(R);
				}
			}
			A->TryGetStringArrayField(TEXT("cities"), Cities);
			bool bSame = true;
			A->TryGetBoolField(TEXT("version_ok"), bSame);
			if (!bSame)
			{
				Online.SetTrouble(TEXT("online.err_version"));
			}
			Online.SetRegions(Places);
		});
	}

	void AskSquad()
	{
		Ask(TEXT("GET"), TEXT("/match/squads/") + View.Code, nullptr, [this, Turn = SquadTurn](int32 Code, const FJsonObject* A, const FString& Error) {
			if (Turn != SquadTurn || !View.bIn)
			{
				return;
			}
			if (A && Error.IsEmpty())
			{
				ReadSquad(*A);
			}
			else if (Code == 404)
			{
				View = FWowSquad();
				++SquadTurn;
				Online.SetTrouble(TEXT("online.err_squad"));
			}
		});
	}

	void ReadSquad(const FJsonObject& A)
	{
		FWowSquad S;
		S.bIn = true;
		A.TryGetStringField(TEXT("code"), S.Code);
		const FString Me = Account()->Account().Soldiers.Num() ? Account()->Account().Soldiers[0].Id : FString();
		const TArray<TSharedPtr<FJsonValue>>* List = nullptr;
		if (A.TryGetArrayField(TEXT("members"), List))
		{
			for (const TSharedPtr<FJsonValue>& V : *List)
			{
				const TSharedPtr<FJsonObject>* O = nullptr;
				if (!V.IsValid() || !V->TryGetObject(O))
				{
					continue;
				}
				FWowMate M;
				FString Control;
				(*O)->TryGetStringField(TEXT("character"), M.Id);
				(*O)->TryGetStringField(TEXT("name"), M.Name);
				(*O)->TryGetStringField(TEXT("control"), Control);
				(*O)->TryGetBoolField(TEXT("leader"), M.bLeads);
				HandNamed(TCHAR_TO_UTF8(*Control), M.Hand);
				M.bMe = !Me.IsEmpty() && M.Id == Me;
				if (M.bMe)
				{
					M.Name = Online.Name();
				}
				S.Mates.Add(M);
			}
		}
		FString Now;
		A.TryGetStringField(TEXT("search"), Now);
		const bool bLeads = S.Leads();
		View = S;
		if (!bLeads && Now != Followed)
		{
			// The leader began to look for a match (or stopped): the others look with them.
			Followed = Now;
			if (!Now.IsEmpty() && !Online.IsPlaying())
			{
				Search = Now;
				++SearchTurn;
				SearchAt = 0.0;
				Online.SetLooking(FWowSeek::EState::Looking, S.Mates.Num());
			}
			else if (Now.IsEmpty() && !Search.IsEmpty())
			{
				Search.Reset();
				++SearchTurn;
				Online.SetLooking(FWowSeek::EState::None);
			}
		}
		Online.Changed();
	}

	void Begin(const FString& Path, const TSharedRef<FJsonObject>& Body)
	{
		StopLooking();
		Ask(TEXT("POST"), Path, Body, [this, Turn = SearchTurn](int32, const FJsonObject* A, const FString& Error) {
			if (Turn != SearchTurn)
			{
				return;
			}
			if (!A || !Error.IsEmpty())
			{
				Online.CodeFailed(Error);
				return;
			}
			A->TryGetStringField(TEXT("search"), Search);
			Followed = Search;
			ReadSearch(*A);
		});
	}

	void AskSearch()
	{
		Ask(TEXT("GET"), TEXT("/match/search/") + Search, nullptr, [this, Turn = SearchTurn](int32 Code, const FJsonObject* A, const FString& Error) {
			if (Turn != SearchTurn || Search.IsEmpty())
			{
				return;
			}
			if (A && Error.IsEmpty())
			{
				ReadSearch(*A);
			}
			else if (Code == 0)
			{
				SearchAt = FPlatformTime::Seconds() + 3.0;  // (the line, for a moment: the search is kept there)
			}
			else
			{
				Search.Reset();
				++SearchTurn;
				Online.CodeFailed(Error);
			}
		});
	}

	void ReadSearch(const FJsonObject& A)
	{
		FString State, Room;
		int32 Players = Online.SquadSize();
		double After = 2.0;
		bool bNobody = false;
		A.TryGetStringField(TEXT("state"), State);
		A.TryGetStringField(TEXT("room"), Room);
		A.TryGetNumberField(TEXT("players"), Players);
		A.TryGetNumberField(TEXT("poll_after"), After);
		A.TryGetBoolField(TEXT("no_server"), bNobody);
		if (State != TEXT("ready"))
		{
			SearchAt = FPlatformTime::Seconds() + FMath::Clamp(After, 1.0, 15.0);
			Online.SetLooking(State == TEXT("starting") ? FWowSeek::EState::Starting : FWowSeek::EState::Looking, Players, bNobody);
			Online.SetLookingCode(Room);
			return;
		}
		FString Address, Ticket;
		int32 Port = 0;
		A.TryGetStringField(TEXT("address"), Address);
		A.TryGetNumberField(TEXT("port"), Port);
		A.TryGetStringField(TEXT("ticket"), Ticket);
		// (Found: what is left of it belongs to the server. A cancel would give the seat back.)
		Search.Reset();
		++SearchTurn;
		FString More = Room.IsEmpty() ? FString() : TEXT("?code=") + Room;
		More += TEXT("?ticket=") + Ticket;
		Online.GoTo(FString::Printf(TEXT("%s:%d"), *Address, Port), More);
	}

	TSharedPtr<int32> Alive = MakeShared<int32>(0);
	FWowSquad View;
	FString Search;
	FString Followed;      // the squad's search as last heard of
	int32 SquadTurn = 0;   // an answer to an older question is dropped
	int32 SearchTurn = 0;
	double SearchAt = 0.0;
	double SquadAt = 0.0;
	double PlacesAt = 0.0;
	bool bPlaces = false;
	TArray<FString> Cities;
};

}

TUniquePtr<FWowWay> WowWays::Service(UWowOnline& Online) { return MakeUnique<FWowWayService>(Online); }

#else

TUniquePtr<FWowWay> WowWays::Service(UWowOnline&) { return nullptr; }

#endif
