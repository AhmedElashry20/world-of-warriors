#include "Online/WowTogether.h"

#include "Combat/WowWeaponComponent.h"
#include "Engine/NetConnection.h"
#include "Engine/World.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/GameSession.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Online/WowOnline.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowCombat.h"
#include "Survival/WowVitalsComponent.h"
#include "TimerManager.h"
#include "WorldOfWarriors.h"

namespace
{

// Nothing anybody could guess: 32 bytes from the system's own source of random numbers, as text.
FString NewSecret()
{
	return FGuid::NewGuid().ToString(EGuidFormats::Digits) + FGuid::NewGuid().ToString(EGuidFormats::Digits);
}

uint64 NewRandom()
{
	const FGuid G = FGuid::NewGuid();
	return Wow::Math::Mix((static_cast<uint64>(G.A) << 32 | G.D) ^ (static_cast<uint64>(G.C) << 13));
}

std::string Utf8(const FString& S) { return std::string(TCHAR_TO_UTF8(*S)); }

constexpr double ProveWithin = 6.0;

}

// ---- The player's own line ---------------------------------------------------------------------

UWowLink::UWowLink()
{
	PrimaryComponentTick.bCanEverTick = false;
	SetIsReplicatedByDefault(true);
}

UWowLink* UWowLink::Mine(const UWorld* World)
{
	const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
	return PC && PC->IsLocalController() ? PC->FindComponentByClass<UWowLink>() : nullptr;
}

void UWowLink::ClientSeat_Implementation(int32 Number, const FString& Secret)
{
	if (UWowOnline* Online = UWowOnline::Get(this))
	{
		Online->SeatGiven(Number, Secret);
	}
}

void UWowLink::ClientProve_Implementation(int32 Number)
{
	UWowOnline* Online = UWowOnline::Get(this);
	const FString Secret = Online ? Online->SeatSecret(Number) : FString();
	ServerProve(Number, Secret);
}

void UWowLink::ServerProve_Implementation(int32 Number, const FString& Secret)
{
	APlayerController* PC = Cast<APlayerController>(GetOwner());
	UWowTogether* T = UWowTogether::Get(this);
	if (PC && T && Secret.Len() <= 128 && Asks.Take(GetWorld()->GetTimeSeconds()))
	{
		T->Prove(PC, Number, Secret);
	}
}

void UWowLink::ClientGoodbye_Implementation(const FString& Key)
{
	if (UWowOnline* Online = UWowOnline::Get(this))
	{
		Online->ToldGoodbye(Key);
	}
}

void UWowLink::ServerSquad_Implementation(const FString& Code)
{
	APlayerController* PC = Cast<APlayerController>(GetOwner());
	UWowTogether* T = UWowTogether::Get(this);
	if (PC && T && Code.Len() <= 32 && Asks.Take(GetWorld()->GetTimeSeconds()))
	{
		T->SetSquad(PC, Code);
	}
}

void UWowLink::ServerSquadHome_Implementation()
{
	UWowTogether* T = UWowTogether::Get(this);
	if (T && Asks.Take(GetWorld()->GetTimeSeconds()))
	{
		T->SquadHome(Cast<APlayerController>(GetOwner()));
	}
}

void UWowLink::ClientSquadHome_Implementation(int32 LeaderId)
{
	if (UWowOnline* O = UWowOnline::Get(this))
	{
		O->LeaderWentHome(LeaderId);
	}
}

void UWowLink::Mute(int32 PlayerId, bool bMute)
{
	if (bMute)
	{
		Muted.Add(PlayerId);
	}
	else
	{
		Muted.Remove(PlayerId);
	}
	ServerMute(PlayerId, bMute);
}

void UWowLink::ServerMute_Implementation(int32 PlayerId, bool bMute)
{
	if (!Asks.Take(GetWorld()->GetTimeSeconds()) || (bMute && Muted.Num() >= 128))
	{
		return;
	}
	if (bMute)
	{
		Muted.Add(PlayerId);
	}
	else
	{
		Muted.Remove(PlayerId);
	}
}

