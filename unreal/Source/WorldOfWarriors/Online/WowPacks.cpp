#include "Online/WowPacks.h"

#include "Async/Async.h"
#include "Dom/JsonObject.h"
#include "Engine/GameInstance.h"
#include "Engine/World.h"
#include "Game/WowMenuMode.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformFileManager.h"
#include "HAL/PlatformMisc.h"
#include "HAL/PlatformProperties.h"
#include "HttpModule.h"
#include "IPlatformFilePak.h"
#include "Interfaces/IHttpRequest.h"
#include "Interfaces/IHttpResponse.h"
#include "Misc/CoreDelegates.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "UI/WowStyle.h"
#include "WorldOfWarriors.h"

namespace
{

// Over the game's own packs: a city's content is in its pack alone, so nothing of the game is ever replaced.
constexpr int32 Order = 4;
constexpr TCHAR Part[] = TEXT(".part");

// This build and the cities it was packed without.
struct FOwnBuild
{
	FString Id;
	TSet<FName> LeftOut;
};

const FOwnBuild& OwnBuild()
{
	static const FOwnBuild Own = []() {
		FOwnBuild B;
		FString Text;
		TSharedPtr<FJsonObject> O;
		const TArray<TSharedPtr<FJsonValue>>* Cities = nullptr;
		// (Of a packed game only: the editor and what it starts have every city.)
		if (FPlatformProperties::RequiresCookedData() && FFileHelper::LoadFileToString(Text, *(FPaths::ProjectContentDir() / TEXT("Data/Packs/build.json"))) && FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), O) && O.IsValid()
			&& O->TryGetStringField(TEXT("build"), B.Id) && O->TryGetArrayField(TEXT("left_out"), Cities))
		{
			for (const TSharedPtr<FJsonValue>& V : *Cities)
			{
				B.LeftOut.Add(FName(*V->AsString()));
			}
		}
		return B;
	}();
	return Own;
}

FString Wide(const std::string& S) { return UTF8_TO_TCHAR(S.c_str()); }

// As a player reads it.
FText Sized(int64 Bytes)
{
	const double Mega = static_cast<double>(Bytes) / (1024.0 * 1024.0);
	FNumberFormattingOptions One;
	One.MaximumFractionalDigits = 1;
	return Mega < 1000.0 ? FText::Format(WowUi::Str(TEXT("packs.mega")), FText::AsNumber(FMath::Max(1, FMath::RoundToInt(Mega)))) : FText::Format(WowUi::Str(TEXT("packs.giga")), FText::AsNumber(Mega / 1024.0, &One));
}
std::string Utf8(const FString& S) { return std::string(TCHAR_TO_UTF8(*S)); }

int64 SizeOnDisk(const FString& File)
{
	return FMath::Max<int64>(0, IFileManager::Get().FileSize(*File));
}

bool WriteOn(const FString& File, int64 At, const TArray<uint8>& Bytes)
{
	const TUniquePtr<IFileHandle> H(FPlatformFileManager::Get().GetPlatformFile().OpenWrite(*File, At > 0, true));
	return H && H->Seek(At) && H->Write(Bytes.GetData(), Bytes.Num()) && H->Truncate(At + Bytes.Num()) && H->Flush();
}

bool SumFits(const FString& File, const std::string& Sum)
{
	const TUniquePtr<IFileHandle> H(FPlatformFileManager::Get().GetPlatformFile().OpenRead(*File));
	if (!H)
	{
		return false;
	}
	Wow::Packs::Sha256 S;
	TArray<uint8> Some;
	Some.SetNumUninitialized(1 << 20);
	for (int64 Left = H->Size(); Left > 0;)
	{
		const int64 Take = FMath::Min<int64>(Left, Some.Num());
		if (!H->Read(Some.GetData(), Take))
		{
			return false;
		}
		S.Add(Some.GetData(), static_cast<std::size_t>(Take));
		Left -= Take;
	}
	return S.Hex() == Sum;
}

}

// ---------------------------------------------------------------- What there is

UWowPacks* UWowPacks::Of(const UObject* Where)
{
	const UWorld* World = Where ? Where->GetWorld() : nullptr;
	return World && World->GetGameInstance() ? World->GetGameInstance()->GetSubsystem<UWowPacks>() : nullptr;
}

const TSet<FName>& UWowPacks::LeftOut()
{
	return OwnBuild().LeftOut;
}

