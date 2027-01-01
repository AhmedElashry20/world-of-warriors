#include "Online/WowStore.h"

#include "Engine/GameInstance.h"
#include "Engine/World.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Misc/CommandLine.h"
#include "Misc/Paths.h"
#include "UI/WowStyle.h"
#include "WorldOfWarriors.h"

namespace
{
	std::string Read(const FString& Path)
	{
		FString Text;
		FFileHelper::LoadFileToString(Text, *Path);
		return std::string(TCHAR_TO_UTF8(*Text));
	}

	FText Called(const std::string& Key) { return WowUi::Str(UTF8_TO_TCHAR(Key.c_str())); }
}

UWowStore* UWowStore::Of(const UObject* Where)
{
	const UWorld* World = Where ? Where->GetWorld() : nullptr;
	const UGameInstance* Game = World ? World->GetGameInstance() : nullptr;
	return Game ? Game->GetSubsystem<UWowStore>() : nullptr;
}

const Wow::Store::Catalog& UWowStore::Goods()
{
	static const Wow::Store::Catalog All = []() {
		const FString Folder = FPaths::ProjectContentDir() / TEXT("Data/Store");
		Wow::Store::Wardrobe Wear;
		Wow::Store::Catalog New;
		std::string Why;
		int Dropped = 0;
		if (!Wow::Store::ReadWardrobe(Read(Folder / TEXT("wardrobe.json")), Wear, &Why) || !Wow::Store::ReadCatalog(Read(Folder / TEXT("store.json")), Wear, New, &Dropped, &Why))
		{
			UE_LOG(LogWow, Error, TEXT("The store's files are not as they should be: %s"), UTF8_TO_TCHAR(Why.c_str()));
		}
		UE_CLOG(Dropped > 0, LogWow, Warning, TEXT("%d of the store's entries cannot be used"), Dropped);
		return New;
	}();
	return All;
}

bool UWowStore::ShouldCreateSubsystem(UObject* Outer) const
{
	return !IsRunningDedicatedServer() && Super::ShouldCreateSubsystem(Outer);
}

FString UWowStore::File()
{
	// (-WowStore=<name>: a file of its own, so that a test never touches the player's.)
	FString Name = TEXT("Mine");
	FParse::Value(FCommandLine::Get(), TEXT("WowStore="), Name);
	return FPaths::ProjectSavedDir() / TEXT("Store") / FPaths::MakeValidFileName(Name) + TEXT(".json");
}

void UWowStore::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	const FString Path = File();
	FString Text;
	if (!FFileHelper::LoadFileToString(Text, *Path) && IFileManager::Get().FileExists(*(Path + TEXT(".old"))))
	{
		FFileHelper::LoadFileToString(Text, *(Path + TEXT(".old")));
	}
	State = Wow::Store::Load(TCHAR_TO_UTF8(*Text), Goods());
	// (Levels reached before there were any to be paid for.)
	if (!Wow::Store::Settle(State, Goods()).empty())
	{
		Keep();
	}
}

void UWowStore::Keep()
{
	const FString Path = File(), New = Path + TEXT(".new"), Old = Path + TEXT(".old");
	IFileManager& Disk = IFileManager::Get();
	// Written beside it, then put in its place: a game that stops in the middle loses nothing.
	if (FFileHelper::SaveStringToFile(UTF8_TO_TCHAR(Wow::Store::Save(State).c_str()), *New, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM))
	{
		if (Disk.FileExists(*Path))
		{
			Disk.Move(*Old, *Path, true);
		}
		if (!Disk.Move(*Path, *New, true))
		{
			UE_LOG(LogWow, Warning, TEXT("What the player has could not be kept in %s"), *Path);
		}
	}
	else
	{
		UE_LOG(LogWow, Warning, TEXT("What the player has could not be written to %s"), *New);
	}
	OnChanged.Broadcast();
}

bool UWowStore::Buy(const std::string& Id)
{
	if (!Wow::Store::Buy(State, Goods(), Id))
	{
		return false;
	}
	Keep();
	return true;
}

