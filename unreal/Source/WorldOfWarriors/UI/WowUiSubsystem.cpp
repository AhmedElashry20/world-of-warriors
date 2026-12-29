#include "UI/WowUiSubsystem.h"

#include "Audio/WowSoundSet.h"
#include "Components/AudioComponent.h"
#include "Engine/Engine.h"
#include "Engine/GameInstance.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "EnhancedActionKeyMapping.h"
#include "EnhancedInputSubsystems.h"
#include "Framework/Application/IInputProcessor.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/PlayerController.h"
#include "InputAction.h"
#include "InputMappingContext.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/PackageName.h"
#include "ShaderCompiler.h"
#include "Sound/SoundClass.h"
#include "Sound/SoundMix.h"
#include "Sound/SoundWave.h"
#include "UI/WowCurtain.h"
#include "UI/WowStyle.h"
#include "UI/WowUiSet.h"
#include "UObject/UObjectGlobals.h"
#include "WorldOfWarriors.h"

bool UWowUiSubsystem::bPadInHand = false;
TWeakObjectPtr<UWowUiSubsystem> UWowUiSubsystem::Last;

namespace
{
	// Which hand touched something last; it takes nothing for itself.
	class FHands : public IInputProcessor
	{
	public:
		virtual void Tick(const float, FSlateApplication&, TSharedRef<ICursor>) override {}
		virtual bool HandleKeyDownEvent(FSlateApplication&, const FKeyEvent& E) override
		{
			UWowUiSubsystem::NotePad(E.GetKey().IsGamepadKey());
			return false;
		}
		virtual bool HandleAnalogInputEvent(FSlateApplication&, const FAnalogInputEvent& E) override
		{
			if (E.GetKey().IsGamepadKey() && FMath::Abs(E.GetAnalogValue()) > 0.4f)
			{
				UWowUiSubsystem::NotePad(true);
			}
			return false;
		}
		virtual bool HandleMouseMoveEvent(FSlateApplication&, const FPointerEvent& E) override
		{
			if (E.GetCursorDelta().SizeSquared() > 9.0)
			{
				UWowUiSubsystem::NotePad(false);
			}
			return false;
		}
		virtual bool HandleMouseButtonDownEvent(FSlateApplication&, const FPointerEvent&) override
		{
			UWowUiSubsystem::NotePad(false);
			return false;
		}
		virtual const TCHAR* GetDebugName() const override { return TEXT("WowHands"); }
	};

	const TCHAR* BotNames[] = {TEXT("easy"), TEXT("normal"), TEXT("hard")};

	FString PathOf(FName Map)
	{
		return TEXT("/Game/Maps/") + Map.ToString();
	}

	// Actions of a window of its own share keys with the fight on purpose.
	// (Up on the d-pad is the map in a match and a meal in Life mode's world.)
	std::string PlaceOf(const FString& Action, const FKey& Default)
	{
		if (Action == TEXT("Map") && Default.IsGamepadKey())
		{
			return "match";
		}
		return Action.StartsWith(TEXT("Sheet")) && Action != TEXT("Sheet") && Action != TEXT("SheetOnly") ? "sheet" : "";
	}
}

FString FWowMatchChoice::Options() const
{
	return FString::Printf(TEXT("game=%s?time=%s?squad=%d?bots=%s"), *Mode.ToString(), *Time.ToString(), Squad, BotNames[FMath::Clamp(Bots, 0, 2)]);
}

UWowUiSubsystem* UWowUiSubsystem::Get(const UObject* Context)
{
	const UWorld* World = GEngine ? GEngine->GetWorldFromContextObject(Context, EGetWorldErrorMode::ReturnNull) : nullptr;
	const UGameInstance* Game = World ? World->GetGameInstance() : nullptr;
	return Game ? Game->GetSubsystem<UWowUiSubsystem>() : nullptr;
}

bool UWowUiSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	return !IsRunningDedicatedServer() && Super::ShouldCreateSubsystem(Outer);
}

