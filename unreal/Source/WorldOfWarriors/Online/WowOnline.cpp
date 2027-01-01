#include "Online/WowOnline.h"

#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/GameInstance.h"
#include "Engine/NetConnection.h"
#include "Engine/NetDriver.h"
#include "Engine/PendingNetGame.h"
#include "Engine/World.h"
#include "Framework/Application/IInputProcessor.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/PlayerController.h"
#include "IPAddress.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/CommandLine.h"
#include "Misc/ConfigCacheIni.h"
#include "Misc/PackageName.h"
#include "Misc/Parse.h"
#include "Online/WowPacks.h"
#include "Online/WowPinger.h"
#include "Online/WowTalker.h"
#include "Online/WowTogether.h"
#include "Online/WowWays.h"
#include "WorldOfWarriors.h"
#include "UI/WowUiSubsystem.h"

namespace
{

std::string Utf8(const FString& S) { return std::string(TCHAR_TO_UTF8(*S)); }
FString Wide(const std::string& S) { return UTF8_TO_TCHAR(S.c_str()); }

constexpr double AskedFor = 20.0;    // an invitation is on the screen this long
constexpr double QuietFor = 60.0;    // nobody asks again sooner after a no
constexpr double NoAnswer = 12.0;    // a server that has not said a word by then is not there
constexpr double PingEvery = 60.0;

// What the hand on this device holds, by its last real use.
Wow::Online::Hand GHand = (PLATFORM_ANDROID || PLATFORM_IOS) ? Wow::Online::Hand::Touch : (PLATFORM_DESKTOP ? Wow::Online::Hand::Mouse : Wow::Online::Hand::Pad);
bool GHandFixed = false;  // (-WowHand=pad: said by a trial)

class FHandWatcher : public IInputProcessor
{
public:
	virtual void Tick(const float, FSlateApplication&, TSharedRef<ICursor>) override {}
	virtual bool HandleKeyDownEvent(FSlateApplication&, const FKeyEvent& E) override
	{
		UWowOnline::NoteHand(E.GetKey().IsGamepadKey() ? Wow::Online::Hand::Pad : Wow::Online::Hand::Mouse);
		return false;
	}
	virtual bool HandleAnalogInputEvent(FSlateApplication&, const FAnalogInputEvent& E) override
	{
		if (E.GetKey().IsGamepadKey() && FMath::Abs(E.GetAnalogValue()) > 0.4f)
		{
			UWowOnline::NoteHand(Wow::Online::Hand::Pad);
		}
		return false;
	}
	virtual bool HandleMouseMoveEvent(FSlateApplication&, const FPointerEvent& E) override
	{
		// (A phone's glass comes as a mouse, too: the event says which it is.)
		if (E.IsTouchEvent())
		{
			UWowOnline::NoteHand(Wow::Online::Hand::Touch);
		}
		else if (E.GetCursorDelta().SizeSquared() > 9.0)
		{
			UWowOnline::NoteHand(Wow::Online::Hand::Mouse);
		}
		return false;
	}
	virtual bool HandleMouseButtonDownEvent(FSlateApplication&, const FPointerEvent& E) override
	{
		UWowOnline::NoteHand(E.IsTouchEvent() ? Wow::Online::Hand::Touch : Wow::Online::Hand::Mouse);
		return false;
	}
};
TSharedPtr<FHandWatcher> GWatcher;

// The settings' own section; another device's on the same computer (-WowDevice=<name>) apart.
FString Section()
{
	FString Which;
	FParse::Value(FCommandLine::Get(), TEXT("WowDevice="), Which);
	return Which.IsEmpty() ? FString(TEXT("WowOnline")) : TEXT("WowOnline.") + Which;
}

// Whether another way may still know a code: this one does not, or could not be asked.
bool IsNotKnown(const FString& Key) { return Key == TEXT("online.err_squad") || Key == TEXT("online.err_room"); }

// The connection of a client to its server, open or still being made; null elsewhere.
UNetConnection* LineOf(UWorld* World)
{
	if (!World)
	{
		return nullptr;
	}
	if (World->GetNetDriver() && World->GetNetDriver()->ServerConnection)
	{
		return World->GetNetDriver()->ServerConnection;
	}
	const FWorldContext* Context = GEngine->GetWorldContextFromWorld(World);
	const UPendingNetGame* Pending = Context ? Context->PendingNetGame.Get() : nullptr;
	return Pending && Pending->NetDriver ? Pending->NetDriver->ServerConnection : nullptr;
}

}

UWowOnline* UWowOnline::Get(const UObject* World)
{
	const UWorld* W = World ? World->GetWorld() : nullptr;
	const UGameInstance* GI = W ? W->GetGameInstance() : nullptr;
	return GI ? GI->GetSubsystem<UWowOnline>() : nullptr;
}

const FString& UWowOnline::Version()
{
	static const FString V = []() {
		FString Out;
		GConfig->GetString(TEXT("/Script/EngineSettings.GeneralProjectSettings"), TEXT("ProjectVersion"), Out, GGameIni);
		return Out;
	}();
	return V;
}

WowWays::FMaker WowWays::EpicMaker = nullptr;

UWorld* UWowOnline::GetTickableGameObjectWorld() const
{
	return GetGameInstance() ? GetGameInstance()->GetWorld() : nullptr;
}