bool UWowStore::Wear(const std::string& Slot, const std::string& Choice)
{
	if (!Wow::Store::CanWear(State, Goods(), Slot, Choice))
	{
		return false;
	}
	State.Worn[Slot] = Choice;
	State.Worn = Wow::Store::Wearable(State, Goods(), State.Worn);
	Keep();
	return true;
}

bool UWowStore::WearSet(const std::string& Name)
{
	const Wow::Store::Wardrobe::Set* Set = Wardrobe().SetOf(Name);
	if (!Set || !Wow::Store::CanWearSet(State, Goods(), Name))
	{
		return false;
	}
	Wow::Store::Outfit New = Set->Pieces;
	for (const char* Kept : {"gun", "chute"})
	{
		const auto Has = State.Worn.find(Kept);
		if (Has != State.Worn.end())
		{
			New[Kept] = Has->second;
		}
	}
	State.Worn = Wow::Store::Wearable(State, Goods(), New);
	Keep();
	return true;
}

bool UWowStore::WearGrant(const std::string& Grant)
{
	const std::size_t At = Grant.find(':');
	if (At == std::string::npos)
	{
		return false;
	}
	const std::string Slot = Grant.substr(0, At), Name = Grant.substr(At + 1);
	return Slot == "set" ? WearSet(Name) : Wear(Slot, Name);
}

bool UWowStore::IsWorn(const std::string& Grant) const
{
	const std::vector<std::string> All = Goods().Pieces(Grant);
	int32 Pieces = 0;
	for (const std::string& P : All)
	{
		const std::size_t At = P.find(':');
		const std::string Slot = P.substr(0, At);
		if (Slot == "set")
		{
			continue;
		}
		const auto Has = State.Worn.find(Slot);
		if (Has == State.Worn.end() || Has->second != P.substr(At + 1))
		{
			return false;
		}
		++Pieces;
	}
	return Pieces > 0;
}

void UWowStore::AimFor(const std::string& Id)
{
	State.Goal = State.Goal == Id || !Goods().Find(Id) ? std::string() : Id;
	Keep();
}

bool UWowStore::Take(bool bPaid, int32 Tier)
{
	if (!Wow::Store::Take(State, Goods(), bPaid, Tier))
	{
		return false;
	}
	Keep();
	return true;
}

bool UWowStore::OpenPaid()
{
	if (!Wow::Store::OpenPaid(State, Goods()))
	{
		return false;
	}
	Keep();
	return true;
}

TArray<uint8> UWowStore::Wire() const
{
	const std::vector<unsigned char> All = Wardrobe().Pack(State.Worn);
	return TArray<uint8>(All.data(), static_cast<int32>(All.size()));
}

void UWowStore::MatchOver(const FString& Match, int32 Xp)
{
	const Wow::Store::Pay Pay = Wow::Store::TakeMatch(State, Goods(), TCHAR_TO_UTF8(*Match), FMath::Clamp(Xp, 0, 10000));
	if (!Pay.bPaid)
	{
		return;
	}
	Gain.Pay = Pay;
	Gain.Levels = Wow::Store::Settle(State, Goods());
	Keep();
	UE_LOG(LogWow, Display, TEXT("The match gave %d experience and %d stars; level %d"), Pay.PassXp, Pay.Stars, Level());
}

FText UWowStore::NameOf(const std::string& Grant)
{
	const std::size_t At = Grant.find(':');
	if (At == std::string::npos)
	{
		return FText::GetEmpty();
	}
	const std::string Slot = Grant.substr(0, At), Name = Grant.substr(At + 1);
	if (Slot == "set")
	{
		return Called("wardrobe.set_" + Name);
	}
	const Wow::Store::Wardrobe::Choice* C = Wardrobe().Find(Slot, Name);
	return WowUi::Fill(C && !C->City.empty() ? TEXT("shop.city_piece") : TEXT("shop.piece"), {{TEXT("piece"), Called("wardrobe.c_" + Name)}, {TEXT("slot"), Called("wardrobe.slot_" + Slot)}});
}
