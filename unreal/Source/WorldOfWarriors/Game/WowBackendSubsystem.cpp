#include "Game/WowBackendSubsystem.h"

#include "Algo/AllOf.h"

#include "Dom/JsonObject.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformMisc.h"
#include "HAL/PlatformProcess.h"
#include "Misc/CommandLine.h"
#include "Misc/Guid.h"
#include "Misc/Parse.h"
#include "HttpModule.h"
#include "Interfaces/IHttpResponse.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Serialization/JsonWriter.h"
#include "WorldOfWarriors.h"

namespace
{
	FString ToJson(const TSharedRef<FJsonObject>& Obj)
	{
		FString Out;
		const TSharedRef<TJsonWriter<>> W = TJsonWriterFactory<>::Create(&Out);
		FJsonSerializer::Serialize(Obj, W);
		return Out;
	}

	TSharedPtr<FJsonObject> FromJson(const FString& Text)
	{
		TSharedPtr<FJsonObject> Obj;
		const TSharedRef<TJsonReader<>> R = TJsonReaderFactory<>::Create(Text);
		return FJsonSerializer::Deserialize(R, Obj) ? Obj : nullptr;
	}

	const TCHAR* const AttrNames[] = {TEXT("strength"), TEXT("endurance"), TEXT("agility"), TEXT("reflexes"), TEXT("stamina"), TEXT("tactical")};
	const TCHAR* const SkillNames[] = {TEXT("melee"), TEXT("marksmanship"), TEXT("tactics"), TEXT("fitness")};
}

void UWowBackendSubsystem::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	BaseUrl = FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_BACKEND_URL"));
	Token = FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_SERVICE_TOKEN"));
	BaseUrl.RemoveFromEnd(TEXT("/"));
	if (!FParse::Value(FCommandLine::Get(), TEXT("WowInstance="), Instance))
	{
		int32 Port = 7777;
		FParse::Value(FCommandLine::Get(), TEXT("Port="), Port);
		Instance = FString::FromInt(Port);
	}
	// Letters, digits, - and _ only: it names a file.
	Instance = Instance.Left(32);
	for (TCHAR& Ch : Instance)
	{
		if (!FChar::IsAlnum(Ch) && Ch != TEXT('-') && Ch != TEXT('_'))
		{
			Ch = TEXT('_');
		}
	}
	if (!IsEnabled())
	{
		UE_LOG(LogWow, Log, TEXT("Backend: off (WOW_BACKEND_URL / WOW_SERVICE_TOKEN not set)"));
		return;
	}
	// What a previous run had not delivered.
	FString Saved;
	if (FFileHelper::LoadFileToString(Saved, *OutboxFile()))
	{
		const bool bClean = Outbox.Load(TCHAR_TO_UTF8(*Saved), Now());
		// Item changes saved by a run from before they had a lane of their own.
		Outbox.MoveLanes("sup:", "char:", "items:");
		Outbox.MoveLanes("gather:", "char:", "items:");
		UE_LOG(LogWow, Log, TEXT("Backend: %d transactions from the last run%s"), PendingCount(), bClean ? TEXT("") : TEXT(" (some lines damaged)"));
	}
	TickHandle = FWowTicker::GetCoreTicker().AddTicker(FTickerDelegate::CreateUObject(this, &UWowBackendSubsystem::Tick), 0.25f);
}

void UWowBackendSubsystem::Deinitialize()
{
	if (TickHandle.IsValid())
	{
		FWowTicker::GetCoreTicker().RemoveTicker(TickHandle);
	}
	if (IsEnabled())
	{
		// Pending (in flight too: the backend may not have it) for the next run.
		SaveOutbox();
	}
	Super::Deinitialize();
}

FString UWowBackendSubsystem::OutboxFile() const
{
	return FPaths::ProjectSavedDir() / FString::Printf(TEXT("WowOutbox-%s.txt"), *Instance);
}

void UWowBackendSubsystem::SaveOutbox() const
{
	const FString File = OutboxFile();
	const FString Temp = File + TEXT(".new");
	if (FFileHelper::SaveStringToFile(UTF8_TO_TCHAR(Outbox.Save().c_str()), *Temp, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM))
	{
		IFileManager::Get().Move(*File, *Temp, true, true);
	}
	else
	{
		UE_LOG(LogWow, Error, TEXT("Backend: could not write %s"), *Temp);
	}
}

bool UWowBackendSubsystem::IsBackendAnswer(const FString& Body)
{
	const TSharedPtr<FJsonObject> J = FromJson(Body);
	return J.IsValid() && (J->HasField(TEXT("result")) || J->HasField(TEXT("error")));
}

bool UWowBackendSubsystem::IsCharacterId(const FString& Id)
{
	FGuid Parsed;
	return Id.Len() == 36 && FGuid::ParseExact(Id, EGuidFormats::DigitsWithHyphens, Parsed);
}

double UWowBackendSubsystem::Now() const
{
	return FPlatformTime::Seconds();
}

