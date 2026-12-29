#include "Online/WowAccountSubsystem.h"

#include "Dom/JsonObject.h"
#include "Engine/GameInstance.h"
#include "Engine/World.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformMisc.h"
#include "HAL/PlatformProcess.h"
#include "HttpModule.h"
#include "Interfaces/IHttpResponse.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Misc/Base64.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Serialization/JsonWriter.h"
#include "WorldOfWarriors.h"

#if PLATFORM_MAC || PLATFORM_LINUX
#include <sys/stat.h>
#endif
#if PLATFORM_WINDOWS
#include "Windows/AllowWindowsPlatformTypes.h"
#include <bcrypt.h>
#include "Windows/HideWindowsPlatformTypes.h"
#pragma comment(lib, "bcrypt.lib")
#elif PLATFORM_UNIX || PLATFORM_APPLE || PLATFORM_ANDROID
#include <stdio.h>
#endif

namespace
{
	constexpr int32 SecretBytes = 32;
	constexpr int32 SecretLetters = 43;  // 32 bytes in base64url without its padding

	// Numbers nobody can guess, from the operating system; false where this build knows no such source (a
	// console: there the platform's own sign-in opens the account instead).
	bool SafeRandom(uint8* Out, int32 Count)
	{
#if PLATFORM_WINDOWS
		return BCryptGenRandom(nullptr, Out, static_cast<ULONG>(Count), BCRYPT_USE_SYSTEM_PREFERRED_RNG) == 0;
#elif PLATFORM_UNIX || PLATFORM_APPLE || PLATFORM_ANDROID
		FILE* Source = fopen("/dev/urandom", "rb");
		const bool bAll = Source && fread(Out, 1, static_cast<size_t>(Count), Source) == static_cast<size_t>(Count);
		if (Source)
		{
			fclose(Source);
		}
		return bAll;
#else
		return false;
#endif
	}

	const TCHAR* PlatformName()
	{
#if PLATFORM_MAC
		return TEXT("mac");
#elif PLATFORM_IOS
		return TEXT("ios");
#elif PLATFORM_ANDROID
		return TEXT("android");
#elif PLATFORM_LINUX
		return TEXT("linux");
#elif PLATFORM_WINDOWS
		return TEXT("windows");
#else
		return FString(FPlatformProperties::IniPlatformName()).Contains(TEXT("PS")) ? TEXT("ps5") : TEXT("xbox");
#endif
	}

	bool IsSecret(const FString& S)
	{
		if (S.Len() != SecretLetters)
		{
			return false;
		}
		for (const TCHAR C : S)
		{
			if (!((C >= TEXT('a') && C <= TEXT('z')) || (C >= TEXT('A') && C <= TEXT('Z')) || (C >= TEXT('0') && C <= TEXT('9')) || C == TEXT('-') || C == TEXT('_')))
			{
				return false;
			}
		}
		return true;
	}

	TSharedPtr<FJsonObject> Json(const FString& Text)
	{
		TSharedPtr<FJsonObject> O;
		return FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), O) ? O : nullptr;
	}
}

bool UWowAccountSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	return !IsRunningDedicatedServer() && Super::ShouldCreateSubsystem(Outer);
}

UWowAccountSubsystem* UWowAccountSubsystem::Of(const UObject* Where)
{
	const UWorld* World = Where ? Where->GetWorld() : nullptr;
	return World && World->GetGameInstance() ? World->GetGameInstance()->GetSubsystem<UWowAccountSubsystem>() : nullptr;
}

void UWowAccountSubsystem::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	Front = FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_FRONT_URL"));
	if (Front.IsEmpty())
	{
		Front = FrontUrl;
	}
	Front.TrimStartAndEndInline();
	Front.RemoveFromEnd(TEXT("/"));
	// The device's secret and the pass never cross a line in the clear: https, or this very machine.
	const bool bHere = Front.StartsWith(TEXT("http://127.0.0.1:")) || Front.StartsWith(TEXT("http://localhost:"));
	if (!Front.IsEmpty() && !Front.StartsWith(TEXT("https://")) && !bHere)
	{
		UE_LOG(LogWow, Error, TEXT("Account: %s is not https: the online part stays off"), *Front);
		Front.Reset();
	}
	UE_LOG(LogWow, Log, TEXT("Account: %s"), Front.IsEmpty() ? TEXT("off (no client API set)") : *Front);
}