bool UWowPacks::ShouldCreateSubsystem(UObject* Outer) const
{
	return !IsRunningDedicatedServer() && Super::ShouldCreateSubsystem(Outer);
}

UWorld* UWowPacks::GetTickableGameObjectWorld() const
{
	return GetGameInstance() ? GetGameInstance()->GetWorld() : nullptr;
}

void UWowPacks::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	if (LeftOut().IsEmpty())
	{
		return;
	}
	FString At = FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_PACKS_URL"));
	At = At.IsEmpty() ? Url : At;
	At.TrimStartAndEndInline();
	At.RemoveFromEnd(TEXT("/"));
	// What is mounted comes over https, or from this very machine (a trial).
	const bool bOwn = At.StartsWith(TEXT("http://127.0.0.1:")) || At.StartsWith(TEXT("http://localhost:"));
	if (!At.IsEmpty() && !At.StartsWith(TEXT("https://")) && !bOwn)
	{
		UE_LOG(LogWow, Error, TEXT("Packs: %s is not https: no city is fetched"), *At);
		At.Reset();
	}
	Base = At.IsEmpty() ? FString() : At / OwnBuild().Id / FPlatformProperties::IniPlatformName();
	const FString All = FPaths::ConvertRelativePathToFull(FPaths::ProjectPersistentDownloadDir() / TEXT("Packs"));
	Root = All / OwnBuild().Id;
	// Another build's packs do not fit this one.
	TArray<FString> Builds;
	IFileManager::Get().FindFiles(Builds, *(All / TEXT("*")), false, true);
	for (const FString& B : Builds)
	{
		if (B != OwnBuild().Id)
		{
			UE_LOG(LogWow, Log, TEXT("Packs: those of build %s are taken away"), *B);
			IFileManager::Get().DeleteDirectory(*(All / B), false, true);
		}
	}
	for (const FName City : LeftOut())
	{
		Cities.Add(City);
		Mount(City);
		Count(City);
	}
	UE_LOG(LogWow, Log, TEXT("Packs: build %s, %d cities left out, %s"), *OwnBuild().Id, LeftOut().Num(), Base.IsEmpty() ? TEXT("no file server set") : *Base);
}

void UWowPacks::Deinitialize()
{
	if (Request)
	{
		Request->OnProcessRequestComplete().Unbind();
		Request->CancelRequest();
		Request.Reset();
	}
	if (Done.IsValid())
	{
		Done.Wait();
	}
	Super::Deinitialize();
}

const Wow::Packs::Pack* UWowPacks::PackOf(FName City) const
{
	return bKnown ? Known.Of(Utf8(City.ToString())) : nullptr;
}

FString UWowPacks::Folder(FName City) const
{
	return Root / City.ToString();
}

EWowPack UWowPacks::StateOf(FName City) const
{
	const FCity* C = Cities.Find(City);
	if (!C || C->bMounted)
	{
		return EWowPack::Here;
	}
	const int32 At = Queue.Find(City);
	if (At == 0)
	{
		return Work == EWork::Summing ? EWowPack::Checking : EWowPack::Coming;
	}
	return At > 0 ? EWowPack::Waiting : C->Trouble != ETrouble::None ? EWowPack::Failed : C->Have > 0 ? EWowPack::Paused : EWowPack::Absent;
}

int64 UWowPacks::BytesOf(FName City) const
{
	const Wow::Packs::Pack* P = PackOf(City);
	return P ? P->Bytes() : 0;
}

float UWowPacks::ShareOf(FName City) const
{
	const FCity* C = Cities.Find(City);
	const int64 Whole = BytesOf(City);
	return !C || C->bMounted ? 1.f : Whole > 0 ? FMath::Clamp(static_cast<float>(static_cast<double>(C->Have) / static_cast<double>(Whole)), 0.f, 1.f) : 0.f;
}