void UWowOnline::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	const TCHAR* Line = FCommandLine::Get();
	const FString In = Section();
	GConfig->GetString(*In, TEXT("Name"), MyName, GGameUserSettingsIni);
	GConfig->GetString(*In, TEXT("Device"), MyDevice, GGameUserSettingsIni);
	GConfig->GetBool(*In, TEXT("Mixed"), bMixed, GGameUserSettingsIni);
	GConfig->GetString(*In, TEXT("Region"), MyRegion, GGameUserSettingsIni);
	TArray<FString> Known;
	GConfig->GetArray(*In, TEXT("Friends"), Known, GGameUserSettingsIni);
	for (int32 I = Known.Num() - 1; I >= 0; --I)
	{
		FString Id, Called;
		if (Known[I].Split(TEXT("|"), &Id, &Called))
		{
			People.Played(Utf8(Id), Utf8(Called));
		}
	}
	// (The name he goes by everywhere, chosen on the soldier's page.)
	if (const FString& Chosen = UWowUserSettings::Get().PlayerName; !Chosen.IsEmpty())
	{
		MyName = Chosen;
	}
	FParse::Value(Line, TEXT("WowName="), MyName);
	MyName = Wide(Wow::Online::CleanName(Utf8(MyName)));
	if (MyName.IsEmpty())
	{
		// A name of its own until the player chooses one.
		MyName = FText::Format(FText::FromStringTable(FName(TEXT("WowStrings")), TEXT("online.soldier")),
			FText::FromString(FString::FromInt(1000 + static_cast<int32>(FGuid::NewGuid().A % 9000u)))).ToString();
		MyName = Wide(Wow::Online::CleanName(Utf8(MyName)));
	}
	if (MyDevice.IsEmpty())
	{
		MyDevice = FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower().Left(24);
	}
	FString Said;
	Wow::Online::Hand Told = GHand;
	if (FParse::Value(Line, TEXT("WowHand="), Said) && Wow::Online::HandNamed(Utf8(Said), Told))
	{
		GHand = Told;
		GHandFixed = true;
	}
	UWowWeaponComponent::LocalHand = static_cast<uint8>(GHand);
	// The seat of a match this device was in when it was last closed (a phone that put the game away).
	FString When;
	GConfig->GetString(*In, TEXT("SeatAt"), SeatAt, GGameUserSettingsIni);
	GConfig->GetString(*In, TEXT("SeatMore"), LastMore, GGameUserSettingsIni);
	GConfig->GetString(*In, TEXT("SeatSecret"), Secret, GGameUserSettingsIni);
	GConfig->GetInt(*In, TEXT("Seat"), Seat, GGameUserSettingsIni);
	GConfig->GetString(*In, TEXT("SeatWhen"), When, GGameUserSettingsIni);
	const double Ago = static_cast<double>(FDateTime::UtcNow().ToUnixTimestamp() - FCString::Atoi64(*When));
	if (Seat > 0 && Ago >= 0.0 && Ago < Wow::Online::Seats::KeepFor)
	{
		LastAddress = SeatAt;
		SeatLeft = FPlatformTime::Seconds() - Ago;
	}
	else
	{
		Seat = 0;
		LastMore.Reset();
	}
	const bool bServer = IsRunningDedicatedServer();
	FString Announce;
	const bool bAnnounces = FParse::Value(Line, TEXT("WowAnnounce="), Announce);
	bUp = !IsRunningCommandlet() && (!bServer || bAnnounces);
	if (!bUp)
	{
		return;
	}
	if (bLan && !FParse::Param(Line, TEXT("WowNoLan")))
	{
		Ways.Add(WowWays::Lan(*this));
	}
	if (bServer)
	{
		MyName = Wide(Wow::Online::CleanName(Utf8(Announce)));
		return;
	}
	if (TUniquePtr<FWowWay> Service = WowWays::Service(*this))
	{
		Ways.Add(MoveTemp(Service));
	}
	if (bEpic)
	{
		if (TUniquePtr<FWowWay> Epic = WowWays::EpicMaker ? WowWays::EpicMaker(*this) : nullptr)
		{
			Ways.Add(MoveTemp(Epic));
		}
	}
	NetHandle = GEngine->OnNetworkFailure().AddUObject(this, &UWowOnline::NetFailed);
	TravelHandle = GEngine->OnTravelFailure().AddUObject(this, &UWowOnline::TravelFailed);
	if (FSlateApplication::IsInitialized() && !GWatcher)
	{
		GWatcher = MakeShared<FHandWatcher>();
		FSlateApplication::Get().RegisterInputPreProcessor(GWatcher);
	}
	Pinger = MakeShared<FWowPinger>();
	Voice = NewObject<UWowTalker>(this);
	Remember();
}

void UWowOnline::Deinitialize()
{
	if (GEngine)
	{
		GEngine->OnNetworkFailure().Remove(NetHandle);
		GEngine->OnTravelFailure().Remove(TravelHandle);
	}
	if (GWatcher && FSlateApplication::IsInitialized())
	{
		FSlateApplication::Get().UnregisterInputPreProcessor(GWatcher);
	}
	GWatcher.Reset();
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		W->Close();
	}
	Ways.Empty();
	Pinger.Reset();
	if (Voice)
	{
		Voice->Close();
	}
	Super::Deinitialize();
}