bool UWowAccountSubsystem::HasPass() const
{
	return !Pass.IsEmpty() && FPlatformTime::Seconds() < PassUntil;
}

// ---- The device's secret ---------------------------------------------------------------------------

FString UWowAccountSubsystem::SecretFile() const
{
	FString Device;
	FParse::Value(FCommandLine::Get(), TEXT("WowDevice="), Device);
	const FString Leaf = Device.IsEmpty() ? FString(TEXT("device.txt")) : TEXT("device-") + FPaths::MakeValidFileName(Device.Left(32), TEXT('_')) + TEXT(".txt");
#if PLATFORM_DESKTOP
	// Outside the game's folder: an update or a new copy of the game keeps the account.
	return FString(FPlatformProcess::UserSettingsDir()) / TEXT("WorldOfWarriors") / Leaf;
#else
	return FPaths::ProjectSavedDir() / TEXT("Account") / Leaf;  // (the app's own storage, no other app's)
#endif
}

FString UWowAccountSubsystem::Secret()
{
	if (!Kept.IsEmpty())
	{
		return Kept;
	}
	const FString File = SecretFile();
	FString Text;
	if (FFileHelper::LoadFileToString(Text, *File) && IsSecret(Text.TrimStartAndEnd()))
	{
		Kept = Text.TrimStartAndEnd();
		return Kept;
	}
	if (IFileManager::Get().FileSize(*File) > 0)
	{
		// Not one of ours, or damaged: kept aside, never written over.
		IFileManager::Get().Move(*(File + TEXT(".damaged")), *File, true, true);
		UE_LOG(LogWow, Warning, TEXT("Account: this device's key was damaged; it is kept beside the new one"));
	}
	uint8 Bytes[SecretBytes];
	if (!SafeRandom(Bytes, SecretBytes))
	{
		UE_LOG(LogWow, Error, TEXT("Account: no safe random numbers on this device"));
		return FString();
	}
	FString Made = FBase64::Encode(Bytes, SecretBytes, EBase64Mode::UrlSafe);
	FMemory::Memzero(Bytes);
	Made.ReplaceInline(TEXT("="), TEXT(""));
	const FString Folder = FPaths::GetPath(File);
	IFileManager::Get().MakeDirectory(*Folder, true);
#if PLATFORM_MAC || PLATFORM_LINUX
	chmod(TCHAR_TO_UTF8(*IFileManager::Get().ConvertToAbsolutePathForExternalAppForWrite(*Folder)), S_IRWXU);
#endif
	// Written whole, then moved into place: a crash in between leaves no half of one.
	const FString Temp = File + TEXT(".new");
	if (!IsSecret(Made) || !FFileHelper::SaveStringToFile(Made, *Temp, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM))
	{
		UE_LOG(LogWow, Error, TEXT("Account: this device's key could not be kept"));
		return FString();
	}
#if PLATFORM_MAC || PLATFORM_LINUX
	chmod(TCHAR_TO_UTF8(*IFileManager::Get().ConvertToAbsolutePathForExternalAppForWrite(*Temp)), S_IRUSR | S_IWUSR);
#endif
	if (!IFileManager::Get().Move(*File, *Temp, true, true))
	{
		return FString();
	}
	Kept = Made;
	return Kept;
}

void UWowAccountSubsystem::ForgetSecret()
{
	Kept.Reset();
	Pass.Reset();
	PassUntil = 0.0;
	Mine = FWowAccount();
	IFileManager::Get().Delete(*SecretFile(), false, true, true);
}