void UWowUiSubsystem::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	Last = this;
	if (FSlateApplication::IsInitialized())
	{
		Watcher = MakeShared<FHands>();
		FSlateApplication::Get().RegisterInputPreProcessor(Watcher);
	}
	// The recordings' classes: the wind and the desert under Ambience; what has none is Effects.
	const UWowUiSet* Set = UWowUiSet::Get();
	if (const UWowSoundSet* Sounds = Set ? GetDefault<UWowAudioSettings>()->SoundSet.LoadSynchronous() : nullptr)
	{
		for (const TPair<FName, USoundBase*>& S : Sounds->Sounds)
		{
			if (S.Value && !S.Value->SoundClassObject)
			{
				S.Value->SoundClassObject = Set->Classes.FindRef(S.Value->GetPathName().Contains(TEXT("/Ambience/")) ? FName("Ambience") : FName("Effects"));
			}
		}
	}
}

void UWowUiSubsystem::Deinitialize()
{
	DropCurtain();
	if (Watcher && FSlateApplication::IsInitialized())
	{
		FSlateApplication::Get().UnregisterInputPreProcessor(Watcher);
	}
	Watcher.Reset();
	Super::Deinitialize();
}

UWorld* UWowUiSubsystem::GetTickableGameObjectWorld() const
{
	return GetGameInstance() ? GetGameInstance()->GetWorld() : nullptr;
}

// ---------------------------------------------------------------- What is offered

const TArray<FWowOffer>& UWowUiSubsystem::Modes()
{
	static const TArray<FWowOffer> All = {
		{"tdm", TEXT("ui.mode.tdm"), TEXT("ui.mode.tdm_line"), "mode_tdm", "art_mode_tdm"},
		{"dom", TEXT("ui.mode.dom"), TEXT("ui.mode.dom_line"), "mode_dom", "art_mode_dom"},
		{"hp", TEXT("ui.mode.hp"), TEXT("ui.mode.hp_line"), "mode_hp", "art_mode_hp"},
		{"op", TEXT("ui.mode.op"), TEXT("ui.mode.op_line"), "mode_op", "art_mode_op"},
	};
	return All;
}

const FWowOffer* UWowUiSubsystem::FindMode(FName Id)
{
	return Modes().FindByPredicate([Id](const FWowOffer& O) { return O.Id == Id; });
}

const TArray<FWowOffer>& UWowUiSubsystem::Hours()
{
	static const TArray<FWowOffer> All = {
		{"morning", TEXT("ui.time.morning"), FString(), "time_morning"}, {"noon", TEXT("ui.time.noon"), FString(), "time_noon"},
		{"sunset", TEXT("ui.time.sunset"), FString(), "time_sunset"}, {"night", TEXT("ui.time.night"), FString(), "time_night"},
		{"rain", TEXT("ui.time.rain"), FString(), "time_rain"}, {"night_rain", TEXT("ui.time.night_rain"), FString(), "time_night_rain"},
	};
	return All;
}

TArray<FWowOffer> UWowUiSubsystem::Maps()
{
	static const TArray<FWowOffer> All = {
		{"Riyadh", TEXT("ui.map.riyadh"), TEXT("ui.map.riyadh_line"), "btn_map", "art_map_riyadh"},
		{"Test", TEXT("ui.map.test"), TEXT("ui.map.test_line"), "btn_aim", "art_mode_hp"},
	};
	return All.FilterByPredicate([](const FWowOffer& M) { return FPackageName::DoesPackageExist(PathOf(M.Id)); });
}

const TArray<int32>& UWowUiSubsystem::Squads()
{
	static const TArray<int32> All = {2, 3, 4, 5, 6};
	return All;
}

// ---------------------------------------------------------------- The way there

void UWowUiSubsystem::ShowCurtain(FName Map, FName Mode, FName Picture)
{
	UGameViewportClient* View = GetGameInstance() ? GetGameInstance()->GetGameViewportClient() : nullptr;
	if (!View || Curtain)
	{
		return;
	}
	const TArray<FWowOffer> Known = Maps();
	const FWowOffer* Place = Known.FindByPredicate([Map](const FWowOffer& M) { return M.Id == Map; });
	const FWowOffer* Way = FindMode(Mode);
	const bool bMenu = !Way;
	FText Under = Way ? WowUi::Str(Way->NameKey) : FText::GetEmpty();
	if (Way)
	{
		const FName Hour = UWowUserSettings::Get().LastTime;
		if (const FWowOffer* When = Hours().FindByPredicate([Hour](const FWowOffer& H) { return H.Id == Hour; }))
		{
			Under = FText::Format(INVTEXT("{0}  \u00B7  {1}"), Under, WowUi::Str(When->NameKey));
		}
	}
	Curtain = SNew(SWowCurtain).Picture(Picture).Icon(Way ? Way->Icon : NAME_None).Title(bMenu ? WowUi::Str(TEXT("game.title")) : Place ? WowUi::Str(Place->NameKey) : FText::GetEmpty())
		.Under(bMenu ? WowUi::Str(TEXT("ui.motto")) : Under).bAtOnce(bMenu && !GetTickableGameObjectWorld()->HasBegunPlay());
	View->AddViewportWidgetContent(Curtain.ToSharedRef(), 1000);
}