void UWowOnline::Remember() const
{
	const FString In = Section();
	GConfig->SetString(*In, TEXT("Name"), *MyName, GGameUserSettingsIni);
	GConfig->SetString(*In, TEXT("Device"), *MyDevice, GGameUserSettingsIni);
	GConfig->SetBool(*In, TEXT("Mixed"), bMixed, GGameUserSettingsIni);
	GConfig->SetString(*In, TEXT("Region"), *MyRegion, GGameUserSettingsIni);
	TArray<FString> Known;
	for (const Wow::Online::Friend& F : People.Known())
	{
		Known.Add(Wide(F.Id + "|" + F.Name));
	}
	GConfig->SetArray(*In, TEXT("Friends"), Known, GGameUserSettingsIni);
	GConfig->SetString(*In, TEXT("SeatAt"), *SeatAt, GGameUserSettingsIni);
	GConfig->SetString(*In, TEXT("SeatMore"), *LastMore, GGameUserSettingsIni);
	GConfig->SetString(*In, TEXT("SeatSecret"), *Secret, GGameUserSettingsIni);
	GConfig->SetInt(*In, TEXT("Seat"), Seat, GGameUserSettingsIni);
	GConfig->SetString(*In, TEXT("SeatWhen"), *LexToString(FDateTime::UtcNow().ToUnixTimestamp()), GGameUserSettingsIni);
	GConfig->Flush(false, GGameUserSettingsIni);
}

// ---- Who I am ------------------------------------------------------------------------------------

bool UWowOnline::SetName(const FString& Typed)
{
	const FString Good = Wide(Wow::Online::CleanName(Utf8(Typed)));
	if (Good.IsEmpty())
	{
		return false;
	}
	MyName = Good;
	Remember();
	Changed();
	return true;
}

Wow::Online::Hand UWowOnline::Hand() const { return GHand; }

void UWowOnline::NoteHand(Wow::Online::Hand Hand)
{
	if (!GHandFixed && Hand != GHand)
	{
		GHand = Hand;
		UWowWeaponComponent::LocalHand = static_cast<uint8>(Hand);
	}
}

void UWowOnline::SetMixed(bool bOn)
{
	bMixed = bOn;
	Remember();
	Changed();
}

// ---- The ways ------------------------------------------------------------------------------------

FWowWay* UWowOnline::Way(EWowWay Which) const
{
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		if (W->Kind() == Which && W->IsOn())
		{
			return W.Get();
		}
	}
	return nullptr;
}

FWowWay* UWowOnline::Best() const
{
	for (const EWowWay Which : {EWowWay::Service, EWowWay::Epic, EWowWay::Lan})
	{
		if (FWowWay* W = Way(Which))
		{
			return W;
		}
	}
	return nullptr;
}

FWowWay* UWowOnline::SquadWay() const
{
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		if (W->Squad().bIn || W->Squad().bAsking)
		{
			return W.Get();
		}
	}
	return nullptr;
}

// ---- The squad -----------------------------------------------------------------------------------

const FWowSquad& UWowOnline::Squad() const
{
	static const FWowSquad None;
	const FWowWay* W = SquadWay();
	return W ? W->Squad() : None;
}

void UWowOnline::MakeSquad()
{
	ClearTrouble();
	LeaveSquad();
	if (FWowWay* W = Best())
	{
		W->MakeSquad();
	}
	else
	{
		SetTrouble(TEXT("online.err_off"));
	}
	Changed();
}

void UWowOnline::LeaveSquad()
{
	if (FWowWay* W = SquadWay())
	{
		W->LeaveSquad();
	}
	CodeStep = -1;
	Changed();
}

bool UWowOnline::CanKick() const
{
	const FWowWay* W = SquadWay();
	return W && W->Squad().Leads() && W->CanKick();
}

void UWowOnline::KickMate(const FString& Id)
{
	FWowWay* W = SquadWay();
	if (W && W->Squad().Leads() && W->CanKick())
	{
		W->KickMate(Id);
		Changed();
	}
}

void UWowOnline::UseCode(const FString& Typed)
{
	ClearTrouble();
	CodeSaid = Wide(Wow::Online::CleanCode(Utf8(Typed)));
	if (CodeSaid.IsEmpty())
	{
		SetTrouble(TEXT("online.err_code_typed"));
		return;
	}
	LeaveSquad();
	CodeStep = 0;
	CodeUnasked.Reset();
	NextCodeStep();
}

// Where a code may be known, the quickest to answer first: a room on this network (heard already), the
// service (a squad, then a room), Epic, a squad on this network (some seconds to hear of it).
void UWowOnline::NextCodeStep()
{
	while (CodeStep >= 0)
	{
		const int32 Step = CodeStep++;
		if (Step > 5)
		{
			CodeStep = -1;
			Looking = FWowSeek();
			SetTrouble(CodeUnasked.IsEmpty() ? FString(TEXT("online.err_code_unknown")) : CodeUnasked);
			return;
		}
		static constexpr EWowWay By[] = {EWowWay::Lan, EWowWay::Service, EWowWay::Service, EWowWay::Epic, EWowWay::Epic, EWowWay::Lan};
		static constexpr bool bRoom[] = {true, false, true, false, true, false};
		FWowWay* W = Way(By[Step]);
		if (!W)
		{
			continue;
		}
		if (bRoom[Step])
		{
			if (W->JoinByCode(CodeSaid))
			{
				Changed();
				return;
			}
			continue;
		}
		W->JoinSquad(CodeSaid);
		Changed();
		return;
	}
}