TSharedRef<FJsonObject> UWowAccountSubsystem::DeviceBody()
{
	const TSharedRef<FJsonObject> B = MakeShared<FJsonObject>();
	B->SetStringField(TEXT("secret"), Secret());
	B->SetStringField(TEXT("platform"), PlatformName());
	return B;
}

// ---- Asking ----------------------------------------------------------------------------------------

void UWowAccountSubsystem::Send(const FString& Verb, const FString& Path, const TSharedPtr<FJsonObject>& Body, bool bSigned, FWowFrontAnswer Done)
{
	if (!IsOn())
	{
		Done.ExecuteIfBound(0, nullptr, TEXT("online.err_off"));
		return;
	}
	const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = FHttpModule::Get().CreateRequest();
	R->SetVerb(Verb);
	R->SetURL(Front + Path);
	R->SetTimeout(10.f);
	R->SetHeader(TEXT("Content-Type"), TEXT("application/json"));
	if (bSigned)
	{
		R->SetHeader(TEXT("Authorization"), TEXT("Bearer ") + Pass);
	}
	if (Verb != TEXT("GET"))
	{
		FString Text;
		FJsonSerializer::Serialize(Body.IsValid() ? Body.ToSharedRef() : MakeShared<FJsonObject>(), TJsonWriterFactory<>::Create(&Text));
		R->SetContentAsString(Text);
	}
	R->OnProcessRequestComplete().BindWeakLambda(this, [Done](FHttpRequestPtr, FHttpResponsePtr Reply, bool bReplied) {
		const int32 Code = bReplied && Reply.IsValid() ? Reply->GetResponseCode() : 0;
		const TSharedPtr<FJsonObject> A = Code ? Json(Reply->GetContentAsString()) : nullptr;
		FString Error;
		if (Code < 200 || Code >= 300 || !A.IsValid())
		{
			// The backend's own word for it when it is one a player can be told; anything else is "try
			// again" (and written down here, without what was sent).
			if (!A.IsValid() || !A->TryGetStringField(TEXT("error"), Error) || !Error.Contains(TEXT(".err_")))
			{
				UE_LOG(LogWow, Warning, TEXT("Account: the client API answered %d %s"), Code, *Error.Left(40));
				Error = Code == 0 ? TEXT("online.err_no_line") : TEXT("online.err_busy");
			}
		}
		Done.ExecuteIfBound(Code, A, Error);
	});
	R->ProcessRequest();
}

void UWowAccountSubsystem::Call(const FString& Verb, const FString& Path, const TSharedPtr<FJsonObject>& Body, FWowFrontAnswer Done)
{
	if (!HasPass())
	{
		SignIn(FWowAccountDone::CreateWeakLambda(this, [this, Verb, Path, Body, Done](const FString& Error) {
			if (!Error.IsEmpty())
			{
				Done.ExecuteIfBound(0, nullptr, Error);
				return;
			}
			Send(Verb, Path, Body, true, Done);
		}));
		return;
	}
	Send(Verb, Path, Body, true, FWowFrontAnswer::CreateWeakLambda(this, [this, Verb, Path, Body, Done](int32 Code, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		if (Code != 401)
		{
			Done.ExecuteIfBound(Code, A, Error);
			return;
		}
		// The pass was not taken (the backend's key changed, the clock slept): one new pass, one more try.
		Pass.Reset();
		SignIn(FWowAccountDone::CreateWeakLambda(this, [this, Verb, Path, Body, Done](const FString& Refused) {
			if (!Refused.IsEmpty())
			{
				Done.ExecuteIfBound(0, nullptr, Refused);
				return;
			}
			Send(Verb, Path, Body, true, Done);
		}));
	}));
}

// ---- Signing in ------------------------------------------------------------------------------------