void UWowLink::ServerReport_Implementation(int32 PlayerId, uint8 Reason)
{
	APlayerController* PC = Cast<APlayerController>(GetOwner());
	UWowTogether* T = UWowTogether::Get(this);
	if (PC && T && Reason <= 2 && Asks.Take(GetWorld()->GetTimeSeconds()))
	{
		T->Report(PC, PlayerId, Reason);
	}
}

void UWowLink::ServerTalk_Implementation(uint8 Channel, uint8 Number, const TArray<uint8>& Sound)
{
	APlayerController* PC = Cast<APlayerController>(GetOwner());
	UWowTogether* T = UWowTogether::Get(this);
	if (PC && T && Sound.Num() > 0 && Sound.Num() <= Wow::Talk::Frame && Sounds.Take(GetWorld()->GetTimeSeconds()))
	{
		T->Talk(PC, Channel, Number, Sound);
	}
}

void UWowLink::ClientTalk_Implementation(int32 PlayerId, uint8 Number, const TArray<uint8>& Sound)
{
	UWowOnline* Online = UWowOnline::Get(this);
	if (Online && !Muted.Contains(PlayerId))
	{
		Online->Heard(PlayerId, Number, Sound);
	}
}

// ---- The server ---------------------------------------------------------------------------------

UWowTogether* UWowTogether::Get(const UObject* World)
{
	const UWorld* W = World ? World->GetWorld() : nullptr;
	return W ? W->GetSubsystem<UWowTogether>() : nullptr;
}

void UWowTogether::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	Input = UWowWeaponComponent::OnInputTaken.AddUObject(this, &UWowTogether::InputTaken);
}

void UWowTogether::Deinitialize()
{
	UWowWeaponComponent::OnInputTaken.Remove(Input);
	Super::Deinitialize();
}

AWowGameMode* UWowTogether::Mode() const
{
	return GetWorld() ? GetWorld()->GetAuthGameMode<AWowGameMode>() : nullptr;
}

AWowPlayerState* UWowTogether::StateOf(const AController* Who) const
{
	return Who ? Who->GetPlayerState<AWowPlayerState>() : nullptr;
}

UWowTogether::FGuest* UWowTogether::GuestOf(const AController* Who)
{
	return Guests.FindByPredicate([Who](const FGuest& G) { return Who && G.Who.Get() == Who && !G.bLeft; });
}

void UWowTogether::Opened(const FString& Options, Wow::MatchRules& Rules, bool& bBots)
{
	const int32 Asked = FCString::Atoi(*UGameplayStatics::ParseOption(Options, TEXT("size")));
	if (Asked >= 2)
	{
		Rules.TeamSize = FMath::Clamp((Asked + 1) / 2, 1, 32);
	}
	if (UGameplayStatics::ParseOption(Options, TEXT("bots")).Equals(TEXT("off"), ESearchCase::IgnoreCase))
	{
		bBots = false;
	}
	RoomCode = UTF8_TO_TCHAR(Wow::Online::CleanCode(Utf8(UGameplayStatics::ParseOption(Options, TEXT("code")))).c_str());
	Pool.bMixed = UGameplayStatics::ParseOption(Options, TEXT("mixed")) == TEXT("1");
}

int32 UWowTogether::Size() const
{
	const AWowGameMode* M = Mode();
	const int32 Most = M && M->GameSession ? M->GameSession->MaxPlayers : 16;
	return M && M->Match ? FMath::Min(Most, M->Match->Rules.TeamSize * Wow::TeamMatch::Teams) : Most;
}

int32 UWowTogether::People() const
{
	int32 N = 0;
	for (const FGuest& G : Guests)
	{
		N += !G.bLeft && G.Who.IsValid() ? 1 : 0;
	}
	return N;
}