void UWowOnline::CodeFailed(const FString& Key)
{
	// (Without a word from the service the code may still be a friend's on this network; if it is nobody's,
	// the player is told of the service and not that the code is wrong.)
	const bool bNoWord = Key == TEXT("online.err_no_line") || Key == TEXT("online.err_service") || Key == TEXT("online.err_busy") || Key == TEXT("online.err_off");
	if (CodeStep >= 0 && (bNoWord || IsNotKnown(Key)))
	{
		CodeUnasked = bNoWord ? Key : CodeUnasked;
		NextCodeStep();
		return;
	}
	CodeStep = -1;
	Looking = FWowSeek();
	SetTrouble(Key);
}

// ---- Friends -------------------------------------------------------------------------------------

void UWowOnline::Invite(const FString& Id)
{
	FWowWay* Lan = Way(EWowWay::Lan);
	if (!Lan)
	{
		return;
	}
	if (SquadWay() != Lan)
	{
		LeaveSquad();
		Lan->MakeSquad();
	}
	if (Lan->Squad().Mates.Num() >= Wow::Online::SquadMost)
	{
		SetTrouble(TEXT("online.err_squad_full"));
		return;
	}
	WowWays::Call(*Lan, Id);
	Invited.Add(Id, FPlatformTime::Seconds());
	Changed();
}

void UWowOnline::Called(const Wow::Online::Call& C)
{
	const double Now = FPlatformTime::Seconds();
	const double* No = Quiet.Find(Wide(C.Id));
	if ((No && Now - *No < QuietFor) || (Asked && Asked->Id != C.Id) || (Squad().bIn && Squad().Code == Wide(C.Code)))
	{
		return;
	}
	if (!Asked || Asked->Code != C.Code)
	{
		Changed();
	}
	Asked = C;
	AskedAt = Now;
}

void UWowOnline::AnswerInvitation(bool bYes)
{
	if (!Asked)
	{
		return;
	}
	const Wow::Online::Call C = *Asked;
	Asked.Reset();
	Changed();
	if (!bYes)
	{
		Quiet.Add(Wide(C.Id), FPlatformTime::Seconds());
		return;
	}
	ClearTrouble();
	LeaveSquad();
	if (FWowWay* Lan = Way(EWowWay::Lan))
	{
		Lan->JoinSquad(Wide(C.Code));
	}
}

void UWowOnline::ForgetFriend(const FString& Id)
{
	People.Drop(Utf8(Id));
	Remember();
	Changed();
}

// ---- Rooms and matches ---------------------------------------------------------------------------

void UWowOnline::WatchRooms(bool bOn)
{
	bAsked = bOn;
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		W->WatchRooms(bOn);
	}
}

TArray<FWowRoom> UWowOnline::Rooms() const
{
	TArray<FWowRoom> Out;
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		if (W->IsOn())
		{
			W->AddRooms(Out);
		}
	}
	// Those one can join first, the fullest of them on top.
	Out.StableSort([](const FWowRoom& A, const FWowRoom& B) {
		const auto Rank = [](const FWowRoom& R) { return (R.bOtherVersion ? 4 : 0) + (R.Players >= R.Size ? 2 : 0) + (R.bPrivate ? 1 : 0); };
		return Rank(A) != Rank(B) ? Rank(A) < Rank(B) : A.Players > B.Players;
	});
	return Out;
}

void UWowOnline::OpenRoom(const FWowWish& Wish)
{
	ClearTrouble();
	FWowWay* W = SquadWay() ? SquadWay() : (Wish.Way ? Way(*Wish.Way) : Best());
	if (!W)
	{
		SetTrouble(TEXT("online.err_off"));
		return;
	}
	if (Squad().bIn && !Squad().Leads())
	{
		SetTrouble(TEXT("online.err_not_leader"));
		return;
	}
	W->OpenRoom(Wish);
	Changed();
}

void UWowOnline::JoinRoom(const FWowRoom& Room)
{
	ClearTrouble();
	if (Squad().bIn && !Squad().Leads())
	{
		SetTrouble(TEXT("online.err_not_leader"));
		return;
	}
	if (UWowPacks* Packs = UWowPacks::Of(GetTickableGameObjectWorld()); Packs && !Packs->IsHere(FName(*Room.City)))
	{
		Packs->Fetch(FName(*Room.City));
		SetTrouble(TEXT("packs.join"));
		return;
	}
	if (FWowWay* W = Way(Room.Way))
	{
		W->JoinRoom(Room);
		Changed();
	}
}

void UWowOnline::JoinByAddress(const FString& Typed)
{
	ClearTrouble();
	std::string Host;
	int Port = 0;
	if (!Wow::Online::ReadAddress(Utf8(Typed), Host, Port))
	{
		SetTrouble(TEXT("online.err_address"));
		return;
	}
	GoTo(FString::Printf(TEXT("%s:%d"), *Wide(Host), Port));
}

void UWowOnline::Quick(const FWowWish& Wish)
{
	ClearTrouble();
	FWowWay* W = SquadWay() ? SquadWay() : (Wish.Way ? Way(*Wish.Way) : Best());
	if (!W)
	{
		SetTrouble(TEXT("online.err_off"));
		return;
	}
	if (Squad().bIn && !Squad().Leads())
	{
		SetTrouble(TEXT("online.err_not_leader"));
		return;
	}
	SetLooking(FWowSeek::EState::Looking, SquadSize());
	W->Quick(Wish);
	Changed();
}

