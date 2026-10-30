#include "Game/WowBackendSubsystem.h"

#include "Dom/JsonObject.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformMisc.h"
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
	// Sent one at a time in the order made: an item used never reaches the backend before the
	// item gained (a refusal would lose it).
	Outbox.bInOrder = true;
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
		UE_LOG(LogWow, Log, TEXT("Backend: %d transactions from the last run%s"), PendingCount(), bClean ? TEXT("") : TEXT(" (some lines damaged)"));
	}
	TickHandle = FTSTicker::GetCoreTicker().AddTicker(FTickerDelegate::CreateUObject(this, &UWowBackendSubsystem::Tick), 0.25f);
}

void UWowBackendSubsystem::Deinitialize()
{
	if (TickHandle.IsValid())
	{
		FTSTicker::GetCoreTicker().RemoveTicker(TickHandle);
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

bool UWowBackendSubsystem::QueueTransaction(const FString& Id, const FString& JsonBody, const FString& Route)
{
	if (!IsEnabled() || !Outbox.Add(TCHAR_TO_UTF8(*Id), TCHAR_TO_UTF8(*JsonBody), Now(), TCHAR_TO_UTF8(*Route)))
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
	return QueueTransaction(EventId, ToJson(Body));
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
	return QueueTransaction(EventId, ToJson(Body), TEXT("/characters/") + CharacterId + TEXT("/xp"));
}

bool UWowBackendSubsystem::QueueSupplies(const FString& EventId, const FString& CharacterId, const TMap<FString, int32>& Changes, bool bGift)
{
	if (Changes.IsEmpty() || !IsCharacterId(CharacterId))
	{
		return false;
	}
	TArray<TSharedPtr<FJsonValue>> Entries;
	for (const TPair<FString, int32>& C : Changes)
	{
		if (C.Value == 0 || (bGift && C.Value < 0))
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
	Body->SetStringField(TEXT("kind"), bGift ? TEXT("reward") : TEXT("loot"));
	Body->SetStringField(TEXT("reason"), bGift ? TEXT("life:starter") : TEXT("life:supplies"));
	Body->SetArrayField(TEXT("entries"), Entries);
	return QueueTransaction(EventId, ToJson(Body));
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
	return QueueTransaction(EventId, ToJson(Body));
}

bool UWowBackendSubsystem::Tick(float /*DeltaSeconds*/)
{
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
	TWeakObjectPtr<UWowBackendSubsystem> Weak(this);
	R->OnProcessRequestComplete().BindLambda([Weak, Id](FHttpRequestPtr, FHttpResponsePtr Response, bool bOk) {
		UWowBackendSubsystem* Self = Weak.Get();
		if (!Self)
		{
			return;
		}
		--Self->InFlight;
		const int32 Code = bOk && Response.IsValid() ? Response->GetResponseCode() : 0;
		if (Code == 200)
		{
			Self->Outbox.Succeeded(Id);
			Self->SaveOutbox();
		}
		// A 404 is the backend's answer only when it says so in its JSON (an unknown character); a
		// plain one is a wrong address or an older backend: kept and tried again.
		else if (Code == 409 || Code == 422 || (Code == 404 && Response.IsValid() && IsBackendAnswer(Response->GetContentAsString())))
		{
			// Refused by the backend: not retried (it would be refused again). Logged for a look.
			UE_LOG(LogWow, Warning, TEXT("Backend refused %s: %s"), UTF8_TO_TCHAR(Id.c_str()), Response.IsValid() ? *Response->GetContentAsString() : TEXT(""));
			Self->Outbox.Refused(Id);
			Self->SaveOutbox();
		}
		else
		{
			Self->Outbox.Failed(Id, Self->Now());
		}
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