void UWowAccountSubsystem::SignIn(FWowAccountDone Done)
{
	if (HasPass())
	{
		Done.ExecuteIfBound(FString());
		return;
	}
	WaitingToSignIn.Add(Done);
	if (bSigningIn)
	{
		return;
	}
	bSigningIn = true;
	auto Answer = [this](const FString& Error) {
		bSigningIn = false;
		const TArray<FWowAccountDone> All = MoveTemp(WaitingToSignIn);
		WaitingToSignIn.Reset();
		for (const FWowAccountDone& One : All)
		{
			One.ExecuteIfBound(Error);
		}
	};
	if (!IsOn() || Secret().IsEmpty())
	{
		Answer(IsOn() ? TEXT("online.err_no_key") : TEXT("online.err_off"));
		return;
	}
	const TSharedRef<FJsonObject> B = DeviceBody();
	B->SetStringField(TEXT("lang"), FInternationalization::Get().GetCurrentLanguage()->GetTwoLetterISOLanguageName());
	Send(TEXT("POST"), TEXT("/auth/device"), B, false, FWowFrontAnswer::CreateWeakLambda(this, [this, Answer](int32 Code, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		const bool bIn = Error.IsEmpty() && Opened(A);
		if (bIn)
		{
			UE_LOG(LogWow, Log, TEXT("Account: signed in%s"), Code == 201 ? TEXT(" (made just now)") : TEXT(""));
		}
		Answer(bIn ? FString() : Error.IsEmpty() ? FString(TEXT("online.err_busy")) : Error);
	}));
}

bool UWowAccountSubsystem::Opened(const TSharedPtr<FJsonObject>& Answer)
{
	double Seconds = 0.0;
	const TSharedPtr<FJsonObject>* A = nullptr;
	FString Given;
	if (!Answer.IsValid() || !Answer->TryGetStringField(TEXT("token"), Given) || !Answer->TryGetNumberField(TEXT("expires_in"), Seconds)
		|| !Answer->TryGetObjectField(TEXT("account"), A))
	{
		return false;
	}
	Pass = Given;
	PassUntil = FPlatformTime::Seconds() + FMath::Max(30.0, Seconds - 60.0);  // (renewed a minute early)
	Read(**A);
	return true;
}

void UWowAccountSubsystem::Read(const FJsonObject& A)
{
	FWowAccount New;
	A.TryGetStringField(TEXT("id"), New.Id);
	A.TryGetBoolField(TEXT("guest"), New.bGuest);
	A.TryGetStringArrayField(TEXT("links"), New.Links);
	A.TryGetStringField(TEXT("age"), New.Age);
	const TArray<TSharedPtr<FJsonValue>>* List = nullptr;
	if (A.TryGetArrayField(TEXT("devices"), List))
	{
		New.Devices = List->Num();
	}
	if (A.TryGetArrayField(TEXT("characters"), List))
	{
		for (const TSharedPtr<FJsonValue>& V : *List)
		{
			const TSharedPtr<FJsonObject>* C = nullptr;
			if (V.IsValid() && V->TryGetObject(C))
			{
				FWowSoldier& S = New.Soldiers.AddDefaulted_GetRef();
				(*C)->TryGetStringField(TEXT("id"), S.Id);
				(*C)->TryGetStringField(TEXT("name"), S.Name);
				(*C)->TryGetNumberField(TEXT("level"), S.Level);
			}
		}
	}
	Mine = MoveTemp(New);
	OnChanged.Broadcast();
}

// ---- The account page ------------------------------------------------------------------------------

void UWowAccountSubsystem::Refresh(FWowAccountDone Done)
{
	Call(TEXT("GET"), TEXT("/account"), nullptr, FWowFrontAnswer::CreateWeakLambda(this, [this, Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		if (Error.IsEmpty())
		{
			Read(*A);
		}
		Done.ExecuteIfBound(Error);
	}));
}

void UWowAccountSubsystem::NewMoveCode(FWowMoveCode Done)
{
	Call(TEXT("POST"), TEXT("/account/move-code"), nullptr, FWowFrontAnswer::CreateLambda([Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		FString Code;
		int32 Seconds = 0;
		if (Error.IsEmpty())
		{
			A->TryGetStringField(TEXT("code"), Code);
			A->TryGetNumberField(TEXT("expires_in"), Seconds);
		}
		Done.ExecuteIfBound(Error, Code, Seconds);
	}));
}