void UWowOnline::StopLooking()
{
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		W->StopLooking();
	}
	CodeStep = -1;
	if (Looking.State == FWowSeek::EState::Going && GetTickableGameObjectWorld())
	{
		GEngine->CancelPending(GetTickableGameObjectWorld());
	}
	Looking = FWowSeek();
	Changed();
}

void UWowOnline::SetLooking(FWowSeek::EState State, int32 InPlayers, bool bNobody)
{
	if (State == FWowSeek::EState::None)
	{
		Looking = FWowSeek();
	}
	else
	{
		if (Looking.State == FWowSeek::EState::None || State == FWowSeek::EState::Going)
		{
			Looking.Since = FPlatformTime::Seconds();
		}
		Looking.State = State;
		Looking.Players = InPlayers;
		Looking.bNobody = bNobody;
	}
	Changed();
}

void UWowOnline::SetLookingCode(const FString& Code)
{
	Looking.RoomCode = Code;
	CodeStep = Code.IsEmpty() ? CodeStep : -1;
}

void UWowOnline::SetRegion(const FString& Id)
{
	MyRegion = Id;
	Remember();
	Changed();
}

void UWowOnline::SetRegions(const TArray<FWowRegion>& InPlaces)
{
	Places = InPlaces;
	if (Pinger)
	{
		Pinger->Ask(Places);
	}
	Changed();
}

const FWowRegion* UWowOnline::Nearest() const
{
	std::vector<double> Pings;
	for (const FWowRegion& R : Places)
	{
		Pings.push_back(R.PingMs);
	}
	const int Best = Wow::Online::BestRegion(Pings);
	return Places.IsValidIndex(Best) ? &Places[Best] : nullptr;
}

// ---- Going there ---------------------------------------------------------------------------------

void UWowOnline::GoTo(const FString& Address, const FString& More)
{
	Back.Stop();
	Goodbye.Reset();
	LastAddress = Address;
	LastMore = More;
	CodeStep = -1;
	if (SeatAt != Address)
	{
		Seat = 0;
		Secret.Reset();
		SeatAt.Reset();
	}
	PlayingCode = UGameplayStatics::ParseOption(More, TEXT("code"));
	SetLooking(FWowSeek::EState::Going, SquadSize());
	Send(Address, More);
}

void UWowOnline::Send(const FString& Address, const FString& More)
{
	UWorld* World = GetTickableGameObjectWorld();
	if (!World)
	{
		return;
	}
	bLeaving = false;
	bWasIn = false;
	FString Url = Address + TEXT("?wow_name=") + MyName + TEXT("?wow_v=") + Version() + TEXT("?wow_hand=") + Wide(Wow::Online::HandKey(GHand));
	if (Squad().bIn)
	{
		Url += TEXT("?wow_squad=") + Squad().Code;
	}
	if (Seat > 0)
	{
		Url += FString::Printf(TEXT("?wow_seat=%d"), Seat);
	}
	UE_LOG(LogWow, Log, TEXT("Online: going to %s"), *Address);
	// (The way back after a drop is tried from the menu, which says so: no picture over it.)
	if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World); Ui && !Back.IsOn() && World->GetGameViewport())
	{
		const FWowRoom* Room = nullptr;
		const TArray<FWowRoom> All = Rooms();
		for (const FWowRoom& R : All)
		{
			Room = !R.Address.IsEmpty() && R.Address == Address ? &R : Room;
		}
		Ui->GoToServer(Room ? FName(*Room->City) : NAME_None, Room ? FName(*Room->Mode) : FName("tdm"));
	}
	GEngine->SetClientTravel(World, *(Url + More), TRAVEL_Absolute);
}

void UWowOnline::Host(const FWowWish& Wish, const FString& Code)
{
	UWorld* World = GetTickableGameObjectWorld();
	if (!World)
	{
		return;
	}
	HostWish = Wish;
	HostCode = Code;
	bHostTold = false;
	bLeaving = false;
	bWasIn = false;
	Back.Stop();
	Goodbye.Reset();
	LastAddress.Reset();
	PlayingCode = Code;
	Looking.RoomCode = Code;
	SetLooking(FWowSeek::EState::Starting, SquadSize());
	FString City = Wish.City;
	if (City == TEXT("any"))
	{
		City = UWowUserSettings::Get().LastMap.ToString();  // (where he played last)
	}
	if (!FPackageName::DoesPackageExist(TEXT("/Game/Maps/") + City))
	{
		City = FPackageName::DoesPackageExist(TEXT("/Game/Maps/Riyadh")) ? TEXT("Riyadh") : TEXT("Test");
	}
	FString Options = FString::Printf(TEXT("listen?game=%s?size=%d?wow_name=%s?wow_hand=%s"), *Wish.Mode, Wish.Size, *MyName, *Wide(Wow::Online::HandKey(GHand)));
	Options += Wish.Time.IsEmpty() ? FString() : TEXT("?time=") + Wish.Time;
	Options += Wish.bBots ? TEXT("") : TEXT("?bots=off");
	Options += Wish.bMixed || bMixed ? TEXT("?mixed=1") : TEXT("");
	Options += Code.IsEmpty() ? FString() : TEXT("?code=") + Code;
	Options += Squad().bIn ? TEXT("?wow_squad=") + Squad().Code : FString();
	UE_LOG(LogWow, Log, TEXT("Online: opening a room, %s in %s for %d"), *Wish.Mode, *City, Wish.Size);
	if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World); Ui && World->GetGameViewport())
	{
		Ui->OpenRoom(FName(*City), FName(*Wish.Mode), FName(*Wish.Time), Options);
		return;
	}
	UGameplayStatics::OpenLevel(World, FName(*(TEXT("/Game/Maps/") + City)), true, Options);
}