FString UWowTogether::Refuse(const FString& Options)
{
	const FString Theirs = UGameplayStatics::ParseOption(Options, TEXT("wow_v"));
	if (!Theirs.IsEmpty() && Theirs != UWowOnline::Version())
	{
		return TEXT("online.err_version");
	}
	// (Friends of somebody already here come in as that one did.)
	const FString Squad = UTF8_TO_TCHAR(Wow::Online::CleanCode(Utf8(UGameplayStatics::ParseOption(Options, TEXT("wow_squad")))).c_str());
	const bool bFriend = !Squad.IsEmpty() && Guests.ContainsByPredicate([&Squad](const FGuest& G) { return !G.bLeft && G.Squad == Squad; });
	if (!RoomCode.IsEmpty() && !bFriend)
	{
		const std::string Said = Wow::Online::CleanCode(Utf8(UGameplayStatics::ParseOption(Options, TEXT("code"))));
		if (!Wow::Online::SameSecret(Utf8(RoomCode), Said))
		{
			return TEXT("online.err_room");
		}
	}
	const double Now = GetWorld()->GetTimeSeconds();
	const uint32 Number = static_cast<uint32>(FMath::Max(0, FCString::Atoi(*UGameplayStatics::ParseOption(Options, TEXT("wow_seat")))));
	if (Number != 0 && Seats.Has(Number, Now))
	{
		return FString();  // (whose it is, is asked inside)
	}
	if (People() >= Size())
	{
		return TEXT("online.err_full");
	}
	// Those who play with other controls, unless a friend of theirs is here already.
	Wow::Online::Hand Hand = Wow::Online::Hand::Mouse;
	if (Wow::Online::HandNamed(Utf8(UGameplayStatics::ParseOption(Options, TEXT("wow_hand"))), Hand) && !Pool.Takes(Hand) && !bFriend)
	{
		return TEXT("online.err_controls");
	}
	return FString();
}

void UWowTogether::Came(APlayerController* Who, const FString& Options)
{
	FGuest& G = Guests.AddDefaulted_GetRef();
	G.Who = Who;
	G.Squad = UTF8_TO_TCHAR(Wow::Online::CleanCode(Utf8(UGameplayStatics::ParseOption(Options, TEXT("wow_squad")))).c_str());
	Wow::Online::Hand Hand = Wow::Online::Hand::Mouse;
	if (Wow::Online::HandNamed(Utf8(UGameplayStatics::ParseOption(Options, TEXT("wow_hand"))), Hand))
	{
		G.Hand.Said(Hand);
	}
	Pool.Came(G.Hand.Now());
	const double Now = GetWorld()->GetTimeSeconds();
	const int32 Number = FMath::Max(0, FCString::Atoi(*UGameplayStatics::ParseOption(Options, TEXT("wow_seat"))));
	if (Number > 0 && Seats.Has(static_cast<uint32>(Number), Now))
	{
		G.Claims = Number;
		G.ProveBy = Now + ProveWithin;
	}
	UWowLink* Link = NewObject<UWowLink>(Who, TEXT("WowLink"));
	Link->RegisterComponent();
	G.Link = Link;
	if (!GetWorld()->GetTimerManager().IsTimerActive(Timer))
	{
		GetWorld()->GetTimerManager().SetTimer(Timer, this, &UWowTogether::Settle, 1.f, true);
	}
}

int32 UWowTogether::Join(APlayerController* Who)
{
	AWowGameMode* M = Mode();
	AWowPlayerState* PS = StateOf(Who);
	FGuest* G = GuestOf(Who);
	if (!M || !PS || !M->Match)
	{
		return -1;
	}
	int32 Team = -1;
	if (G)
	{
		std::map<int, std::string> Squads;
		for (const FGuest& Other : Guests)
		{
			const AWowPlayerState* Its = Other.bLeft ? nullptr : StateOf(Other.Who.Get());
			if (Its && Its != PS && !Other.Squad.IsEmpty())
			{
				Squads[Its->MatchId] = Utf8(Other.Squad);
			}
		}
		Team = Wow::Online::TeamFor(Utf8(G->Squad), Squads, M->Match->TeamOf, M->Match->Rules.TeamSize);
		PS->Hand = static_cast<uint8>(G->Hand.Now());
	}
	Team = M->Match->JoinTeam(PS->MatchId, Team);
	NumberSquads();
	if (G && G->Claims > 0)
	{
		G->Link->ClientProve(G->Claims);
	}
	else if (G)
	{
		GiveSeat(*G);
	}
	return Team;
}

void UWowTogether::GiveSeat(FGuest& G)
{
	const AWowPlayerState* PS = StateOf(G.Who.Get());
	if (PS && G.Link.IsValid() && G.Who->GetNetConnection())
	{
		const FString Secret = NewSecret();
		G.Link->ClientSeat(static_cast<int32>(Seats.Give(PS->MatchId, Utf8(Secret), NewRandom())), Secret);
	}
}