void UWowAccountSubsystem::MoveHere(const FString& Code, bool bReplace, FWowAccountDone Done)
{
	if (IsOn() && Secret().IsEmpty())
	{
		Done.ExecuteIfBound(TEXT("online.err_no_key"));
		return;
	}
	const TSharedRef<FJsonObject> B = DeviceBody();
	B->SetStringField(TEXT("code"), Code.Left(32));
	B->SetBoolField(TEXT("replace"), bReplace);
	Send(TEXT("POST"), TEXT("/auth/move"), B, false, FWowFrontAnswer::CreateWeakLambda(this, [this, Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		Done.ExecuteIfBound(!Error.IsEmpty() ? Error : Opened(A) ? FString() : FString(TEXT("online.err_busy")));
	}));
}

void UWowAccountSubsystem::SetAge(const FString& Band, FWowAccountDone Done)
{
	const TSharedRef<FJsonObject> B = MakeShared<FJsonObject>();
	B->SetStringField(TEXT("band"), Band);
	Call(TEXT("POST"), TEXT("/account/age"), B, FWowFrontAnswer::CreateWeakLambda(this, [this, Band, Done](int32, const TSharedPtr<FJsonObject>&, const FString& Error) {
		if (Error.IsEmpty())
		{
			Mine.Age = Band;
			OnChanged.Broadcast();
		}
		Done.ExecuteIfBound(Error);
	}));
}

void UWowAccountSubsystem::RenameSoldier(const FString& SoldierId, const FString& Name, FWowAccountDone Done)
{
	const TSharedRef<FJsonObject> B = MakeShared<FJsonObject>();
	B->SetStringField(TEXT("name"), Name.Left(64));
	Call(TEXT("POST"), TEXT("/account/characters/") + SoldierId + TEXT("/name"), B,
		FWowFrontAnswer::CreateWeakLambda(this, [this, SoldierId, Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
			if (Error.IsEmpty())
			{
				for (FWowSoldier& S : Mine.Soldiers)
				{
					if (S.Id == SoldierId)
					{
						A->TryGetStringField(TEXT("name"), S.Name);
					}
				}
				OnChanged.Broadcast();
			}
			Done.ExecuteIfBound(Error);
		}));
}

void UWowAccountSubsystem::SaveCopy(FWowAccountCopy Done)
{
	Call(TEXT("GET"), TEXT("/account/data"), nullptr, FWowFrontAnswer::CreateLambda([Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		if (!Error.IsEmpty())
		{
			Done.ExecuteIfBound(Error, FString());
			return;
		}
		FString Text;
		FJsonSerializer::Serialize(A.ToSharedRef(), TJsonWriterFactory<>::Create(&Text));
#if PLATFORM_DESKTOP
		const FString Folder = FString(FPlatformProcess::UserDir());  // (the player's Documents)
#else
		const FString Folder = FPaths::ProjectSavedDir() / TEXT("Account");
#endif
		const FString File = Folder / FString::Printf(TEXT("WorldOfWarriors-my-data-%s.json"), *FDateTime::Now().ToString(TEXT("%Y%m%d-%H%M")));
		const bool bKept = FFileHelper::SaveStringToFile(Text, *File, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM);
		Done.ExecuteIfBound(bKept ? FString() : FString(TEXT("online.err_no_file")), bKept ? File : FString());
	}));
}

void UWowAccountSubsystem::Erase(FWowAccountDone Done)
{
	const TSharedRef<FJsonObject> B = MakeShared<FJsonObject>();
	B->SetStringField(TEXT("confirm"), TEXT("delete"));
	Call(TEXT("POST"), TEXT("/account/delete"), B, FWowFrontAnswer::CreateWeakLambda(this, [this, Done](int32, const TSharedPtr<FJsonObject>&, const FString& Error) {
		if (Error.IsEmpty())
		{
			ForgetSecret();
			OnChanged.Broadcast();
		}
		Done.ExecuteIfBound(Error);
	}));
}