TSharedRef<IHttpRequest, ESPMode::ThreadSafe> UWowBackendSubsystem::Request(const FString& Verb, const FString& Path) const
{
	TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = FHttpModule::Get().CreateRequest();
	R->SetVerb(Verb);
	R->SetURL(BaseUrl + Path);
	R->SetHeader(TEXT("Authorization"), TEXT("Bearer ") + Token);
	R->SetHeader(TEXT("Content-Type"), TEXT("application/json"));
	R->SetTimeout(10.f);
	return R;
}

void UWowBackendSubsystem::Ask(const FString& Verb, const FString& Path, const TSharedRef<FJsonObject>& Body, FWowAnswered Done) const
{
	if (!IsEnabled())
	{
		Done.ExecuteIfBound(0, nullptr);
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(Verb, Path);
	R->SetContentAsString(ToJson(Body));
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		const int32 Code = bReplied && Reply.IsValid() ? Reply->GetResponseCode() : 0;
		Done.ExecuteIfBound(Code, Code ? FromJson(Reply->GetContentAsString()) : nullptr);
	});
	R->ProcessRequest();
}

int32 UWowBackendSubsystem::DropLane(const FString& Lane, const FString& Prefix)
{
	const int32 N = Outbox.DropLane(TCHAR_TO_UTF8(*Lane), TCHAR_TO_UTF8(*Prefix));
	if (N > 0)
	{
		SaveOutbox();
	}
	return N;
}

bool UWowBackendSubsystem::QueueTransaction(const FString& Id, const FString& JsonBody, const FString& Route, const FString& Lane)
{
	if (!IsEnabled() || !Outbox.Add(TCHAR_TO_UTF8(*Id), TCHAR_TO_UTF8(*JsonBody), Now(), TCHAR_TO_UTF8(*Route), TCHAR_TO_UTF8(*Lane)))
	{
		return false;
	}
	SaveOutbox();
	return true;
}

bool UWowBackendSubsystem::QueueReward(const FString& EventId, const FString& Account, int64 Money, const FString& Reason)
{
	if (Money <= 0)
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("kind"), TEXT("reward"));
	Body->SetStringField(TEXT("reason"), Reason);
	const TSharedRef<FJsonObject> Entry = MakeShared<FJsonObject>();
	Entry->SetStringField(TEXT("account"), Account);
	Entry->SetNumberField(TEXT("money"), static_cast<double>(Money));
	Body->SetArrayField(TEXT("entries"), {MakeShared<FJsonValueObject>(Entry)});
	return QueueTransaction(EventId, ToJson(Body), FString(), Account);
}

bool UWowBackendSubsystem::QueueXp(const FString& EventId, const FString& CharacterId, double Xp, const FString& Reason)
{
	if (Xp <= 0.0 || !IsCharacterId(CharacterId))
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetNumberField(TEXT("xp"), Xp);
	Body->SetStringField(TEXT("reason"), Reason);
	return QueueTransaction(EventId, ToJson(Body), TEXT("/characters/") + CharacterId + TEXT("/xp"), TEXT("char:") + CharacterId);
}

bool UWowBackendSubsystem::QueuePoint(const FString& EventId, const FString& CharacterId, const FString& Attribute)
{
	if (!IsCharacterId(CharacterId) || Attribute.IsEmpty())
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("attribute"), Attribute);
	return QueueTransaction(EventId, ToJson(Body), TEXT("/characters/") + CharacterId + TEXT("/points"), TEXT("char:") + CharacterId);
}

bool UWowBackendSubsystem::QueueSkill(const FString& EventId, const FString& CharacterId, const FString& Activity, double Intensity, int32 Day,
	const std::map<std::string, double>& Gains)
{
	if (!IsCharacterId(CharacterId) || !(Intensity > 0.0) || Intensity > 10.0 || Day < 0)
	{
		return false;
	}
	const TSharedRef<FJsonObject> G = MakeShared<FJsonObject>();
	for (const auto& [Key, Amount] : Gains)
	{
		// The backend holds a gain to 0 .. 5 (the rules never give more in one event); a skill at
		// 100 gains 0, and the day's practice still counts.
		if (FMath::IsFinite(Amount) && Amount >= 0.0)
		{
			G->SetNumberField(UTF8_TO_TCHAR(Key.c_str()), Amount < 1e-9 ? 0.0 : FMath::Min(Amount, 5.0));
		}
	}
	if (G->Values.IsEmpty())
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("activity"), Activity);
	Body->SetNumberField(TEXT("intensity"), Intensity);
	Body->SetNumberField(TEXT("day"), Day);
	Body->SetObjectField(TEXT("gains"), G);
	return QueueTransaction(EventId, ToJson(Body), TEXT("/characters/") + CharacterId + TEXT("/skill"), TEXT("char:") + CharacterId);
}