FString UWowOnline::HostedAddress() const
{
	const UWorld* World = GetTickableGameObjectWorld();
	const UNetDriver* Net = World ? World->GetNetDriver() : nullptr;
	if (!Net || !Net->IsServer() || !World->HasBegunPlay() || !Net->LocalAddr.IsValid())
	{
		return FString();
	}
	return FString::Printf(TEXT(":%d"), Net->LocalAddr->GetPort());
}

// ---- In a match ----------------------------------------------------------------------------------

bool UWowOnline::IsHosting() const
{
	const UWorld* World = GetTickableGameObjectWorld();
	return World && (World->GetNetMode() == NM_ListenServer || World->GetNetMode() == NM_DedicatedServer);
}

bool UWowOnline::IsPlaying() const
{
	const UWorld* World = GetTickableGameObjectWorld();
	return World && (World->GetNetMode() == NM_Client || IsHosting());
}

TArray<FWowSomeone> UWowOnline::Players() const
{
	TArray<FWowSomeone> Out;
	const UWorld* World = GetTickableGameObjectWorld();
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	const APlayerController* Me = World ? World->GetFirstPlayerController() : nullptr;
	const UWowLink* Link = UWowLink::Mine(World);
	if (!GS)
	{
		return Out;
	}
	for (const APlayerState* P : GS->PlayerArray)
	{
		const AWowPlayerState* W = Cast<AWowPlayerState>(P);
		if (!W || W->IsInactive())
		{
			continue;
		}
		FWowSomeone S;
		S.PlayerId = W->GetPlayerId();
		S.Name = W->GetPlayerName();
		S.Team = W->Team;
		S.Kills = W->Kills;
		S.Deaths = W->Deaths;
		S.bBot = W->IsABot();
		S.bMe = Me && Me->PlayerState == W;
		S.PingMs = S.bBot ? 0 : FMath::RoundToInt32(W->GetPingInMilliseconds());
		S.Bars = S.bMe ? Wow::Online::Bars(Line()) : Wow::Online::Bars({static_cast<double>(S.PingMs), 0.0, 0.0});
		S.Hand = static_cast<Wow::Online::Hand>(FMath::Min<uint8>(W->Hand, 2));
		S.Squad = W->SquadNo;
		S.bMuted = Link && Link->IsMuted(S.PlayerId);
		S.bTalks = Voice && Voice->IsTalking(S.PlayerId, S.bMe);
		S.bReported = ReportedHere.Contains(S.PlayerId);
		Out.Add(S);
	}
	Out.StableSort([](const FWowSomeone& A, const FWowSomeone& B) { return A.Team != B.Team ? A.Team < B.Team : A.Kills > B.Kills; });
	return Out;
}

void UWowOnline::Mute(int32 PlayerId, bool bMute)
{
	if (UWowLink* Link = UWowLink::Mine(GetTickableGameObjectWorld()))
	{
		Link->Mute(PlayerId, bMute);
		Changed();
	}
}

void UWowOnline::Report(int32 PlayerId, uint8 Reason)
{
	if (UWowLink* Link = UWowLink::Mine(GetTickableGameObjectWorld()))
	{
		Link->ServerReport(PlayerId, Reason);
		ReportedHere.Add(PlayerId);
		Changed();
	}
}

Wow::Online::Line UWowOnline::Line() const
{
	Wow::Online::Line Out;
	UWorld* World = GetTickableGameObjectWorld();
	const UNetConnection* C = World && World->GetNetMode() == NM_Client ? LineOf(World) : nullptr;
	if (!C)
	{
		return Out;
	}
	const APlayerController* Me = World->GetFirstPlayerController();
	Out.PingMs = Me && Me->PlayerState ? Me->PlayerState->GetPingInMilliseconds() : 0.0;
	Out.JitterMs = C->GetAverageJitterInMS();
	Out.Loss = FMath::Max(C->GetInLossPercentage().GetAvgLossPercentage(), C->GetOutLossPercentage().GetAvgLossPercentage());
	return Out;
}

double UWowOnline::SilentFor() const
{
	UWorld* World = GetTickableGameObjectWorld();
	const UNetConnection* C = World && World->GetNetMode() == NM_Client ? LineOf(World) : nullptr;
	return C && C->LastReceiveRealtime > 0.0 ? FMath::Max(0.0, FPlatformTime::Seconds() - C->LastReceiveRealtime) : 0.0;
}

void UWowOnline::LeaveMatch(bool bWithSquad)
{
	UWorld* World = GetTickableGameObjectWorld();
	Back.Stop();
	Looking = FWowSeek();
	bLeaving = true;
	const bool bHost = IsHosting();
	if (FWowWay* W = SquadWay(); W && W->Squad().Leads() && (bWithSquad || bHost))
	{
		W->SquadGoes(FString());
		SquadTold.Reset();
	}
	UWowTogether* T = bHost ? UWowTogether::Get(World) : nullptr;
	UWowLink* Link = UWowLink::Mine(World);
	const bool bTakes = bWithSquad && !bHost && Link && Squad().Leads() && Squad().Mates.Num() > 1;
	if (bTakes)
	{
		Link->ServerSquadHome();
	}
	if (bTakes || (T && T->SayGoodbye(TEXT("online.host_left")) > 0))
	{
		LeaveAt = FPlatformTime::Seconds() + 0.6;  // (a moment for the word to get there)
		return;
	}
	GoHome();
}