FText UWowPacks::WordsOf(FName City) const
{
	const EWowPack S = StateOf(City);
	if (S == EWowPack::Here)
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments A;
	const double Mega = static_cast<double>(BytesOf(City)) / (1024.0 * 1024.0);
	A.Add(TEXT("size"), Mega < 1.0 ? FText::GetEmpty() : Sized(BytesOf(City)));
	A.Add(TEXT("p"), FText::AsNumber(FMath::FloorToInt(ShareOf(City) * 100.f)));
	const TCHAR* Key = TEXT("packs.absent");
	switch (S)
	{
	case EWowPack::Absent: Key = Base.IsEmpty() ? TEXT("packs.off") : Mega < 1.0 ? TEXT("packs.absent_unknown") : TEXT("packs.absent"); break;
	case EWowPack::Waiting: Key = TEXT("packs.waiting"); break;
	case EWowPack::Coming: Key = !MayFetch() ? TEXT("packs.later") : Failed > 0 ? TEXT("packs.again") : TEXT("packs.coming"); break;
	case EWowPack::Paused: Key = TEXT("packs.paused"); break;
	case EWowPack::Checking: Key = TEXT("packs.checking"); break;
	default:
		switch (Cities.Find(City)->Trouble)
		{
		case ETrouble::Room: Key = TEXT("packs.no_room"); break;
		case ETrouble::Old: Key = TEXT("packs.old"); break;
		case ETrouble::Off: Key = TEXT("packs.off"); break;
		case ETrouble::Broken: Key = TEXT("packs.broken"); break;
		default: Key = TEXT("packs.no_line"); break;
		}
	}
	return FText::Format(WowUi::Str(Key), A);
}

// ---------------------------------------------------------------- What the player asks for

void UWowPacks::Fetch(FName City)
{
	FCity* C = Cities.Find(City);
	if (!C || C->bMounted || Queue.Contains(City))
	{
		return;
	}
	C->Trouble = Base.IsEmpty() ? ETrouble::Off : ETrouble::None;
	if (Base.IsEmpty())
	{
		return;
	}
	Queue.Add(City);
	if (Queue.Num() == 1)
	{
		Failed = 0;
		Wrong = 0;
		TryAt = 0.0;
	}
	UE_LOG(LogWow, Log, TEXT("Packs: %s asked for"), *City.ToString());
}

void UWowPacks::Pause(FName City)
{
	// (The disk ends what it is at: a block more or less.)
	if (Queue.Num() > 0 && Queue[0] == City && Request)
	{
		Request->OnProcessRequestComplete().Unbind();
		Request->CancelRequest();
		Request.Reset();
	}
	Queue.Remove(City);
	Failed = 0;
	Wrong = 0;
}

void UWowPacks::Press(FName City)
{
	const EWowPack S = StateOf(City);
	if (S == EWowPack::Coming || S == EWowPack::Waiting)
	{
		Pause(City);
	}
	else if (S != EWowPack::Here && S != EWowPack::Checking)
	{
		Fetch(City);
	}
}

bool UWowPacks::MayRemove(FName City) const
{
	const FCity* C = Cities.Find(City);
	const UWorld* World = GetTickableGameObjectWorld();
	return C && C->Have > 0 && World && Work == EWork::None && World->GetMapName() != City.ToString();
}

FText UWowPacks::SizeHere(FName City) const
{
	const FCity* C = Cities.Find(City);
	return Sized(C ? C->Have : 0);
}

bool UWowPacks::Remove(FName City)
{
	if (!MayRemove(City))
	{
		return false;
	}
	FCity* C = Cities.Find(City);
	Pause(City);
	if (C->bMounted)
	{
		TArray<FString> Paks;
		IFileManager::Get().FindFiles(Paks, *(Folder(City) / TEXT("*.pak")), true, false);
		for (const FString& P : Paks)
		{
			if (!FCoreDelegates::OnUnmountPak.IsBound() || !FCoreDelegates::OnUnmountPak.Execute(Folder(City) / P))
			{
				return false;
			}
		}
		C->bMounted = false;
	}
	const bool bGone = IFileManager::Get().DeleteDirectory(*Folder(City), false, true);
	C->Trouble = ETrouble::None;
	Count(City);
	UE_LOG(LogWow, Log, TEXT("Packs: %s taken away%s"), *City.ToString(), bGone ? TEXT("") : TEXT(" (not all of it)"));
	return bGone;
}

// ---------------------------------------------------------------- The fetching

bool UWowPacks::MayFetch() const
{
	// (A match with others has the line to itself.)
	const UWorld* World = GetTickableGameObjectWorld();
	return World && World->GetNetMode() == NM_Standalone;
}

void UWowPacks::Count(FName City)
{
	FCity* C = Cities.Find(City);
	TArray<FString> Files;
	IFileManager::Get().FindFiles(Files, *(Folder(City) / TEXT("*")), true, false);
	C->Have = 0;
	for (const FString& F : Files)
	{
		C->Have += SizeOnDisk(Folder(City) / F);
	}
}

void UWowPacks::Stumble(ETrouble Why)
{
	const double Rest = Wow::Packs::Wait(++Failed);
	if (Rest < 0.0)
	{
		GiveUp(Queue[0], Why);
		return;
	}
	TryAt = FPlatformTime::Seconds() + Rest;
}