bool UWowBackendSubsystem::QueueSupplies(const FString& EventId, const FString& CharacterId, const TMap<FString, int32>& Changes, const FString& Reason)
{
	if (Changes.IsEmpty() || !IsCharacterId(CharacterId))
	{
		return false;
	}
	TArray<TSharedPtr<FJsonValue>> Entries;
	for (const TPair<FString, int32>& C : Changes)
	{
		if (C.Value == 0)
		{
			continue;
		}
		const TSharedRef<FJsonObject> E = MakeShared<FJsonObject>();
		E->SetStringField(TEXT("account"), TEXT("char:") + CharacterId);
		E->SetStringField(TEXT("item"), C.Key);
		E->SetNumberField(TEXT("count"), C.Value);
		Entries.Add(MakeShared<FJsonValueObject>(E));
	}
	if (Entries.IsEmpty())
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("kind"), TEXT("loot"));
	Body->SetStringField(TEXT("reason"), Reason);
	Body->SetArrayField(TEXT("entries"), Entries);
	// A lane of its own: the items' order matters among themselves, and their read-back waits only
	// for them (not for the character's XP and money).
	return QueueTransaction(EventId, ToJson(Body), FString(), TEXT("items:") + CharacterId);
}

bool UWowBackendSubsystem::QueuePurchase(const FString& EventId, const FString& CharacterId, const FString& Shop, const FString& Item, int32 Count,
	int64 Price, const FString& Reason)
{
	if (!IsCharacterId(CharacterId) || Shop.IsEmpty() || Item.IsEmpty() || Count <= 0 || Price <= 0)
	{
		return false;
	}
	const FString Buyer = TEXT("char:") + CharacterId;
	auto Entry = [](const FString& Account, double Money, const FString& What, int32 N) {
		const TSharedRef<FJsonObject> E = MakeShared<FJsonObject>();
		E->SetStringField(TEXT("account"), Account);
		if (Money != 0.0)
		{
			E->SetNumberField(TEXT("money"), Money);
		}
		if (N != 0)
		{
			E->SetStringField(TEXT("item"), What);
			E->SetNumberField(TEXT("count"), N);
		}
		return MakeShared<FJsonValueObject>(E);
	};
	TArray<TSharedPtr<FJsonValue>> Entries;
	Entries.Add(Entry(Buyer, -static_cast<double>(Price), FString(), 0));
	Entries.Add(Entry(TEXT("shop:") + Shop, static_cast<double>(Price), FString(), 0));
	Entries.Add(Entry(Buyer, 0.0, Item, Count));
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("kind"), TEXT("purchase"));
	Body->SetStringField(TEXT("reason"), Reason);
	Body->SetArrayField(TEXT("entries"), Entries);
	return QueueTransaction(EventId, ToJson(Body), FString(), Buyer);
}

bool UWowBackendSubsystem::QueueSale(const FString& EventId, const FString& CharacterId, const FString& Shop, const FString& Item, int32 Count,
	int64 Price, const FString& Reason)
{
	if (!IsCharacterId(CharacterId) || Shop.IsEmpty() || Item.IsEmpty() || Count <= 0 || Price <= 0)
	{
		return false;
	}
	const FString Buyer = TEXT("char:") + CharacterId;
	auto Entry = [](const FString& Account, double Money, const FString& What, int32 N) {
		const TSharedRef<FJsonObject> E = MakeShared<FJsonObject>();
		E->SetStringField(TEXT("account"), Account);
		if (Money != 0.0)
		{
			E->SetNumberField(TEXT("money"), Money);
		}
		if (N != 0)
		{
			E->SetStringField(TEXT("item"), What);
			E->SetNumberField(TEXT("count"), N);
		}
		return MakeShared<FJsonValueObject>(E);
	};
	TArray<TSharedPtr<FJsonValue>> Entries;
	// The goods off the seller, the shop's money to it.
	// (The trader takes the goods out of the world: nothing goes to the shop's stock.)
	Entries.Add(Entry(Buyer, 0.0, Item, -Count));
	Entries.Add(Entry(Buyer, static_cast<double>(Price), FString(), 0));
	Entries.Add(Entry(TEXT("shop:") + Shop, -static_cast<double>(Price), FString(), 0));
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("kind"), TEXT("sale"));
	Body->SetStringField(TEXT("reason"), Reason);
	Body->SetArrayField(TEXT("entries"), Entries);
	return QueueTransaction(EventId, ToJson(Body), FString(), TEXT("items:") + CharacterId);
}

bool UWowBackendSubsystem::QueueDeathPenalty(const FString& EventId, const FString& CharacterId, int32 Percent, const FString& Reason)
{
	if (Percent <= 0 || Percent > 100 || !IsCharacterId(CharacterId))
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), EventId);
	Body->SetStringField(TEXT("kind"), TEXT("death_penalty"));
	Body->SetStringField(TEXT("reason"), Reason);
	Body->SetNumberField(TEXT("penalty_percent"), Percent);
	Body->SetStringField(TEXT("penalty_account"), TEXT("char:") + CharacterId);
	Body->SetArrayField(TEXT("entries"), TArray<TSharedPtr<FJsonValue>>());
	return QueueTransaction(EventId, ToJson(Body), FString(), TEXT("char:") + CharacterId);
}