void UWowOnline::GoHome()
{
	UWorld* World = GetTickableGameObjectWorld();
	LeaveAt = 0.0;
	PlayingCode.Reset();
	HostCode.Reset();
	if (!World)
	{
		return;
	}
	if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World))
	{
		Ui->GoToMenu();
		return;
	}
	GEngine->SetClientTravel(World, TEXT("?closed"), TRAVEL_Absolute);
}

// ---- When the line drops -------------------------------------------------------------------------

FString UWowOnline::KeyOf(const FString& Text, ENetworkFailure::Type Kind)
{
	// The server's own word for it (AWowGameMode::PreLogin gives a string key).
	for (const TCHAR* Start : {TEXT("online."), TEXT("kick.")})
	{
		const int32 At = Text.Find(Start);
		if (At != INDEX_NONE)
		{
			int32 End = At;
			while (End < Text.Len() && (FChar::IsAlnum(Text[End]) || Text[End] == TEXT('_') || Text[End] == TEXT('.')))
			{
				++End;
			}
			return Text.Mid(At, End - At);
		}
	}
	switch (Kind)
	{
	case ENetworkFailure::ConnectionTimeout: return TEXT("online.err_silent");
	case ENetworkFailure::OutdatedClient:
	case ENetworkFailure::OutdatedServer: return TEXT("online.err_version");
	case ENetworkFailure::PendingConnectionFailure: return TEXT("online.err_no_answer");
	default: return TEXT("online.err_lost");
	}
}

void UWowOnline::NetFailed(UWorld* World, UNetDriver* Driver, ENetworkFailure::Type Kind, const FString& Text)
{
	// (A host's guests come and go; replays and beacons have lines of their own.)
	if (!Driver || !Driver->ServerConnection || (World && World->GetGameInstance() != GetGameInstance()) || bLeaving
		|| (Looking.State == FWowSeek::EState::None && !bWasIn))
	{
		return;
	}
	const bool bWas = bWasIn;
	bWasIn = false;
	const FString Key = !Goodbye.IsEmpty() ? Goodbye : KeyOf(Text, Kind);
	Goodbye.Reset();
	UE_LOG(LogWow, Log, TEXT("Online: the line failed (%s): %s"), ENetworkFailure::ToString(Kind), *Key);
	if (Back.IsOn() || (bWas && Seat > 0))
	{
		if (Wow::Online::IsFinal(Utf8(Key)))
		{
			Back.Stop();
			Refused(Key);
			return;
		}
		SeatLeft = Back.IsOn() ? SeatLeft : FPlatformTime::Seconds();
		Back.Lost(FPlatformTime::Seconds());
		SetLooking(FWowSeek::EState::None);
		return;
	}
	Refused(Key);
}

void UWowOnline::TravelFailed(UWorld* World, ETravelFailure::Type Kind, const FString& Text)
{
	if ((World && World->GetGameInstance() != GetGameInstance()) || Looking.State == FWowSeek::EState::None)
	{
		return;
	}
	UE_LOG(LogWow, Warning, TEXT("Online: could not go there (%s): %s"), ETravelFailure::ToString(Kind), *Text.Left(200));
	Refused(TEXT("online.err_travel"));
}

void UWowOnline::Refused(const FString& Key)
{
	SetLooking(FWowSeek::EState::None);
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		W->StopLooking();
	}
	if (Wow::Online::IsFinal(Utf8(Key)))
	{
		Seat = 0;
		Secret.Reset();
	}
	PlayingCode.Reset();
	SetTrouble(Key);
}

double UWowOnline::ReturnSeconds() const { return Back.Left(FPlatformTime::Seconds()); }

void UWowOnline::GiveUpReturning()
{
	Back.Stop();
	if (GetTickableGameObjectWorld())
	{
		GEngine->CancelPending(GetTickableGameObjectWorld());
	}
	Seat = 0;
	Secret.Reset();
	SetLooking(FWowSeek::EState::None);
	Remember();
}

bool UWowOnline::CanReturn() const
{
	return Seat > 0 && !SeatAt.IsEmpty() && !IsPlaying() && !Back.IsOn() && Looking.State == FWowSeek::EState::None
		&& FPlatformTime::Seconds() - SeatLeft < Wow::Online::Seats::KeepFor - 5.0;
}

void UWowOnline::Return()
{
	if (CanReturn())
	{
		ClearTrouble();
		GoTo(SeatAt, LastMore);
	}
}

void UWowOnline::SeatGiven(int32 Number, const FString& InSecret)
{
	Seat = Number;
	Secret = InSecret;
	SeatAt = LastAddress;
	SeatLeft = FPlatformTime::Seconds();
	Remember();
}

FString UWowOnline::SeatSecret(int32 Number) const { return Number == Seat ? Secret : FString(); }

void UWowOnline::ToldGoodbye(const FString& Key)
{
	Goodbye = KeyOf(Key, ENetworkFailure::ConnectionLost);
}

void UWowOnline::LeaderWentHome(int32 PlayerId)
{
	const FWowMate* Leader = Squad().Mates.FindByPredicate([](const FWowMate& M) { return M.bLeads; });
	const FWowSomeone* Said = nullptr;
	const TArray<FWowSomeone> All = Players();
	for (const FWowSomeone& S : All)
	{
		Said = S.PlayerId == PlayerId ? &S : Said;
	}
	// (By the name, all that both the squad and the match know of somebody.)
	if (Leader && !Leader->bMe && Said && (Leader->Name.IsEmpty() || Leader->Name == Said->Name))
	{
		LeaveMatch();
	}
}