// ---- Other sign-ins --------------------------------------------------------------------------------

static TMap<FString, UWowAccountSubsystem::FShowSignIn>& SignIns()
{
	static TMap<FString, UWowAccountSubsystem::FShowSignIn> All;
	return All;
}

void UWowAccountSubsystem::Offer(const FString& Provider, FShowSignIn Show)
{
	SignIns().Add(Provider, MoveTemp(Show));
}

TArray<FString> UWowAccountSubsystem::Providers()
{
	TArray<FString> Names;
	SignIns().GetKeys(Names);
	return Names;
}

void UWowAccountSubsystem::Tie(const FString& Provider, FWowAccountDone Done)
{
	AskNonce(TDelegate<void(const FString&, const FString&)>::CreateWeakLambda(this, [this, Provider, Done](const FString& Error, const FString& Nonce) {
		const FShowSignIn* Show = SignIns().Find(Provider);
		if (!Error.IsEmpty() || !Show)
		{
			Done.ExecuteIfBound(Error.IsEmpty() ? FString(TEXT("online.err_provider_off")) : Error);
			return;
		}
		TWeakObjectPtr<UWowAccountSubsystem> Weak(this);
		(*Show)(Nonce, [Weak, Provider, Nonce, Done](const FString& SignedToken) {
			UWowAccountSubsystem* Me = Weak.Get();
			if (!Me || SignedToken.IsEmpty())
			{
				Done.ExecuteIfBound(FString());  // (closed by the player: nothing to say)
				return;
			}
			Me->UseSignIn(Provider, SignedToken, Nonce, false, Done);
		});
	}));
}

void UWowAccountSubsystem::AskNonce(TDelegate<void(const FString&, const FString&)> Done)
{
	Send(TEXT("POST"), TEXT("/auth/nonce"), nullptr, false, FWowFrontAnswer::CreateLambda([Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		FString Nonce;
		if (Error.IsEmpty())
		{
			A->TryGetStringField(TEXT("nonce"), Nonce);
		}
		Done.ExecuteIfBound(Error, Nonce);
	}));
}

void UWowAccountSubsystem::UseSignIn(const FString& Provider, const FString& SignedToken, const FString& Nonce, bool bOpen, FWowAccountDone Done)
{
	if (bOpen && IsOn() && Secret().IsEmpty())
	{
		Done.ExecuteIfBound(TEXT("online.err_no_key"));
		return;
	}
	const TSharedRef<FJsonObject> B = bOpen ? DeviceBody() : MakeShared<FJsonObject>();
	B->SetStringField(TEXT("provider"), Provider);
	B->SetStringField(TEXT("token"), SignedToken);
	B->SetStringField(TEXT("nonce"), Nonce);
	if (bOpen)
	{
		Send(TEXT("POST"), TEXT("/auth/identity"), B, false, FWowFrontAnswer::CreateWeakLambda(this, [this, Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
			Done.ExecuteIfBound(!Error.IsEmpty() ? Error : Opened(A) ? FString() : FString(TEXT("online.err_busy")));
		}));
		return;
	}
	Call(TEXT("POST"), TEXT("/account/links"), B, FWowFrontAnswer::CreateWeakLambda(this, [this, Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
		if (Error.IsEmpty())
		{
			Read(*A);
		}
		Done.ExecuteIfBound(Error);
	}));
}

void UWowAccountSubsystem::RemoveLink(const FString& Provider, FWowAccountDone Done)
{
	Call(TEXT("POST"), TEXT("/account/links/") + Provider + TEXT("/remove"), nullptr,
		FWowFrontAnswer::CreateWeakLambda(this, [this, Done](int32, const TSharedPtr<FJsonObject>& A, const FString& Error) {
			if (Error.IsEmpty())
			{
				Read(*A);
			}
			Done.ExecuteIfBound(Error);
		}));
}