bool UWowBackendSubsystem::Tick(float /*DeltaSeconds*/)
{
	// Given up after too many failures: kept for a person (a file of their own), and said.
	const std::vector<Wow::Backend::Pending> Dead = Outbox.TakeDead();
	if (!Dead.empty())
	{
		FString Lines;
		for (const Wow::Backend::Pending& P : Dead)
		{
			UE_LOG(LogWow, Error, TEXT("Backend: gave up on %s after %d tries"), UTF8_TO_TCHAR(P.Id.c_str()), P.Attempts);
			Lines += FString::Printf(TEXT("%s\t%s\t%s\n"), UTF8_TO_TCHAR(P.Id.c_str()), UTF8_TO_TCHAR(P.Lane.c_str()), UTF8_TO_TCHAR(P.Body.c_str()));
		}
		FFileHelper::SaveStringToFile(Lines, *(FPaths::ProjectSavedDir() / FString::Printf(TEXT("WowOutbox-dead-%s.txt"), *Instance)),
			FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM, &IFileManager::Get(), FILEWRITE_Append);
		SaveOutbox();
		for (const Wow::Backend::Pending& P : Dead)
		{
			OnSettled.Broadcast(UTF8_TO_TCHAR(P.Id.c_str()), UTF8_TO_TCHAR(P.Lane.c_str()), EWowSettled::GivenUp);
		}
	}
	if (InFlight < MaxInFlight)
	{
		for (const Wow::Backend::Pending& P : Outbox.Due(Now(), static_cast<size_t>(MaxInFlight - InFlight)))
		{
			Send(P);
		}
	}
	return true;
}