void UWowOnline::Heard(int32 PlayerId, uint8 Number, const TArray<uint8>& Sound)
{
	if (Voice)
	{
		Voice->Heard(PlayerId, Number, Sound);
	}
}

void UWowOnline::SetTrouble(const FString& Key)
{
	if (Problem != Key)
	{
		Problem = Key;
		if (!Key.IsEmpty())
		{
			UE_LOG(LogWow, Log, TEXT("Online: %s"), *Key);
		}
		Changed();
	}
}

// ---- Every frame ---------------------------------------------------------------------------------

// In a match at last (as a guest, or a host whose room is up).
void UWowOnline::Arrived()
{
	bWasIn = true;
	Back.Stop();
	Goodbye.Reset();
	// (A ticket is good once: the way back is the seat. What is not needed is not kept.)
	LastMore = PlayingCode.IsEmpty() ? FString() : TEXT("?code=") + PlayingCode;
	ReportedHere.Reset();
	SetLooking(FWowSeek::EState::None);
	FWowWay* W = SquadWay();
	const FString Where = IsHosting() ? HostedAddress() : LastAddress;
	if (W && W->Squad().Leads() && !Where.IsEmpty() && (IsHosting() || SquadTold != Where))
	{
		W->SquadGoes(Where);
	}
	SquadTold = Where;
	if (UWowLink* Link = UWowLink::Mine(GetTickableGameObjectWorld()); Link && Squad().bIn)
	{
		Link->ServerSquad(Squad().Code);
	}
	UE_LOG(LogWow, Log, TEXT("Online: in the match (%s)"), IsHosting() ? TEXT("hosting") : *LastAddress);
}

void UWowOnline::Settle()
{
	UWorld* World = GetTickableGameObjectWorld();
	const double Now = FPlatformTime::Seconds();
	if (!World)
	{
		return;
	}
	const APlayerController* Me = World->GetFirstPlayerController();
	const bool bGuest = World->GetNetMode() == NM_Client && World->HasBegunPlay() && Me && Me->PlayerState && UWowLink::Mine(World);
	const bool bHost = World->GetNetMode() == NM_ListenServer && !HostedAddress().IsEmpty() && Me && Me->PlayerState;
	if (!bWasIn && !bLeaving && (bGuest || bHost))
	{
		Arrived();
	}
	if (bGuest && bWasIn)
	{
		SeatLeft = Now;
	}
	if (LeaveAt > 0.0 && Now > LeaveAt)
	{
		GoHome();
	}
	// A server that is not there says nothing: a player is not kept waiting the engine's whole minute.
	if (Looking.State == FWowSeek::EState::Going && Now - Looking.Since > NoAnswer)
	{
		const UNetConnection* C = LineOf(World);
		if (C && C->InTotalPackets == 0)
		{
			GEngine->CancelPending(World);
			if (Back.IsOn())
			{
				Back.Lost(Now);
				SetLooking(FWowSeek::EState::None);
			}
			else
			{
				Refused(TEXT("online.err_no_answer"));
			}
		}
	}
	if (Back.IsOn() && !bGuest)
	{
		const FWorldContext* Context = GEngine->GetWorldContextFromWorld(World);
		const bool bBusy = !World->HasBegunPlay() || !Context || !Context->TravelURL.IsEmpty() || Context->PendingNetGame;
		if (Back.Left(Now) <= 0.0)
		{
			Back.Stop();
			Refused(TEXT("online.err_seat_gone"));
		}
		else if (!bBusy && Back.Try(Now))
		{
			UE_LOG(LogWow, Log, TEXT("Online: back to %s, try %d"), *LastAddress, Back.Tries());
			SetLooking(FWowSeek::EState::Going, SquadSize());
			Send(LastAddress, LastMore);
		}
	}
}

void UWowOnline::PingRegions(double)
{
	if (Pinger && Pinger->Listen(Places))
	{
		Changed();
	}
}

void UWowOnline::Tick(float)
{
	const double Now = FPlatformTime::Seconds();
	Settle();
	for (const TUniquePtr<FWowWay>& W : Ways)
	{
		W->Tick(Now);
	}
	PingRegions(Now);
	if (People.Forget(Now))
	{
		Changed();
	}
	if (Asked && Now - AskedAt > AskedFor)
	{
		Asked.Reset();
		Changed();
	}
	for (auto It = Invited.CreateIterator(); It; ++It)
	{
		if (Now - It.Value() > AskedFor)
		{
			It.RemoveCurrent();
			Changed();
		}
	}
	// Whoever is in a squad with me is a friend to find again.
	for (const FWowMate& M : Squad().Mates)
	{
		if (!M.bMe && !M.Id.IsEmpty() && !People.IsKnown(Utf8(M.Id)))
		{
			People.Played(Utf8(M.Id), Utf8(M.Name));
			Remember();
		}
	}
	if (CodeStep >= 0 && Squad().bIn)
	{
		CodeStep = -1;
	}
	if (Voice)
	{
		Voice->Step(GetTickableGameObjectWorld());
	}
	if (bChanged)
	{
		bChanged = false;
		OnChanged.Broadcast();
	}
}