void UWowPacks::GiveUp(FName City, ETrouble Why)
{
	UE_LOG(LogWow, Warning, TEXT("Packs: %s is not fetched (%d)"), *City.ToString(), static_cast<int32>(Why));
	Cities.Find(City)->Trouble = Why;
	Queue.Remove(City);
	Failed = 0;
	Wrong = 0;
	TryAt = 0.0;
}

void UWowPacks::AskForList()
{
	bAsking = true;
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = FHttpModule::Get().CreateRequest();
	R->SetVerb(TEXT("GET"));
	R->SetURL(Base / TEXT("packs.json"));
	R->SetTimeout(15.f);
	R->OnProcessRequestComplete().BindWeakLambda(this, [this](FHttpRequestPtr, FHttpResponsePtr Reply, bool bCame) {
		const bool bReply = bCame && Reply.IsValid();
		OnList(bReply, bReply ? Reply->GetResponseCode() : 0, bReply ? Reply->GetContentAsString() : FString());
	});
	R->ProcessRequest();
}

void UWowPacks::OnList(bool bCame, int32 Code, const FString& Text)
{
	bAsking = false;
	std::string Why;
	if (!bCame || Code != 200 || !Wow::Packs::Read(Utf8(Text), Known, &Why))
	{
		UE_LOG(LogWow, Warning, TEXT("Packs: no list (%d) %s"), Code, *Wide(Why));
		TryAt = FPlatformTime::Seconds() + 15.0;
		if (Queue.Num() > 0)
		{
			// (A build that is no longer on the server has to be brought up to date.)
			if (Code == 404 || Code == 410)
			{
				GiveUp(Queue[0], ETrouble::Old);
			}
			else
			{
				Stumble(ETrouble::Line);
			}
		}
		return;
	}
	bKnown = Wide(Known.Build) == OwnBuild().Id;
	Failed = 0;
	TryAt = 0.0;
	UE_LOG(LogWow, Log, TEXT("Packs: the list is here, %d cities%s"), static_cast<int32>(Known.All.size()), bKnown ? TEXT("") : TEXT(", of another build"));
	if (!bKnown)
	{
		TryAt = TNumericLimits<double>::Max();
		for (const FName City : TArray<FName>(Queue))
		{
			GiveUp(City, ETrouble::Old);
		}
		TryAt = TNumericLimits<double>::Max();
	}
}

void UWowPacks::Tick(float DeltaTime)
{
	// The disk's work, ended.
	if (Work != EWork::None)
	{
		if (!Done.IsReady())
		{
			return;
		}
		const bool bWell = Done.Get();
		const EWork Was = Work;
		Work = EWork::None;
		Done = TFuture<bool>();
		if (Was == EWork::Summing)
		{
			if (bWell)
			{
				IFileManager::Get().Move(*WorkFile, *(WorkFile + Part), true, true);
			}
			else
			{
				UE_LOG(LogWow, Warning, TEXT("Packs: %s is not what it should be: once more"), *FPaths::GetCleanFilename(WorkFile));
				IFileManager::Get().Delete(*(WorkFile + Part), false, true);
			}
		}
		Count(WorkCity);
		// (He may have stopped it meanwhile.)
		if (Queue.Num() > 0 && Queue[0] == WorkCity)
		{
			if (bWell)
			{
				Failed = Was == EWork::Writing ? 0 : Failed;
				Wrong = Was == EWork::Summing ? 0 : Wrong;
			}
			else if (Was == EWork::Summing)
			{
				// (What came twice and is wrong twice is not this build's. Counted by itself: each piece that comes
				// well puts Failed back to none, and a bad file would be fetched for ever, at the player's cost.)
				if (++Wrong >= 2)
				{
					GiveUp(Queue[0], ETrouble::Broken);
				}
			}
			else
			{
				GiveUp(Queue[0], ETrouble::Room);
			}
		}
		return;
	}
	if (Request || bAsking || Base.IsEmpty() || FPlatformTime::Seconds() < TryAt || !MayFetch())
	{
		return;
	}
	if (!bKnown)
	{
		// (Also with nothing asked for: the menu says how large each is.)
		AskForList();
		return;
	}
	if (Queue.Num() > 0)
	{
		Step(Queue[0]);
	}
}