void UWowUiSubsystem::DropCurtain()
{
	UGameViewportClient* View = GetGameInstance() ? GetGameInstance()->GetGameViewportClient() : nullptr;
	if (Curtain && View)
	{
		View->RemoveViewportWidgetContent(Curtain.ToSharedRef());
	}
	Curtain.Reset();
	Leg = ELeg::None;
}

void UWowUiSubsystem::Travel(const FString& Map, const FString& Options)
{
	GoingTo = Map;
	GoingWith = Options;
	LeftBehind = GetTickableGameObjectWorld();
	Leg = ELeg::Shown;
	LegFrames = 0;
	LegAt = FPlatformTime::Seconds();
	if (UWorld* World = LeftBehind.Get(); World && World->IsPaused())
	{
		UGameplayStatics::SetGamePaused(World, false);
	}
}

void UWowUiSubsystem::StartMatch(const FWowMatchChoice& Choice)
{
	if (IsTravelling())
	{
		return;
	}
	PlayMusic(false);
	ShowCurtain(Choice.Map, Choice.Mode, Choice.Map == FName("Riyadh") ? FName("art_map_riyadh") : FName("art_loading"));
	Travel(PathOf(Choice.Map), Choice.Options());
}

void UWowUiSubsystem::GoToMenu()
{
	if (IsTravelling())
	{
		return;
	}
	ShowCurtain(NAME_None, NAME_None, "art_loading");
	Travel(PathOf(AWowMenuGameMode::StageMap()), TEXT("game=menu"));
}

void UWowUiSubsystem::Tick(float DeltaTime)
{
	UWorld* World = GetTickableGameObjectWorld();
	if (World && World->HasBegunPlay() && VolumesIn.Get() != World)
	{
		VolumesIn = World;
		ApplyVolumes();
	}
	// The menu's music, one track after another.
	if (bMusic && World && (!Music || !Music->IsPlaying()))
	{
		const UWowUiSet* Set = UWowUiSet::Get();
		if (Set && Set->Music.Num() > 0)
		{
			Track = Track < 0 ? FMath::RandHelper(Set->Music.Num()) : (Track + 1) % Set->Music.Num();
			Music = UGameplayStatics::CreateSound2D(World, Set->Music[Track], 1.f, 1.f, 0.f, nullptr, true, false);
			if (Music)
			{
				Music->bIsUISound = true;
				Music->FadeIn(1.6f, 1.f);
			}
		}
	}
	if (Leg == ELeg::None || !Curtain)
	{
		return;
	}
	++LegFrames;
	const double For = FPlatformTime::Seconds() - LegAt;
	const auto Next = [this](ELeg To) {
		Leg = To;
		LegFrames = 0;
		LegAt = FPlatformTime::Seconds();
	};
	switch (Leg)
	{
	case ELeg::Shown:
		if (Curtain->IsUp() && LegFrames > 2)
		{
			// The map's package read while the picture still moves (unless it is the one being left: its
			// objects are in use, and are read again when it is gone).
			const bool bSame = World && World->GetOutermost()->GetName() == GoingTo;
			Next(ELeg::Reading);
			if (!bSame)
			{
				TWeakObjectPtr<UWowUiSubsystem> Weak(this);
				LoadPackageAsync(GoingTo, FLoadPackageAsyncDelegate::CreateLambda([Weak](const FName&, UPackage* Package, EAsyncLoadingResult::Type) {
					if (UWowUiSubsystem* Me = Weak.Get(); Me && Me->Leg == ELeg::Reading)
					{
						Me->ReadAhead = Package;
						Me->ReadWorld = Package ? UWorld::FindWorldInPackage(Package) : nullptr;
						Me->LegFrames = -1;
					}
				}));
				LegFrames = 1;
			}
			else
			{
				LegFrames = -1;
			}
		}
		break;
	case ELeg::Reading:
	{
		const float Read = GetAsyncLoadPercentage(FName(*GoingTo));
		Curtain->SetShare(0.05f + 0.6f * FMath::Clamp(Read, 0.f, 100.f) / 100.f);
		if (LegFrames <= 0 || For > 120.0)
		{
			Curtain->SetShare(0.68f);
			Next(ELeg::Opening);
		}
		break;
	}
	case ELeg::Opening:
		if (LegFrames == 8 && World)
		{
			UGameplayStatics::OpenLevel(World, FName(*GoingTo), true, GoingWith);
		}
		if (World && World != LeftBehind.Get() && World->HasBegunPlay())
		{
			ReadAhead = nullptr;
			ReadWorld = nullptr;
			Next(ELeg::Settling);
		}
		else if (For > 180.0)
		{
			UE_LOG(LogWow, Error, TEXT("The map %s never came up"), *GoingTo);
			DropCurtain();
		}
		break;
	case ELeg::Settling:
	{
		Curtain->SetShare(FMath::Min(0.98f, 0.8f + 0.02f * LegFrames));
		const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		const bool bThere = PC && (PC->GetPawn() || PC->IsA<AWowMenuController>());
		bool bShaders = false;
#if WITH_EDITOR
		bShaders = GShaderCompilingManager && GShaderCompilingManager->IsCompiling() && For < 60.0;
#endif
		// (A second and a half: the light gathers and the streets' textures come in.)
		if (!bShaders && bThere && LegFrames > 20 && For > 1.5)
		{
			Curtain->SetShare(1.f);
			Next(ELeg::Lifting);
		}
		break;
	}
	case ELeg::Lifting:
		if (For > 0.25)
		{
			Curtain->Lift();
		}
		if (Curtain->IsGone())
		{
			DropCurtain();
		}
		break;
	default:
		break;
	}
}