void UWowTogether::Left(AController* Who)
{
	FGuest* G = GuestOf(Who);
	const AWowPlayerState* PS = StateOf(Who);
	AWowGameMode* M = Mode();
	if (!G || !PS || !M || !M->Match)
	{
		return;
	}
	G->bLeft = true;
	if (G->Claims > 0)
	{
		return;  // (never proved who it was: nothing of its own to keep)
	}
	FKept K;
	K.Team = M->Match->TeamFor(PS->MatchId);
	K.Round = M->Match->Round;
	const auto Stats = M->Match->PlayerStats.find(PS->MatchId);
	if (Stats != M->Match->PlayerStats.end())
	{
		K.Stats = Stats->second;
	}
	K.Name = PS->GetPlayerName();
	K.Squad = G->Squad;
	const AWowCharacter* S = Who->GetPawn<AWowCharacter>();
	if (S && S->IsAlive() && S->GetWeapon() && S->GetWeapon()->GetLoadout() && S->GetVitals())
	{
		K.bAlive = true;
		K.At = S->GetActorLocation();
		K.Look = Who->GetControlRotation();
		K.Kit = MakeShared<Wow::Loadout>(*S->GetWeapon()->GetLoadout());
		K.Sheet = MakeShared<Wow::Character>(S->GetVitals()->GetSheet());
	}
	Kept.Add(PS->MatchId, MoveTemp(K));
	Seats.Left(PS->MatchId, GetWorld()->GetTimeSeconds());
	NumberSquads();
	UE_LOG(LogWow, Log, TEXT("Online: %s left; the seat is kept for %.0f s"), *PS->GetPlayerName(), Wow::Online::Seats::KeepFor);
}

void UWowTogether::Prove(APlayerController* Who, int32 Number, const FString& Secret)
{
	FGuest* G = GuestOf(Who);
	const double Now = GetWorld()->GetTimeSeconds();
	if (!G || G->Claims <= 0 || G->Claims != Number)
	{
		return;
	}
	const int32 Player = Seats.Claim(static_cast<uint32>(Number), Utf8(Secret), Now);
	if (Player <= 0)
	{
		G->Claims = 0;
		if (People() > Size())
		{
			Kick(Who, TEXT("online.err_full"));
			return;
		}
		GiveSeat(*G);  // (somebody new, then)
		return;
	}
	Restore(*G, Player);
}

void UWowTogether::Restore(FGuest& G, int32 Player)
{
	AWowGameMode* M = Mode();
	APlayerController* PC = G.Who.Get();
	AWowPlayerState* PS = StateOf(PC);
	if (!M || !M->Match || !PS)
	{
		return;
	}
	// Still here on a line the server has not given up yet: that one goes, and leaves what it had.
	const TWeakObjectPtr<AController>* Old = M->ById.Find(Player);
	if (APlayerController* Ghost = Old ? Cast<APlayerController>(Old->Get()) : nullptr; Ghost && Ghost != PC)
	{
		Left(Ghost);
		if (UNetConnection* Line = Ghost->GetNetConnection())
		{
			Line->Close();
		}
		if (APawn* Body = Ghost->GetPawn())
		{
			Body->Destroy();
		}
		Ghost->Destroy();
	}
	FKept K;
	const bool bKept = Kept.RemoveAndCopyValue(Player, K);
	G.Claims = 0;
	// The same player to the match as before: its number, side, score.
	M->Match->Leave(PS->MatchId);
	M->ById.Remove(PS->MatchId);
	PS->MatchId = Player;
	PS->Team = M->Match->JoinTeam(Player, bKept ? K.Team : -1);
	M->ById.Add(Player, PC);
	if (bKept && K.Round == M->Match->Round)
	{
		M->Match->PlayerStats[Player] = K.Stats;
	}
	if (bKept && G.Squad.IsEmpty())
	{
		G.Squad = K.Squad;
	}
	NumberSquads();
	M->BalanceBots();
	AWowCharacter* S = PC->GetPawn<AWowCharacter>();
	if (S && bKept && K.Round == M->Match->Round)
	{
		if (K.bAlive && S->GetWeapon() && S->GetWeapon()->GetLoadout() && S->GetVitals())
		{
			// Where it stood, as it was, with what it carried.
			S->SetActorLocation(K.At, false, nullptr, ETeleportType::TeleportPhysics);
			PC->SetControlRotation(K.Look);
			PC->ClientSetRotation(K.Look);
			S->GetVitals()->SetCharacter(*K.Sheet);
			*S->GetWeapon()->GetLoadout() = *K.Kit;
			S->GetWeapon()->Changed();
		}
		else if (!M->CanRespawn(PC))
		{
			PC->UnPossess();
			S->Destroy();  // (it had fallen, in a mode where nobody comes back)
		}
		else
		{
			M->Respawn(PC);
		}
	}
	else if (S)
	{
		M->Respawn(PC);  // (at its own side's start)
	}
	M->SyncState();
	// A new secret for the next time (the old one has been over the line once).
	Seats.Free(Player);
	GiveSeat(G);
	UE_LOG(LogWow, Log, TEXT("Online: %s is back in the seat it left"), *PS->GetPlayerName());
}