void UWowPacks::Step(FName City)
{
	const Wow::Packs::Pack* P = PackOf(City);
	if (!P)
	{
		GiveUp(City, ETrouble::Off);
		return;
	}
	const FString In = Folder(City);
	for (const Wow::Packs::File& F : P->Files)
	{
		const FString File = In / Wide(F.Name);
		if (SizeOnDisk(File) == F.Bytes)
		{
			continue;   // (only what was found right has its own name)
		}
		const int64 Have = SizeOnDisk(File + Part);
		if (Have == F.Bytes)
		{
			Work = EWork::Summing;
			WorkFile = File;
			WorkCity = City;
			Done = Async(EAsyncExecution::ThreadPool, [File, Sum = F.Sha]() { return SumFits(File + Part, Sum); });
			return;
		}
		uint64 Disk = 0, Free = 0;
		IFileManager::Get().MakeDirectory(*In, true);
		if (FPlatformMisc::GetDiskTotalAndFreeSpace(In, Disk, Free) && !Wow::Packs::HasRoom(static_cast<int64>(Free), P->Bytes() - Cities.Find(City)->Have))
		{
			GiveUp(City, ETrouble::Room);
			return;
		}
		Ask(City, F, Have);
		return;
	}
	// All of it is here.
	Queue.Remove(City);
	if (!Mount(City))
	{
		Cities.Find(City)->Trouble = ETrouble::Broken;
	}
}

void UWowPacks::Ask(FName City, const Wow::Packs::File& File, int64 Have)
{
	const Wow::Packs::Span Span = Wow::Packs::Next(Have, File.Bytes);
	const FString To = Folder(City) / Wide(File.Name) + Part;
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = FHttpModule::Get().CreateRequest();
	Request = R;
	R->SetVerb(TEXT("GET"));
	R->SetURL(Base / Wide(File.Name));
	R->SetHeader(TEXT("Range"), FString::Printf(TEXT("bytes=%lld-%lld"), static_cast<long long>(Span.From), static_cast<long long>(Span.To)));
	// (As it is: a server that packs it once more would change what the bytes are counted by.)
	R->SetHeader(TEXT("Accept-Encoding"), TEXT("identity"));
	R->SetTimeout(180.f);
	R->OnProcessRequestComplete().BindWeakLambda(this, [this, City, Span, To, Whole = File.Bytes](FHttpRequestPtr, FHttpResponsePtr Reply, bool bCame) {
		Request.Reset();
		const int32 Code = bCame && Reply.IsValid() ? Reply->GetResponseCode() : 0;
		if (Queue.IsEmpty() || Queue[0] != City)
		{
			return;
		}
		if (Code == 0 || !Wow::Packs::Fits(Span, Whole, Code, Utf8(Reply->GetHeader(TEXT("Content-Range"))), Reply->GetContent().Num()))
		{
			UE_LOG(LogWow, Warning, TEXT("Packs: %s at %lld: the server answered %d"), *FPaths::GetBaseFilename(To), static_cast<long long>(Span.From), Code);
			Stumble(ETrouble::Line);
			return;
		}
		Work = EWork::Writing;
		WorkFile = To;
		WorkCity = City;
		Done = Async(EAsyncExecution::ThreadPool, [To, At = Span.From, Bytes = Reply->GetContent()]() { return WriteOn(To, At, Bytes); });
	});
	R->ProcessRequest();
}

bool UWowPacks::Mount(FName City)
{
	FCity* C = Cities.Find(City);
	TArray<FString> Paks;
	IFileManager::Get().FindFiles(Paks, *(Folder(City) / TEXT("*.pak")), true, false);
	if (Paks.Num() != 1 || C->bMounted)
	{
		return C->bMounted;
	}
	const FString Pak = Folder(City) / Paks[0];
	if (!FPaths::FileExists(FPaths::ChangeExtension(Pak, TEXT("utoc"))) || !FPaths::FileExists(FPaths::ChangeExtension(Pak, TEXT("ucas"))))
	{
		return false;
	}
	const double From = FPlatformTime::Seconds();
	C->bMounted = FCoreDelegates::MountPak.IsBound() && FCoreDelegates::MountPak.Execute(Pak, Order) != nullptr && FPackageName::DoesPackageExist(TEXT("/Game/Maps/") + City.ToString());
	UE_LOG(LogWow, Log, TEXT("Packs: %s %s (%.0f ms)"), *City.ToString(), C->bMounted ? TEXT("is in place") : TEXT("was not mounted"), (FPlatformTime::Seconds() - From) * 1000.0);
	return C->bMounted;
}