// ---------------------------------------------------------------- Sound

void UWowUiSubsystem::Play(FName Sound, float Volume, float Pitch)
{
	const UWowUiSubsystem* Me = Last.Get();
	const UWowUiSet* Set = UWowUiSet::Get();
	UWorld* World = Me ? Me->GetTickableGameObjectWorld() : nullptr;
	USoundBase* const* Found = Set ? Set->Sounds.Find(Sound) : nullptr;
	if (World && Found && *Found)
	{
		UGameplayStatics::PlaySound2D(World, *Found, Volume, Pitch, 0.f, nullptr, nullptr, true);
	}
}

void UWowUiSubsystem::PlayMusic(bool bOn)
{
	if (bMusic == bOn)
	{
		return;
	}
	bMusic = bOn;
	if (!bOn && Music)
	{
		Music->FadeOut(1.2f, 0.f);
		Music = nullptr;
	}
}

void UWowUiSubsystem::ApplyVolumes()
{
	const UWowUiSet* Set = UWowUiSet::Get();
	UWorld* World = GetTickableGameObjectWorld();
	if (!Set || !Set->Mix || !World)
	{
		return;
	}
	const UWowUserSettings& S = UWowUserSettings::Get();
	const TPair<FName, float> Each[] = {{FName("Effects"), S.EffectsVolume}, {FName("Ambience"), S.AmbienceVolume}, {FName("Music"), S.MusicVolume},
		{FName("Voice"), S.VoiceVolume}, {FName("Interface"), S.EffectsVolume}};
	UGameplayStatics::PushSoundMixModifier(World, Set->Mix);
	for (const TPair<FName, float>& E : Each)
	{
		if (USoundClass* Class = Set->Classes.FindRef(E.Key))
		{
			// (The ear hears loudness by its square, near enough: half the slider sounds half as loud.)
			UGameplayStatics::SetSoundMixClassOverride(World, Set->Mix, Class, FMath::Square(E.Value * S.MasterVolume), 1.f, 0.05f, true);
		}
	}
}

// ---------------------------------------------------------------- The hands and the keys

void UWowUiSubsystem::NotePad(bool bPad)
{
	bPadInHand = bPad;
}