void UWowTogether::NumberSquads()
{
	for (const FGuest& G : Guests)
	{
		AWowPlayerState* PS = G.bLeft ? nullptr : StateOf(G.Who.Get());
		if (PS)
		{
			PS->SquadNo = G.Squad.IsEmpty() ? 0 : static_cast<uint8>(FMath::Min(255, SquadCodes.AddUnique(G.Squad) + 1));
		}
	}
}

void UWowTogether::SetSquad(APlayerController* Who, const FString& Code)
{
	if (FGuest* G = GuestOf(Who))
	{
		G->Squad = UTF8_TO_TCHAR(Wow::Online::CleanCode(Utf8(Code)).c_str());
		NumberSquads();
	}
}

void UWowTogether::Settle()
{
	const double Now = GetWorld()->GetTimeSeconds();
	for (const int Player : Seats.Expired(Now))
	{
		Kept.Remove(Player);
	}
	for (int32 I = Guests.Num() - 1; I >= 0; --I)
	{
		if (Guests[I].bLeft || !Guests[I].Who.IsValid())
		{
			Guests.RemoveAt(I);
			continue;
		}
		if (Guests[I].Claims > 0 && Now > Guests[I].ProveBy)
		{
			Prove(Guests[I].Who.Get(), Guests[I].Claims, FString());  // (no answer: no proof)
		}
	}
	// What each really plays with, for the others to see and the pool to hold.
	for (int32 I = Guests.Num() - 1; I >= 0; --I)
	{
		FGuest& G = Guests[I];
		AWowPlayerState* PS = StateOf(G.Who.Get());
		if (!PS)
		{
			continue;
		}
		const Wow::Online::Hand Hand = G.Hand.Now();
		PS->Hand = static_cast<uint8>(Hand);
		const bool bFriend = !G.Squad.IsEmpty() && Guests.ContainsByPredicate([&G](const FGuest& O) { return &O != &G && O.Squad == G.Squad; });
		if (!Pool.Takes(Hand) && !bFriend && G.Who->GetNetConnection() && Hand > Pool.Kind)
		{
			Kick(G.Who.Get(), TEXT("online.err_controls"));
		}
	}
	if (People() == 0)
	{
		Pool.bSet = false;
	}
}

void UWowTogether::InputTaken(AWowCharacter* Who, float Turn, uint8 Hand)
{
	if (!Who || Who->GetWorld() != GetWorld())
	{
		return;
	}
	if (FGuest* G = GuestOf(Who->GetController()))
	{
		G->Hand.Said(static_cast<Wow::Online::Hand>(FMath::Min<uint8>(Hand, 2)));
		G->Hand.Turned(Turn, 1.0 / AWowCharacter::PoseRate, GetWorld()->GetTimeSeconds());
	}
}