void UWowBackendSubsystem::Send(const Wow::Backend::Pending& P)
{
	const FString Route = P.Route.empty() ? FString(TEXT("/economy/transactions")) : FString(UTF8_TO_TCHAR(P.Route.c_str()));
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("POST"), Route);
	R->SetContentAsString(UTF8_TO_TCHAR(P.Body.c_str()));
	++InFlight;
	const std::string Id = P.Id;
	const FString Lane = UTF8_TO_TCHAR(P.Lane.c_str());
	TWeakObjectPtr<UWowBackendSubsystem> Weak(this);
	R->OnProcessRequestComplete().BindLambda([Weak, Id, Lane](FHttpRequestPtr, FHttpResponsePtr Response, bool bOk) {
		UWowBackendSubsystem* Self = Weak.Get();
		if (!Self)
		{
			return;
		}
		--Self->InFlight;
		const int32 Code = bOk && Response.IsValid() ? Response->GetResponseCode() : 0;
		const FString IdText = UTF8_TO_TCHAR(Id.c_str());
		if (Code == 200)
		{
			const TSharedPtr<FJsonObject> J = FromJson(Response->GetContentAsString());
			FString Result;
			const bool bDuplicate = J.IsValid() && J->TryGetStringField(TEXT("result"), Result) && Result == TEXT("duplicate");
			Self->Outbox.Succeeded(Id);
			Self->SaveOutbox();
			Self->OnSettled.Broadcast(IdText, Lane, bDuplicate ? EWowSettled::Duplicate : EWowSettled::Applied);
		}
		// Refused for good: what the backend says no to (409, 422; a 404 when its JSON says so: an
		// unknown character) and what it cannot read (400 bad JSON, 413 too large). A plain 404 is a
		// wrong address or an older backend: kept and tried again, like a 5xx or no answer.
		else if (Code == 400 || Code == 409 || Code == 413 || Code == 422
			|| (Code == 404 && Response.IsValid() && IsBackendAnswer(Response->GetContentAsString())))
		{
			UE_LOG(LogWow, Warning, TEXT("Backend refused %s: %s"), *IdText, Response.IsValid() ? *Response->GetContentAsString() : TEXT(""));
			Self->Outbox.Refused(Id);
			Self->SaveOutbox();
			Self->OnSettled.Broadcast(IdText, Lane, EWowSettled::Refused);
		}
		else
		{
			Self->Outbox.Failed(Id, Self->Now());
		}
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::LoadItems(const FString& CharacterId, FWowItemsLoaded Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(TOptional<TMap<FString, int32>>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/accounts/char:") + CharacterId);
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		TOptional<TMap<FString, int32>> Out;
		const bool b200 = bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200;
		const TSharedPtr<FJsonObject> A = b200 ? FromJson(Reply->GetContentAsString()) : nullptr;
		const TSharedPtr<FJsonObject>* List = nullptr;
		if (A.IsValid() && A->TryGetObjectField(TEXT("items"), List))
		{
			TMap<FString, int32> Items;
			for (const TPair<FString, TSharedPtr<FJsonValue>>& It : (*List)->Values)
			{
				double N = 0.0;
				if (It.Value.IsValid() && It.Value->TryGetNumber(N) && N > 0.0)
				{
					Items.Add(It.Key, static_cast<int32>(N));
				}
			}
			Out = Items;
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

FString UWowBackendSubsystem::ServerName() const
{
	FString Name = FString(FPlatformProcess::ComputerName()).Left(30) + TEXT("-") + Instance;
	for (TCHAR& Ch : Name)
	{
		// ASCII only (the backend's rule): a machine named in Arabic still gets a valid name.
		const bool bAscii = (Ch >= TEXT('a') && Ch <= TEXT('z')) || (Ch >= TEXT('A') && Ch <= TEXT('Z')) || (Ch >= TEXT('0') && Ch <= TEXT('9'));
		if (!bAscii && Ch != TEXT('-') && Ch != TEXT('_') && Ch != TEXT('.'))
		{
			Ch = TEXT('_');
		}
	}
	return Name.Left(64);
}

void UWowBackendSubsystem::ClaimSession(const FString& CharacterId, int32 TtlSeconds, FWowClaimed Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(EWowClaim::Failed, false);
		return;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("server"), ServerName());
	Body->SetNumberField(TEXT("ttl"), FMath::Clamp(TtlSeconds, 5, 600));
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("POST"), TEXT("/characters/") + CharacterId + TEXT("/session"));
	R->SetContentAsString(ToJson(Body));
	const FString Me = ServerName();
	R->OnProcessRequestComplete().BindLambda([Done, Me](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		const int32 Code = bReplied && Reply.IsValid() ? Reply->GetResponseCode() : 0;
		const TSharedPtr<FJsonObject> A = Code ? FromJson(Reply->GetContentAsString()) : nullptr;
		FString Result;
		FString Previous;
		if (A.IsValid())
		{
			A->TryGetStringField(TEXT("result"), Result);
			A->TryGetStringField(TEXT("previous"), Previous);  // (null: absent, the first claim)
		}
		if (Code == 200 && Result == TEXT("claimed"))
		{
			Done.ExecuteIfBound(EWowClaim::Claimed, Previous.IsEmpty() || Previous == Me);
			return;
		}
		if (Code == 409 && Result == TEXT("held"))
		{
			Done.ExecuteIfBound(EWowClaim::Held, false);
			return;
		}
		if (Code >= 400 && Code < 500)
		{
			UE_LOG(LogWow, Error, TEXT("Backend: claim refused as malformed (%d %s): check the server name '%s'"), Code, *Result, *Me);
		}
		Done.ExecuteIfBound(EWowClaim::Failed, false);
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::ReleaseSession(const FString& CharacterId)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		return;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("server"), ServerName());
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("POST"), TEXT("/characters/") + CharacterId + TEXT("/session/release"));
	R->SetContentAsString(ToJson(Body));
	R->ProcessRequest();  // best effort: an unreleased claim lapses on its own
}

void UWowBackendSubsystem::LoadLife(const FString& CharacterId, FWowLifeLoaded Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(TOptional<FWowLifeState>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/characters/") + CharacterId + TEXT("/life"));
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		TOptional<FWowLifeState> Out;
		const bool b200 = bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200;
		const TSharedPtr<FJsonObject> A = b200 ? FromJson(Reply->GetContentAsString()) : nullptr;
		double Version = 0.0;
		if (A.IsValid() && A->TryGetNumberField(TEXT("version"), Version) && Version >= 0.0 && Version < 2.0e9)
		{
			FWowLifeState L;
			L.Version = static_cast<int32>(Version);
			A->TryGetStringField(TEXT("state"), L.State);  // (null: none yet)
			Out = L;
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::SaveLife(const FString& CharacterId, int32 Version, const FString& State, FWowLifeSavedDone Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(EWowLifeSaved::Failed, Version);
		return;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("server"), ServerName());
	Body->SetNumberField(TEXT("version"), Version);
	Body->SetStringField(TEXT("state"), State);
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("PUT"), TEXT("/characters/") + CharacterId + TEXT("/life"));
	R->SetContentAsString(ToJson(Body));
	R->OnProcessRequestComplete().BindLambda([Done, Version](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		const int32 Code = bReplied && Reply.IsValid() ? Reply->GetResponseCode() : 0;
		const TSharedPtr<FJsonObject> A = Code ? FromJson(Reply->GetContentAsString()) : nullptr;
		FString Result;
		double Now = static_cast<double>(Version);
		if (A.IsValid())
		{
			A->TryGetStringField(TEXT("result"), Result);
			A->TryGetNumberField(TEXT("version"), Now);
		}
		const EWowLifeSaved How = Code == 200 && Result == TEXT("saved") ? EWowLifeSaved::Saved
			: (Code == 409 && Result == TEXT("stale") ? EWowLifeSaved::Stale
			: (Code == 409 && Result == TEXT("not_holder") ? EWowLifeSaved::NotHolder
			: (Code == 404 || Code == 413 || Code == 422 ? EWowLifeSaved::Refused : EWowLifeSaved::Failed)));
		Done.ExecuteIfBound(How, static_cast<int32>(Now));
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::LivingTalk(const FString& CharacterId, const FString& Npc, const FString& Text, const FString& Lang,
	const TMap<FString, FString>& Facts, FWowLivingTalked Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId) || Npc.IsEmpty() || Text.IsEmpty())
	{
		FWowLivingReply Out;
		Out.Error = TEXT("living.npc_busy");
		Done.ExecuteIfBound(Out);
		return;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("character_id"), CharacterId);
	Body->SetStringField(TEXT("npc"), Npc);
	Body->SetStringField(TEXT("text"), Text);
	Body->SetStringField(TEXT("lang"), Lang == TEXT("ar") ? TEXT("ar") : TEXT("en"));
	const TSharedRef<FJsonObject> F = MakeShared<FJsonObject>();
	for (const TPair<FString, FString>& Fact : Facts)
	{
		F->SetStringField(Fact.Key, Fact.Value.Left(120));
	}
	Body->SetObjectField(TEXT("facts"), F);
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("POST"), TEXT("/living/talk"));
	// (The model takes a second or two; the backend's own call to it gives up at 20 s.)
	R->SetTimeout(25.f);
	R->SetContentAsString(ToJson(Body));
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		FWowLivingReply Out;
		const int32 Code = bReplied && Reply.IsValid() ? Reply->GetResponseCode() : 0;
		const TSharedPtr<FJsonObject> J = Code ? FromJson(Reply->GetContentAsString()) : nullptr;
		if (Code != 200 || !J.IsValid())
		{
			FString Error;
			// Only the backend's own refusals are shown as such (anything else: busy).
			Out.Error = J.IsValid() && J->TryGetStringField(TEXT("error"), Error) && Error.StartsWith(TEXT("living.")) ? Error
																									  : FString(TEXT("living.npc_busy"));
			Done.ExecuteIfBound(Out);
			return;
		}
		J->TryGetStringField(TEXT("say"), Out.Say);
		J->TryGetBoolField(TEXT("canned"), Out.bCanned);
		J->TryGetNumberField(TEXT("used"), Out.Used);
		J->TryGetNumberField(TEXT("limit"), Out.Limit);
		J->TryGetStringField(TEXT("voice"), Out.Voice);
		const TSharedPtr<FJsonObject>* M = nullptr;
		if (J->TryGetObjectField(TEXT("mission"), M) && M && M->IsValid())
		{
			Wow::Living::Card C;
			const TSharedPtr<FJsonObject>* Spec = nullptr;
			double Number = 0.0;
			auto Str = [](const TSharedPtr<FJsonObject>& O, const TCHAR* Name) {
				FString V;
				return O.IsValid() && O->TryGetStringField(Name, V) ? std::string(TCHAR_TO_UTF8(*V)) : std::string();
			};
			C.Id = Str(*M, TEXT("id"));
			C.Npc = Str(*M, TEXT("npc"));
			if ((*M)->TryGetNumberField(TEXT("money"), Number))
			{
				C.Money = static_cast<std::int64_t>(Number);
			}
			if ((*M)->TryGetNumberField(TEXT("xp"), Number))
			{
				C.Xp = Number;
			}
			// One step's fields (the spec's steps, or the spec itself in the older one-step form).
			auto StepOf = [&Str](const TSharedPtr<FJsonObject>& O) {
				Wow::Living::Step S;
				double N = 0.0;
				S.K = Wow::Living::KindOf(Str(O, TEXT("kind")));
				S.From = Str(O, TEXT("from"));
				S.To = Str(O, TEXT("to"));
				S.Escort = Str(O, TEXT("escort"));
				S.Animal = Str(O, TEXT("animal"));
				S.Place = Str(O, TEXT("place"));
				S.Npc = Str(O, TEXT("npc"));
				S.Line = Str(O, TEXT("line"));
				if (O.IsValid() && O->TryGetNumberField(TEXT("count"), N))
				{
					S.Count = static_cast<int>(N);
				}
				return S;
			};
			if ((*M)->TryGetObjectField(TEXT("spec"), Spec) && Spec)
			{
				C.Title = Str(*Spec, TEXT("title"));
				C.Brief = Str(*Spec, TEXT("brief"));
				const TArray<TSharedPtr<FJsonValue>>* Steps = nullptr;
				if ((*Spec)->TryGetArrayField(TEXT("steps"), Steps) && Steps)
				{
					for (const TSharedPtr<FJsonValue>& V : *Steps)
					{
						const TSharedPtr<FJsonObject>* One = nullptr;
						if (V.IsValid() && V->TryGetObject(One) && One)
						{
							C.Steps.push_back(StepOf(*One));
						}
					}
				}
				else
				{
					C.Steps.push_back(StepOf(*Spec));
				}
			}
			if (Wow::Living::Valid(C))
			{
				Out.Card = C;
			}
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::LivingVoice(const FString& LineId, FWowVoiceLoaded Done)
{
	bool bHex = LineId.Len() == 40;
	for (const TCHAR Ch : LineId)
	{
		bHex = bHex && ((Ch >= '0' && Ch <= '9') || (Ch >= 'a' && Ch <= 'f'));
	}
	if (!IsEnabled() || !bHex)
	{
		Done.ExecuteIfBound(TOptional<TArray<uint8>>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/living/voice/") + LineId);
	R->SetTimeout(25.f);  // (the first time, the service speaks it)
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		TOptional<TArray<uint8>> Out;
		if (bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200 && Reply->GetContent().Num() <= 2000000)
		{
			Out = Reply->GetContent();
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

bool UWowBackendSubsystem::QueueLivingState(const FString& MissionId, const FString& CharacterId, const FString& State)
{
	if (!IsCharacterId(CharacterId) || !MissionId.StartsWith(TEXT("living:")) || MissionId.Len() > 64
		|| !(State == TEXT("accepted") || State == TEXT("done") || State == TEXT("failed")))
	{
		return false;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("character_id"), CharacterId);
	Body->SetStringField(TEXT("state"), State);
	// (The outbox's id: the mission and the state, so accepted and done are two entries; the lane
	// keeps them in that order.)
	return QueueTransaction(MissionId + TEXT(":") + State, ToJson(Body), TEXT("/living/missions/") + MissionId, TEXT("char:") + CharacterId);
}

void UWowBackendSubsystem::LoadStory(const FString& CharacterId, FWowStoryLoaded Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(TOptional<TArray<FString>>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/characters/") + CharacterId + TEXT("/story"));
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		TOptional<TArray<FString>> Out;
		const bool b200 = bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200;
		const TSharedPtr<FJsonObject> A = b200 ? FromJson(Reply->GetContentAsString()) : nullptr;
		const TArray<TSharedPtr<FJsonValue>>* List = nullptr;
		if (A.IsValid() && A->TryGetArrayField(TEXT("done"), List))
		{
			TArray<FString> Ids;
			for (const TSharedPtr<FJsonValue>& V : *List)
			{
				FString Id;
				if (V.IsValid() && V->TryGetString(Id))
				{
					Ids.Add(Id);
				}
			}
			Out = Ids;
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

bool UWowBackendSubsystem::QueueStoryDone(const FString& CharacterId, const FString& Mission)
{
	if (!IsCharacterId(CharacterId) || Mission.IsEmpty())
	{
		return false;
	}
	const FString Id = TEXT("story:") + Mission + TEXT(":") + CharacterId;
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("id"), Id);
	Body->SetStringField(TEXT("mission"), Mission);
	return QueueTransaction(Id.Left(64), ToJson(Body), TEXT("/characters/") + CharacterId + TEXT("/story"), TEXT("char:") + CharacterId);
}

void UWowBackendSubsystem::LoadMoney(const FString& CharacterId, FWowMoneyLoaded Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(TOptional<int64>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/accounts/char:") + CharacterId);
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		TOptional<int64> Out;
		const bool b200 = bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200;
		const TSharedPtr<FJsonObject> A = b200 ? FromJson(Reply->GetContentAsString()) : nullptr;
		double Balance = 0.0;
		if (A.IsValid() && A->TryGetNumberField(TEXT("balance"), Balance) && Balance >= 0.0 && Balance <= 1e12)
		{
			Out = static_cast<int64>(Balance);
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::LoadAccountMoney(const FString& Account, FWowMoneyLoaded Done)
{
	// The backend's own account names only (main.py ACCOUNT): char:, container: or shop:, then 1 to
	// 60 of ASCII letters, digits, '_', '.', '-'.
	int32 Colon = INDEX_NONE;
	Account.FindChar(TEXT(':'), Colon);
	const FString Kind = Colon == INDEX_NONE ? FString() : Account.Left(Colon);
	const FString Name = Colon == INDEX_NONE ? FString() : Account.Mid(Colon + 1);
	const bool bPlain = (Kind == TEXT("char") || Kind == TEXT("container") || Kind == TEXT("shop")) && Name.Len() >= 1 && Name.Len() <= 60
		&& Algo::AllOf(Name, [](TCHAR Ch) {
			   return (Ch >= TEXT('a') && Ch <= TEXT('z')) || (Ch >= TEXT('A') && Ch <= TEXT('Z')) || (Ch >= TEXT('0') && Ch <= TEXT('9'))
				   || Ch == TEXT('_') || Ch == TEXT('.') || Ch == TEXT('-');
		   });
	if (!IsEnabled() || !bPlain)
	{
		Done.ExecuteIfBound(TOptional<int64>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/accounts/") + Account);
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		TOptional<int64> Out;
		const bool b200 = bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200;
		const TSharedPtr<FJsonObject> A = b200 ? FromJson(Reply->GetContentAsString()) : nullptr;
		double Balance = 0.0;
		if (A.IsValid() && A->TryGetNumberField(TEXT("balance"), Balance) && Balance >= 0.0 && Balance <= 1e12)
		{
			Out = static_cast<int64>(Balance);
		}
		Done.ExecuteIfBound(Out);
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::LoadCharacter(const FString& CharacterId, FWowCharacterLoaded Done)
{
	if (!IsEnabled() || !IsCharacterId(CharacterId))
	{
		Done.ExecuteIfBound(TOptional<FWowCharacterRecord>());
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("GET"), TEXT("/characters/") + CharacterId);
	TWeakObjectPtr<UWowBackendSubsystem> Weak(this);
	R->OnProcessRequestComplete().BindLambda([Done, Weak](FHttpRequestPtr, FHttpResponsePtr Response, bool bOk) {
		TOptional<FWowCharacterRecord> Out;
		const TSharedPtr<FJsonObject> J = bOk && Response.IsValid() && Response->GetResponseCode() == 200 ? FromJson(Response->GetContentAsString()) : nullptr;
		if (J.IsValid())
		{
			FWowCharacterRecord Rec;
			Rec.Id = J->GetStringField(TEXT("id"));
			Rec.Name = J->GetStringField(TEXT("name"));
			Rec.Version = static_cast<int32>(J->GetNumberField(TEXT("version")));
			Rec.Sheet.Level = static_cast<int>(J->GetNumberField(TEXT("level")));
			Rec.Sheet.Xp = J->GetNumberField(TEXT("xp"));
			double Free = 0.0;
			Rec.Sheet.FreePoints = J->TryGetNumberField(TEXT("free_points"), Free) ? static_cast<int>(Free) : 0;
			double Created = 0.0;
			Rec.CreatedAt = J->TryGetNumberField(TEXT("created"), Created) && FMath::IsFinite(Created) && Created > 0.0 ? Created : 0.0;
			const TSharedPtr<FJsonObject>* Attrs = nullptr;
			const TSharedPtr<FJsonObject>* Skills = nullptr;
			if (J->TryGetObjectField(TEXT("attributes"), Attrs) && J->TryGetObjectField(TEXT("skills"), Skills))
			{
				for (int32 I = 0; I < 6; ++I)
				{
					Rec.Sheet.Attrs[static_cast<size_t>(I)] = (*Attrs)->GetNumberField(AttrNames[I]);
				}
				for (int32 I = 0; I < 4; ++I)
				{
					Rec.Sheet.Skl[static_cast<size_t>(I)] = (*Skills)->GetNumberField(SkillNames[I]);
				}
				// Each activity's practice on its latest day (schema 11: the daily soft limit).
				const TSharedPtr<FJsonObject>* Practice = nullptr;
				if (J->TryGetObjectField(TEXT("practice"), Practice))
				{
					for (const TPair<FString, TSharedPtr<FJsonValue>>& P : (*Practice)->Values)
					{
						const TSharedPtr<FJsonObject>* One = nullptr;
						double Day = -1.0;
						double Amount = 0.0;
						if (P.Value.IsValid() && P.Value->TryGetObject(One) && (*One)->TryGetNumberField(TEXT("day"), Day)
							&& (*One)->TryGetNumberField(TEXT("amount"), Amount) && Day >= 0.0 && Day <= 1e7 && FMath::IsFinite(Amount) && Amount >= 0.0)
						{
							Rec.Sheet.Practices[TCHAR_TO_UTF8(*P.Key)] = {static_cast<int>(Day), Amount};
						}
					}
				}
				Out = Rec;
			}
		}
		UWowBackendSubsystem* Self = Weak.Get();
		if (!Out.IsSet() || !Self)
		{
			Done.ExecuteIfBound(Out);
			return;
		}
		// Then its account's items (the supplies). Unread, the record still comes, without them.
		const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> Items = Self->Request(TEXT("GET"), TEXT("/accounts/char:") + Out->Id);
		Items->OnProcessRequestComplete().BindLambda([Done, Out](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) mutable {
			const bool b200 = bReplied && Reply.IsValid() && Reply->GetResponseCode() == 200;
			const TSharedPtr<FJsonObject> A = b200 ? FromJson(Reply->GetContentAsString()) : nullptr;
			const TSharedPtr<FJsonObject>* List = nullptr;
			if (A.IsValid() && A->TryGetObjectField(TEXT("items"), List))
			{
				for (const TPair<FString, TSharedPtr<FJsonValue>>& It : (*List)->Values)
				{
					double N = 0.0;
					if (It.Value.IsValid() && It.Value->TryGetNumber(N) && N > 0.0)
					{
						Out->Items.Add(It.Key, static_cast<int32>(N));
					}
				}
				Out->bItems = true;
			}
			Done.ExecuteIfBound(Out);
		});
		Items->ProcessRequest();
	});
	R->ProcessRequest();
}

void UWowBackendSubsystem::SaveCharacter(const FWowCharacterRecord& Record, FWowSaved Done)
{
	if (!IsEnabled() || !IsCharacterId(Record.Id))
	{
		Done.ExecuteIfBound(0);
		return;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetNumberField(TEXT("version"), Record.Version);
	Body->SetNumberField(TEXT("free_points"), Record.Sheet.FreePoints);
	const TSharedRef<FJsonObject> Attrs = MakeShared<FJsonObject>();
	for (int32 I = 0; I < 6; ++I)
	{
		Attrs->SetNumberField(AttrNames[I], Record.Sheet.Attrs[static_cast<size_t>(I)]);
	}
	const TSharedRef<FJsonObject> Skills = MakeShared<FJsonObject>();
	for (int32 I = 0; I < 4; ++I)
	{
		Skills->SetNumberField(SkillNames[I], Record.Sheet.Skl[static_cast<size_t>(I)]);
	}
	Body->SetObjectField(TEXT("attributes"), Attrs);
	Body->SetObjectField(TEXT("skills"), Skills);
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = Request(TEXT("PUT"), TEXT("/characters/") + Record.Id);
	R->SetContentAsString(ToJson(Body));
	R->OnProcessRequestComplete().BindLambda([Done](FHttpRequestPtr, FHttpResponsePtr Response, bool bOk) {
		int32 Version = 0;
		if (bOk && Response.IsValid() && Response->GetResponseCode() == 200)
		{
			const TSharedPtr<FJsonObject> J = FromJson(Response->GetContentAsString());
			double V = 0.0;
			if (J.IsValid() && J->TryGetNumberField(TEXT("version"), V) && V >= 1.0)
			{
				Version = static_cast<int32>(V);
			}
		}
		Done.ExecuteIfBound(Version);
	});
	R->ProcessRequest();
}