void UWowUiSubsystem::TakeKeys(UInputMappingContext* InContext)
{
	Context = InContext;
	SlotOfMapping.Reset();
	std::vector<Wow::Keys::Slot> Slots;
	for (const FEnhancedActionKeyMapping& M : Context->GetMappings())
	{
		// (The sticks and the mouse's own movement are not keys to change.)
		if (!M.Action || M.Key.IsAxis2D() || M.Key.IsAxis1D())
		{
			SlotOfMapping.Add(FString());
			continue;
		}
		const FString Action = M.Action->GetName();
		Slots.push_back({TCHAR_TO_UTF8(*Action), TCHAR_TO_UTF8(*M.Key.GetFName().ToString()), PlaceOf(Action, M.Key)});
		SlotOfMapping.Add(UTF8_TO_TCHAR(Slots.back().Id().c_str()));
	}
	Bound = Wow::Keys::Bindings(std::move(Slots));
	std::map<std::string, std::string> Saved;
	for (const TPair<FString, FString>& K : UWowUserSettings::Get().KeyChanges)
	{
		Saved[TCHAR_TO_UTF8(*K.Key)] = K.Value == TEXT("None") ? std::string() : std::string(TCHAR_TO_UTF8(*K.Value));
	}
	Bound.Load(Saved);
	ApplyKeys();
}

void UWowUiSubsystem::ApplyKeys()
{
	if (!Context)
	{
		return;
	}
	for (int32 I = 0; I < SlotOfMapping.Num() && I < Context->GetMappings().Num(); ++I)
	{
		if (!SlotOfMapping[I].IsEmpty())
		{
			Context->GetMapping(I).Key = KeyOf(SlotOfMapping[I]);
		}
	}
	if (const ULocalPlayer* Player = GetGameInstance() ? GetGameInstance()->GetFirstGamePlayer() : nullptr)
	{
		if (UEnhancedInputLocalPlayerSubsystem* Input = Player->GetSubsystem<UEnhancedInputLocalPlayerSubsystem>())
		{
			Input->RequestRebuildControlMappings();
		}
	}
}

FKey UWowUiSubsystem::KeyOf(const FString& Slot) const
{
	const std::string K = Bound.Key(TCHAR_TO_UTF8(*Slot));
	return K.empty() ? EKeys::Invalid : FKey(UTF8_TO_TCHAR(K.c_str()));
}

FKey UWowUiSubsystem::KeyFor(FName Action, bool bPad) const
{
	const std::string Name = TCHAR_TO_UTF8(*Action.ToString());
	for (const Wow::Keys::Slot& S : Bound.Slots())
	{
		if (S.Action == Name && Wow::Keys::IsPad(S.Default) == bPad)
		{
			const FKey K = KeyOf(UTF8_TO_TCHAR(S.Id().c_str()));
			if (K.IsValid())
			{
				return K;
			}
		}
	}
	return EKeys::Invalid;
}

FText UWowUiSubsystem::KeyName(const APlayerController* PC, uint32 Button)
{
	const UWowUiSubsystem* Ui = Get(PC);
	const FName Action(*FString::Printf(TEXT("Button%u"), Button));
	FKey K = Ui ? Ui->KeyFor(Action, UsingPad()) : EKeys::Invalid;
	K = K.IsValid() || !Ui ? K : Ui->KeyFor(Action, false);
	return K.IsValid() ? K.GetDisplayName(false) : FText::GetEmpty();
}

void UWowUiSubsystem::SaveKeys()
{
	if (UWowUserSettings* S = UWowUserSettings::Mutable())
	{
		S->KeyChanges.Reset();
		for (const auto& [Slot, Key] : Bound.Changes())
		{
			S->KeyChanges.Add(UTF8_TO_TCHAR(Slot.c_str()), Key.empty() ? FString(TEXT("None")) : FString(UTF8_TO_TCHAR(Key.c_str())));
		}
		S->Changed();
	}
	ApplyKeys();
}

void UWowUiSubsystem::Rebind(const FString& Slot, const FKey& Key)
{
	Losers.Reset();
	const std::string Id = TCHAR_TO_UTF8(*Slot);
	if (!Key.IsValid())
	{
		Bound.Clear(Id);
	}
	else
	{
		for (const std::string& L : Bound.Bind(Id, TCHAR_TO_UTF8(*Key.GetFName().ToString())))
		{
			Losers.Add(UTF8_TO_TCHAR(L.c_str()));
		}
	}
	SaveKeys();
}

void UWowUiSubsystem::ResetKeys()
{
	Losers.Reset();
	Bound.Reset();
	SaveKeys();
}