void UWowTogether::SquadHome(APlayerController* By)
{
	const FGuest* Leader = GuestOf(By);
	const AWowPlayerState* PS = StateOf(By);
	if (!Leader || !PS || Leader->Squad.IsEmpty())
	{
		return;
	}
	for (const FGuest& G : Guests)
	{
		// (Whether it was their leader who said so, each one's own device knows.)
		if (&G != Leader && !G.bLeft && G.Squad == Leader->Squad && G.Link.IsValid())
		{
			G.Link->ClientSquadHome(PS->GetPlayerId());
		}
	}
}

void UWowTogether::Report(APlayerController* By, int32 PlayerId, uint8 Reason)
{
	AWowPlayerState* Mine = StateOf(By);
	AWowPlayerState* Its = nullptr;
	for (const FGuest& G : Guests)
	{
		AWowPlayerState* PS = G.bLeft ? nullptr : StateOf(G.Who.Get());
		Its = PS && PS->GetPlayerId() == PlayerId ? PS : Its;
	}
	if (!Mine || !Its || Mine == Its)
	{
		return;
	}
	const uint64 Pair = static_cast<uint64>(static_cast<uint32>(Mine->GetPlayerId())) << 32 | static_cast<uint32>(PlayerId);
	bool bAgain = false;
	Reported.Add(Pair, &bAgain);
	if (!bAgain)
	{
		static const TCHAR* Why[] = {TEXT("voice"), TEXT("cheating"), TEXT("other")};
		UE_LOG(LogWow, Log, TEXT("Online: %s reported %s: %s"), *Mine->GetPlayerName(), *Its->GetPlayerName(), Why[Reason]);
		OnReported.Broadcast(Mine, Its, Reason);
	}
}

void UWowTogether::Talk(APlayerController* By, uint8 Channel, uint8 Number, const TArray<uint8>& Sound)
{
	const AWowPlayerState* Mine = StateOf(By);
	if (!Mine)
	{
		return;
	}
	std::vector<Wow::Talk::Ear> Ears;
	TArray<UWowLink*> Links;
	for (const FGuest& G : Guests)
	{
		const AWowPlayerState* PS = G.bLeft ? nullptr : StateOf(G.Who.Get());
		if (PS && G.Link.IsValid())
		{
			Ears.push_back({PS->GetPlayerId(), PS->Team, PS->SquadNo, G.Link->Muted.Contains(Mine->GetPlayerId())});
			Links.Add(G.Link.Get());
		}
	}
	const Wow::Talk::Ear Mouth{Mine->GetPlayerId(), Mine->Team, Mine->SquadNo, false};
	for (int32 I = 0; I < Links.Num(); ++I)
	{
		if (Wow::Talk::Hears(Mouth, static_cast<Wow::Talk::Channel>(FMath::Min<uint8>(Channel, 2)), Ears[static_cast<std::size_t>(I)]))
		{
			Links[I]->ClientTalk(Mine->GetPlayerId(), Number, Sound);
		}
	}
}

int32 UWowTogether::SayGoodbye(const FString& Key)
{
	int32 N = 0;
	for (const FGuest& G : Guests)
	{
		if (!G.bLeft && G.Link.IsValid() && G.Who.IsValid() && G.Who->GetNetConnection())
		{
			G.Link->ClientGoodbye(Key);
			++N;
		}
	}
	return N;
}

void UWowTogether::Kick(APlayerController* Who, const FString& Key)
{
	FGuest* G = GuestOf(Who);
	const AWowPlayerState* PS = StateOf(Who);
	if (!G || !PS || !Who->GetNetConnection())
	{
		return;
	}
	UE_LOG(LogWow, Log, TEXT("Online: %s is put out (%s)"), *PS->GetPlayerName(), *Key);
	if (G->Link.IsValid())
	{
		G->Link->ClientGoodbye(Key);
	}
	G->Claims = 1;  // (nothing is kept for them)
	Seats.Free(PS->MatchId);
	// A moment for the word to get there, then the line is closed.
	FTimerHandle Later;
	TWeakObjectPtr<APlayerController> Weak(Who);
	GetWorld()->GetTimerManager().SetTimer(Later, FTimerDelegate::CreateWeakLambda(this, [Weak]() {
		if (APlayerController* PC = Weak.Get(); PC && PC->GetNetConnection())
		{
			PC->GetNetConnection()->Close();
		}
	}), 0.5f, false);
}
