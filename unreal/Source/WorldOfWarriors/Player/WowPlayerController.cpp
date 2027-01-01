#include "Player/WowPlayerController.h"

#include "Audio/WowSoundSubsystem.h"
#include "Combat/WowPickup.h"
#include "Combat/WowLootSubsystem.h"
#include "Combat/WowWeaponComponent.h"

#include "EnhancedInputComponent.h"
#include "EnhancedInputSubsystems.h"
#include "EnhancedPlayerInput.h"
#include "Game/WowGameState.h"
#include "Game/WowModes.h"
#include "InputAction.h"
#include "InputMappingContext.h"
#include "InputModifiers.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowChute.h"
#include "EngineUtils.h"
#include "Player/WowDeathView.h"
#include "Player/WowHands.h"
#include "Player/WowInputFrame.h"
#include "Rules/WowCombat.h"
#include "Survival/WowInteractable.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowUiSet.h"
#include "UI/WowUiSubsystem.h"
#include "World/WowDoors.h"
#include "World/WowLivingNpc.h"
#include "Components/AudioComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Sound/SoundWaveProcedural.h"
#include "TimerManager.h"

AWowPlayerController::AWowPlayerController()
{
	bShowMouseCursor = false;
	DeathView = CreateDefaultSubobject<UWowDeathView>(TEXT("DeathView"));
}

UInputAction* AWowPlayerController::MakeAction(const TCHAR* Name, bool bAxis2D)
{
	UInputAction* A = NewObject<UInputAction>(this, Name);
	A->ValueType = bAxis2D ? EInputActionValueType::Axis2D : EInputActionValueType::Boolean;
	return A;
}

void AWowPlayerController::SetupInputComponent()
{
	Super::SetupInputComponent();
	Context = NewObject<UInputMappingContext>(this, TEXT("WowDefaultContext"));

	// Move: WASD and the left stick (Enhanced Input's Y is forward).
	MoveAction = MakeAction(TEXT("Move"), true);
	{
		FEnhancedActionKeyMapping& W = Context->MapKey(MoveAction, EKeys::W);
		W.Modifiers.Add(NewObject<UInputModifierSwizzleAxis>(this));
		FEnhancedActionKeyMapping& S = Context->MapKey(MoveAction, EKeys::S);
		S.Modifiers.Add(NewObject<UInputModifierSwizzleAxis>(this));
		S.Modifiers.Add(NewObject<UInputModifierNegate>(this));
		FEnhancedActionKeyMapping& A = Context->MapKey(MoveAction, EKeys::A);
		A.Modifiers.Add(NewObject<UInputModifierNegate>(this));
		Context->MapKey(MoveAction, EKeys::D);
		Context->MapKey(MoveAction, EKeys::Gamepad_Left2D);
	}
	// Look: the mouse (so far a count) and the right stick (so fast at its end).
	LookAction = MakeAction(TEXT("Look"), true);
	Context->MapKey(LookAction, EKeys::Mouse2D);
	StickAction = MakeAction(TEXT("Stick"), true);
	{
		FEnhancedActionKeyMapping& Right = Context->MapKey(StickAction, EKeys::Gamepad_Right2D);
		UInputModifierDeadZone* Still = NewObject<UInputModifierDeadZone>(this);
		Still->LowerThreshold = 0.12f;
		Right.Modifiers.Add(Still);
	}

	// Held buttons, by the rules' bits (the test bed's keys).
	struct FKeyBit
	{
		FKey Key;
		uint32 Bit;
	};
	const FKeyBit Keys[] = {
		{EKeys::SpaceBar, Wow::Input::Jump}, {EKeys::Gamepad_FaceButton_Bottom, Wow::Input::Jump},
		{EKeys::LeftShift, Wow::Input::Sprint}, {EKeys::Gamepad_LeftThumbstick, Wow::Input::Sprint},
		{EKeys::C, Wow::Input::Crouch}, {EKeys::Gamepad_FaceButton_Right, Wow::Input::Crouch},
		{EKeys::LeftAlt, Wow::Input::Walk},
		{EKeys::LeftMouseButton, Wow::Input::Fire}, {EKeys::Gamepad_RightTrigger, Wow::Input::Fire},
		{EKeys::RightMouseButton, Wow::Input::Aim}, {EKeys::Gamepad_LeftTrigger, Wow::Input::Aim},
		{EKeys::R, Wow::Input::Reload}, {EKeys::Gamepad_FaceButton_Left, Wow::Input::Reload},
		{EKeys::Z, Wow::Input::Prone},
		{EKeys::Q, Wow::Input::LeanLeft}, {EKeys::E, Wow::Input::LeanRight},
		{EKeys::G, Wow::Input::Grenade}, {EKeys::Gamepad_RightShoulder, Wow::Input::Grenade},
		{EKeys::F, Wow::Input::Use},
		{EKeys::B, Wow::Input::Heal},
		{EKeys::L, Wow::Input::FireMode},
		{EKeys::J, Wow::Input::Boost},
		{EKeys::MiddleMouseButton, Wow::Input::Melee}, {EKeys::Gamepad_RightThumbstick, Wow::Input::Melee},
	};
	TMap<uint32, UInputAction*> ByBit;
	for (const FKeyBit& K : Keys)
	{
		UInputAction*& Action = ByBit.FindOrAdd(K.Bit);
		if (!Action)
		{
			Action = MakeAction(*FString::Printf(TEXT("Button%u"), K.Bit), false);
			Buttons.Add(Action, static_cast<int32>(K.Bit));
		}
		Context->MapKey(Action, K.Key);
	}
	// The weapons: 1 the long gun, 2 the pistol, 3 a second long gun; the wheel (the gamepad's top button)
	// goes from one to the next; 4 puts the weapon away. K looks the weapon over, P picks the next long
	// gun there is (for the next life).
	UInputAction* One = MakeAction(TEXT("Primary"), false);
	UInputAction* Two = MakeAction(TEXT("Pistol"), false);
	UInputAction* Three = MakeAction(TEXT("Second"), false);
	UInputAction* Last = MakeAction(TEXT("LastWeapon"), false);
	UInputAction* Away = MakeAction(TEXT("Holster"), false);
	UInputAction* Over = MakeAction(TEXT("LookOver"), false);
	UInputAction* Pick = MakeAction(TEXT("PickGun"), false);
	Context->MapKey(One, EKeys::One);
	Context->MapKey(Two, EKeys::Two);
	Context->MapKey(Three, EKeys::Three);
	Context->MapKey(Last, EKeys::MouseScrollUp);
	Context->MapKey(Away, EKeys::Four);
	Context->MapKey(Over, EKeys::K);
	Context->MapKey(Pick, EKeys::P);
	// Each kind of healing by its own key (B picks for itself): 5 a bandage, 6 a first-aid kit, 7 a syringe, 8 pills.
	UInputAction* Bandage = MakeAction(TEXT("Bandage"), false);
	UInputAction* Kit = MakeAction(TEXT("Kit"), false);
	UInputAction* Syringe = MakeAction(TEXT("Syringe"), false);
	UInputAction* Pills = MakeAction(TEXT("Pills"), false);
	Context->MapKey(Bandage, EKeys::Five);
	Context->MapKey(Kit, EKeys::Six);
	Context->MapKey(Syringe, EKeys::Seven);
	Context->MapKey(Pills, EKeys::Eight);
	// Life mode: X eats the best food carried, H drinks from the flask (asked of the server).
	UInputAction* Eat = MakeAction(TEXT("Eat"), false);
	UInputAction* Drink = MakeAction(TEXT("Drink"), false);
	Context->MapKey(Eat, EKeys::X);
	Context->MapKey(Drink, EKeys::H);
	Context->MapKey(Eat, EKeys::Gamepad_DPad_Up);
	Context->MapKey(Drink, EKeys::Gamepad_DPad_Down);
	// V: seen from behind the shoulder, or by the soldier's own eyes again.
	UInputAction* Behind = MakeAction(TEXT("ThirdPerson"), false);
	Context->MapKey(Behind, EKeys::V);
	// Tab (the gamepad's view button) holds up the score table in a match and opens the character sheet
	// in Life mode's world; I the sheet anywhere; M (up on the d-pad) the whole map.
	UInputAction* Board = MakeAction(TEXT("Sheet"), false);
	Context->MapKey(Board, EKeys::Tab);
	Context->MapKey(Board, EKeys::Gamepad_Special_Left);
	UInputAction* Sheet = MakeAction(TEXT("SheetOnly"), false);
	Context->MapKey(Sheet, EKeys::I);
	UInputAction* Map = MakeAction(TEXT("Map"), false);
	Context->MapKey(Map, EKeys::M);
	Context->MapKey(Map, EKeys::Gamepad_DPad_Up);
	// T (right on the d-pad) takes another kind of grenade; the wheel the next gun.
	UInputAction* Kind = MakeAction(TEXT("GrenadeKind"), false);
	Context->MapKey(Kind, EKeys::T);
	Context->MapKey(Kind, EKeys::Gamepad_DPad_Right);
	UInputAction* NextGun = MakeAction(TEXT("NextGun"), false);
	Context->MapKey(NextGun, EKeys::MouseScrollDown);
	Context->MapKey(NextGun, EKeys::Gamepad_FaceButton_Top);
	// The sheet with a gamepad (its "+" buttons are for the mouse): while it is open the d-pad's up
	// and down choose an attribute (eating and drinking wait) and right spends a free point on it.
	UInputAction* SheetUp = MakeAction(TEXT("SheetUp"), false);
	UInputAction* SheetDown = MakeAction(TEXT("SheetDown"), false);
	UInputAction* SheetSpend = MakeAction(TEXT("SheetSpend"), false);
	Context->MapKey(SheetUp, EKeys::Gamepad_DPad_Up);
	Context->MapKey(SheetDown, EKeys::Gamepad_DPad_Down);
	Context->MapKey(SheetSpend, EKeys::Gamepad_DPad_Right);
	// N (the gamepad's d-pad left) puts the night-vision goggles down or up, when carried.
	UInputAction* Nvg = MakeAction(TEXT("NightVision"), false);
	Context->MapKey(Nvg, EKeys::N);
	Context->MapKey(Nvg, EKeys::Gamepad_DPad_Left);

	// (Not among the keys to change, so no action of its own: the way out is always where it was.)
	InputComponent->BindKey(EKeys::Escape, IE_Pressed, this, &AWowPlayerController::OpenPause);
	InputComponent->BindKey(EKeys::Gamepad_Special_Right, IE_Pressed, this, &AWowPlayerController::OpenPause);
	if (UEnhancedInputComponent* EIC = Cast<UEnhancedInputComponent>(InputComponent))
	{
		EIC->BindAction(MoveAction, ETriggerEvent::Triggered, this, &AWowPlayerController::OnMove);
		EIC->BindAction(MoveAction, ETriggerEvent::Completed, this, &AWowPlayerController::OnMove);
		EIC->BindAction(LookAction, ETriggerEvent::Triggered, this, &AWowPlayerController::OnLook);
		EIC->BindAction(StickAction, ETriggerEvent::Triggered, this, &AWowPlayerController::OnStick);
		EIC->BindAction(One, ETriggerEvent::Started, this, &AWowPlayerController::OnPrimary);
		EIC->BindAction(Two, ETriggerEvent::Started, this, &AWowPlayerController::OnPistol);
		EIC->BindAction(Three, ETriggerEvent::Started, this, &AWowPlayerController::OnSecond);
		EIC->BindAction(Last, ETriggerEvent::Started, this, &AWowPlayerController::OnLast);
		EIC->BindAction(Away, ETriggerEvent::Started, this, &AWowPlayerController::OnHolster);
		EIC->BindAction(Over, ETriggerEvent::Started, this, &AWowPlayerController::OnLookOver);
		EIC->BindAction(Pick, ETriggerEvent::Started, this, &AWowPlayerController::OnPickGun);
		EIC->BindAction(Bandage, ETriggerEvent::Started, this, &AWowPlayerController::OnHealWith, FName("bandage"));
		EIC->BindAction(Kit, ETriggerEvent::Started, this, &AWowPlayerController::OnHealWith, FName("kit"));
		EIC->BindAction(Syringe, ETriggerEvent::Started, this, &AWowPlayerController::OnHealWith, FName("syringe"));
		EIC->BindAction(Pills, ETriggerEvent::Started, this, &AWowPlayerController::OnHealWith, FName("pills"));
		EIC->BindAction(Eat, ETriggerEvent::Started, this, &AWowPlayerController::OnEat);
		EIC->BindAction(Drink, ETriggerEvent::Started, this, &AWowPlayerController::OnDrink);
		EIC->BindAction(Behind, ETriggerEvent::Started, this, &AWowPlayerController::OnThirdPerson);
		EIC->BindAction(Sheet, ETriggerEvent::Started, this, &AWowPlayerController::OnSheet);
		EIC->BindAction(Board, ETriggerEvent::Started, this, &AWowPlayerController::OnBoard);
		EIC->BindAction(Board, ETriggerEvent::Completed, this, &AWowPlayerController::OnBoardOff);
		EIC->BindAction(Map, ETriggerEvent::Started, this, &AWowPlayerController::OnMap);
		EIC->BindAction(Kind, ETriggerEvent::Started, this, &AWowPlayerController::OnGrenadeKind);
		EIC->BindAction(NextGun, ETriggerEvent::Started, this, &AWowPlayerController::OnNextGun);
		EIC->BindAction(Nvg, ETriggerEvent::Started, this, &AWowPlayerController::OnNightVision);
		EIC->BindAction(SheetUp, ETriggerEvent::Started, this, &AWowPlayerController::OnSheetUp);
		EIC->BindAction(SheetDown, ETriggerEvent::Started, this, &AWowPlayerController::OnSheetDown);
		EIC->BindAction(SheetSpend, ETriggerEvent::Started, this, &AWowPlayerController::OnSheetSpend);
	}
	// (The gamepad's buttons are the hands': its layouts, its taps and holds.)
	UWowHands::TakePad(Context);
	if (UEnhancedInputLocalPlayerSubsystem* Sub = ULocalPlayer::GetSubsystem<UEnhancedInputLocalPlayerSubsystem>(GetLocalPlayer()))
	{
		Sub->AddMappingContext(Context, 0);
	}
	// The keys the player changed (UWowUserSettings::KeyChanges) take their places.
	if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(this))
	{
		Ui->TakeKeys(Context);
	}
}

void AWowPlayerController::ClientFlash_Implementation(float Strength, float Seconds)
{
	FlashStrength = Strength;
	FlashFor = Seconds;
	FlashAt = GetWorld()->GetTimeSeconds();
}

void AWowPlayerController::PawnLeavingGame()
{
	if (AWowLifeGameMode* Life = GetWorld() ? GetWorld()->GetAuthGameMode<AWowLifeGameMode>() : nullptr)
	{
		// Its gear and state are kept, and a living body stays a while (unpossessed: Super has
		// nothing left to destroy).
		Life->Leave(this);
	}
	Super::PawnLeavingGame();
}

void AWowPlayerController::OnSheet()
{
	if (IsTalkOpen())
	{
		return;
	}
	bSheetOpen = !bSheetOpen;
	SetShowMouseCursor(bSheetOpen);
	if (bSheetOpen)
	{
		FInputModeGameAndUI Mode;
		Mode.SetHideCursorDuringCapture(false);
		Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
		SetInputMode(Mode);
	}
	else
	{
		SetInputMode(FInputModeGameOnly());
	}
}

void AWowPlayerController::UiMode(bool bUi)
{
	SetShowMouseCursor(bUi);
	if (bUi)
	{
		// The keys go to the window (typing W does not walk); nothing stays held from before.
		FlushPressedKeys();
		SetInputMode(FInputModeUIOnly());
	}
	else
	{
		SetInputMode(FInputModeGameOnly());
	}
}

void AWowPlayerController::ClientOpenTalk_Implementation(FName Npc)
{
	if (bSheetOpen)
	{
		OnSheet();  // one window at a time
	}
	if (TalkWith != Npc)
	{
		Talk.Reset();
		Offer.Reset();
	}
	TalkWith = Npc;
	bTalkWaiting = false;
	UiMode(true);
}

void AWowPlayerController::CloseTalk()
{
	if (TalkWith.IsNone())
	{
		return;
	}
	TalkWith = NAME_None;
	bTalkWaiting = false;
	UiMode(false);
}

void AWowPlayerController::SayLine(const FString& Text)
{
	const FString Line = Text.TrimStartAndEnd();
	if (TalkWith.IsNone() || bTalkWaiting || Line.IsEmpty())
	{
		return;
	}
	Talk.Add({true, FText::FromString(Line)});
	if (Talk.Num() > TalkKeep)
	{
		Talk.RemoveAt(0, Talk.Num() - TalkKeep);
	}
	bTalkWaiting = true;
	ServerLivingSay(TalkWith, Line);
}

void AWowPlayerController::AnswerOffer(bool bAccept)
{
	if (!Offer.IsSet())
	{
		return;
	}
	ServerLivingAnswer(Offer->Id, bAccept);
	Offer.Reset();
}

void AWowPlayerController::ClientLivingReply_Implementation(FName Npc, const FString& Say, bool bCanned, const FString& Error, const FWowTalkCard& Card,
	bool bCard)
{
	bTalkWaiting = false;
	if (Npc != TalkWith)
	{
		return;  // closed or another person meanwhile
	}
	const FName Table(TEXT("WowStrings"));
	FText Line;
	if (!Error.IsEmpty())
	{
		Line = FText::FromStringTable(Table, Error);
	}
	else
	{
		Line = bCanned ? FText::FromStringTable(Table, Say) : FText::FromString(Say);
		Line = FText::Format(INVTEXT("{0}: {1}"), AWowLivingNpc::NameOf(Npc), Line);
	}
	Talk.Add({false, Line});
	if (Talk.Num() > TalkKeep)
	{
		Talk.RemoveAt(0, Talk.Num() - TalkKeep);
	}
	if (bCard)
	{
		Offer = Card;
	}
}

void AWowPlayerController::ClientLivingVoice_Implementation(FName Npc, int32 Line, int32 Part, int32 Parts, const TArray<uint8>& Bytes)
{
	// (An older line arriving after a newer one has played: dropped.)
	if (Line <= VoiceLineDone || !VoiceParts.Add(Line, Part, Parts, Bytes.GetData(), static_cast<std::size_t>(Bytes.Num())))
	{
		return;  // more to come (or a broken line: dropped)
	}
	VoiceLineDone = Line;
	int Rate = 0;
	std::vector<std::int16_t> Samples;
	const std::vector<std::uint8_t>& Whole = VoiceParts.Bytes();
	const bool bDecoded = Wow::Voice::Decode(Whole.data(), Whole.size(), Rate, Samples);
	VoiceParts.Reset();
	if (!bDecoded || Samples.empty())
	{
		return;
	}
	USoundWaveProcedural* Wave = NewObject<USoundWaveProcedural>(this);
	Wave->SetSampleRate(Rate);
	Wave->NumChannels = 1;
	Wave->Duration = static_cast<float>(Samples.size()) / static_cast<float>(Rate);
	Wave->SoundGroup = SOUNDGROUP_Voice;
	if (const UWowUiSet* Ui = UWowUiSet::Get())
	{
		Wave->SoundClassObject = Ui->Classes.FindRef(FName("Voice"));  // (the settings' voices)
	}
	Wave->bLooping = false;
	Wave->QueueAudio(reinterpret_cast<const uint8*>(Samples.data()), static_cast<int32>(Samples.size() * sizeof(std::int16_t)));
	// One line at a time: the last one stops.
	if (IsValid(VoicePlaying))
	{
		VoicePlaying->Stop();
	}
	// From the person (heard where they stand, fading like any near sound), else as a plain sound.
	const UWowSoundSubsystem* Sounds = GetWorld() ? GetWorld()->GetSubsystem<UWowSoundSubsystem>() : nullptr;
	if (const AWowLivingNpc* Person = AWowLivingNpc::Find(GetWorld(), Npc))
	{
		VoicePlaying = UGameplayStatics::SpawnSoundAtLocation(this, Wave, Person->GetActorLocation() + FVector(0.0, 0.0, 160.0), FRotator::ZeroRotator,
			1.f, 1.f, 0.f, Sounds ? Sounds->NearFade() : nullptr);
	}
	else
	{
		VoicePlaying = UGameplayStatics::SpawnSound2D(this, Wave);
	}
	// A procedural wave plays silence once its queue is spent: stopped when the line is over.
	TWeakObjectPtr<UAudioComponent> Playing = VoicePlaying;
	FTimerHandle Stop;
	GetWorldTimerManager().SetTimer(Stop, FTimerDelegate::CreateWeakLambda(this, [Playing]() {
		if (UAudioComponent* C = Playing.Get())
		{
			C->Stop();
		}
	}), Wave->Duration + 0.2f, false);
}

bool AWowPlayerController::IsAbandonArmed() const
{
	return GetWorld() && GetWorld()->GetTimeSeconds() - AbandonArmedAt < AbandonConfirmSeconds;
}

void AWowPlayerController::AbandonMission()
{
	if (!IsAbandonArmed())
	{
		AbandonArmedAt = GetWorld() ? GetWorld()->GetTimeSeconds() : 0.0;
		return;
	}
	AbandonArmedAt = -100.0;
	ServerLivingAbandon();
}

void AWowPlayerController::ServerLivingAbandon_Implementation()
{
	if (AWowLifeGameMode* Life = GetWorld() ? GetWorld()->GetAuthGameMode<AWowLifeGameMode>() : nullptr)
	{
		Life->LivingAbandon(this);
	}
}

void AWowPlayerController::ServerLivingSay_Implementation(FName Npc, const FString& Text)
{
	if (AWowLifeGameMode* Life = GetWorld() ? GetWorld()->GetAuthGameMode<AWowLifeGameMode>() : nullptr)
	{
		Life->LivingSay(this, Npc, Text);
	}
	else
	{
		ClientLivingReply(Npc, FString(), false, TEXT("living.npc_busy"), FWowTalkCard(), false);
	}
}

void AWowPlayerController::ServerLivingAnswer_Implementation(const FString& MissionId, bool bAccept)
{
	if (AWowLifeGameMode* Life = GetWorld() ? GetWorld()->GetAuthGameMode<AWowLifeGameMode>() : nullptr)
	{
		Life->LivingAnswer(this, MissionId, bAccept);
	}
}

void AWowPlayerController::SpendPoint(int32 Attribute)
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	UWowVitalsComponent* V = S ? S->GetVitals() : nullptr;
	if (V && Attribute >= 0 && Attribute < static_cast<int32>(Wow::Attr::Count))
	{
		V->ServerSpendPoint(static_cast<uint8>(Attribute));
	}
}

void AWowPlayerController::OnSheetUp()
{
	if (bSheetOpen)
	{
		const int32 N = static_cast<int32>(Wow::Attr::Count);
		SheetChoice = (SheetChoice + N - 1) % N;
	}
}

void AWowPlayerController::OnSheetDown()
{
	if (bSheetOpen)
	{
		SheetChoice = (SheetChoice + 1) % static_cast<int32>(Wow::Attr::Count);
	}
}

void AWowPlayerController::OnSheetSpend()
{
	if (bSheetOpen)
	{
		SpendPoint(SheetChoice);
	}
}

void AWowPlayerController::OnHealWith(FName Kind)
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (S && S->IsAlive() && !S->HandsBusy() && S->GetWeapon())
	{
		S->GetWeapon()->HealWith(Kind);
	}
}

void AWowPlayerController::OnEat()
{
	if (bSheetOpen)
	{
		return;  // (the d-pad is choosing on the sheet)
	}
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (UWowVitalsComponent* V = S ? S->GetVitals() : nullptr)
	{
		V->ServerEatBest();
	}
}

void AWowPlayerController::OnNightVision()
{
	if (AWowCharacter* S = GetPawn<AWowCharacter>())
	{
		S->ServerNightVision(!S->IsNightVisionOn());
	}
}

void AWowPlayerController::OnDrink()
{
	if (bSheetOpen)
	{
		return;
	}
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (UWowVitalsComponent* V = S ? S->GetVitals() : nullptr)
	{
		V->ServerDrinkFlask();
	}
}

void AWowPlayerController::OnThirdPerson()
{
	if (!bSheetOpen && !IsTalkOpen())
	{
		bThirdPerson = !bThirdPerson;
	}
}

void AWowPlayerController::ClientDied_Implementation(AWowCharacter* By, FName With, bool bHead)
{
	DeathView->Died(GetPawn<AWowCharacter>(), By, With, bHead);
}

void AWowPlayerController::ClientSquadRadio_Implementation(const FWowRadioCall& Call)
{
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		GS->OnRadio.Broadcast(Call);
	}
}

void AWowPlayerController::ClientRadio_Implementation(FName Who, FName Say)
{
	const FName Table(TEXT("WowStrings"));
	FFormatNamedArguments Args;
	Args.Add(TEXT("who"), FText::FromStringTable(Table, Who.ToString()));
	Args.Add(TEXT("say"), FText::FromStringTable(Table, Say.ToString()));
	Toast = FText::Format(FText::FromStringTable(Table, TEXT("story.radio")), Args);
	ToastAt = GetWorld()->GetTimeSeconds();
}

void AWowPlayerController::ClientToast_Implementation(const FString& Key, FName Item, int32 Number)
{
	const FName Table(TEXT("WowStrings"));
	FFormatNamedArguments Args;
	Args.Add(TEXT("item"), Item.IsNone() ? FText::GetEmpty() : FText::FromStringTable(Table, Item.ToString()));
	Args.Add(TEXT("ml"), FText::AsNumber(Number));
	Args.Add(TEXT("n"), FText::AsNumber(Number));
	Args.Add(TEXT("hours"), FText::AsNumber(Number));
	Args.Add(TEXT("age"), FText::AsNumber(Number));
	Toast = FText::Format(FText::FromStringTable(Table, Key), Args);
	ToastAt = GetWorld()->GetTimeSeconds();
}

void AWowPlayerController::RefreshPrompt()
{
	const double Now = GetWorld()->GetTimeSeconds();
	if (PromptAt >= 0.0 && Now - PromptAt < 0.1)
	{
		return;
	}
	PromptAt = Now;
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (TellDown(S))
	{
		return;
	}
	// (In deep water or asleep, F does nothing: no prompt.)
	const AWowInteractable* Thing = S && !S->HandsBusy() ? AWowInteractable::Nearest(S) : nullptr;
	const FText P = Thing ? Thing->Prompt(S) : FText::GetEmpty();
	Prompt = P;  // (the HUD draws the key beside it)
	bPromptKey = true;
	if (P.IsEmpty() && S)
	{
		// The plane and the canopy, then what lies within reach, by its name.
		const FText Air = S->GetChute() ? S->GetChute()->Hint() : FText::GetEmpty();
		bPromptKey = Air.IsEmpty();
		const UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>();
		const AWowPickup* Lying = Air.IsEmpty() && Loot && !S->HandsBusy() ? Loot->Before(S) : nullptr;
		Prompt = Lying ? Lying->Name() : Air;
		const AWowDoors* Doors = Prompt.IsEmpty() ? AWowDoors::Of(GetWorld()) : nullptr;
		Prompt = Doors ? Doors->Prompt(S) : Prompt;
	}
}

bool AWowPlayerController::TellDown(const AWowCharacter* S)
{
	const FName Table(TEXT("WowStrings"));
	FFormatNamedArguments Args;
	const bool bDownNow = S && S->IsAlive() && S->IsKnocked();
	if (bDownNow)
	{
		// He waits for a mate, and sees how far that one has got.
		Args.Add(TEXT("p"), FText::AsNumber(FMath::RoundToInt(S->ReviveShare() * 100.f)));
		Toast = FText::Format(FText::FromStringTable(Table, TEXT("range.knocked")), Args);
		ToastAt = GetWorld()->GetTimeSeconds();
		Prompt = FText::GetEmpty();
	}
	else if (bToldDown)
	{
		ToastAt = -1000.0;
	}
	bToldDown = bDownNow;
	const AWowPlayerState* Mine = GetPlayerState<AWowPlayerState>();
	if (bDownNow || !S || !S->IsAlive() || !Mine || Mine->Team < 0)
	{
		return bDownNow;
	}
	// A mate down at his side: Use held raises him.
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* PS = It->IsAlive() && It->IsKnocked() ? It->GetPlayerState<AWowPlayerState>() : nullptr;
		if (PS && PS->Team == Mine->Team && FVector::Dist(It->FeetLocation(), S->FeetLocation()) <= Wow::Downed::ReviveReach * 100.0)
		{
			Args.Add(TEXT("key"), INVTEXT("[F]"));
			Args.Add(TEXT("name"), FText::FromString(PS->GetPlayerName()));
			Args.Add(TEXT("p"), FText::AsNumber(FMath::RoundToInt(It->ReviveShare() * 100.f)));
			Prompt = FText::Format(FText::FromStringTable(Table, TEXT("range.revive")), Args);
			return true;
		}
	}
	return false;
}

FText AWowPlayerController::ToastText() const
{
	return GetWorld() && GetWorld()->GetTimeSeconds() - ToastAt < ToastSeconds ? Toast : FText::GetEmpty();
}

void AWowPlayerController::ClientHitConfirm_Implementation(bool bHead, bool bKilled, bool bArmour)
{
	NoteHit(bHead, bKilled, bArmour);
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->Handling({Wow::Sound::HitCue(bHead, bKilled)});
	}
	if (UWowHands* Hands = UWowHands::Of(this))
	{
		Hands->Felt(bKilled ? Wow::Feel::What::Kill : (bHead ? Wow::Feel::What::Head : Wow::Feel::What::Hit));
	}
}

float AWowPlayerController::FlashWhite() const
{
	// Held for the first third, then fading (the test bed's RangeHud.flash_white).
	const double Since = GetWorld()->GetTimeSeconds() - FlashAt;
	if (FlashFor <= 0.f || Since >= FlashFor)
	{
		return 0.f;
	}
	const double Hold = FlashFor / 3.0;
	return static_cast<float>(Since < Hold ? FlashStrength : FlashStrength * (1.0 - (Since - Hold) / (FlashFor - Hold)));
}

void AWowPlayerController::OnMove(const FInputActionValue& Value)
{
	MoveValue = Value.Get<FVector2D>();
}


void AWowPlayerController::PlayerTick(float DeltaTime)
{
	Super::PlayerTick(DeltaTime);
	AWowCharacter* Soldier = GetPawn<AWowCharacter>();
	if (IsLocalController())
	{
		CountMatch();
	}
	if (!Soldier || !IsLocalController())
	{
		return;
	}
	RefreshPrompt();
	TellChoices();
	FWowInputFrame Frame;
	// The rules' stick: X right, Y back.
	Frame.Move = FVector2D(static_cast<float>(MoveValue.X), static_cast<float>(-MoveValue.Y));
	const FRotator View = GetControlRotation();
	Frame.Yaw = static_cast<float>(View.Yaw);
	Frame.Pitch = static_cast<float>(View.Pitch);
	if (const UEnhancedPlayerInput* EPI = Cast<UEnhancedPlayerInput>(PlayerInput))
	{
		for (const TPair<UInputAction*, int32>& B : Buttons)
		{
			if (EPI->GetActionValue(B.Key).Get<bool>())
			{
				Frame.Buttons |= static_cast<uint32>(B.Value);
			}
		}
	}
	// The sheet open: the hands rest (a click on its buttons is not a shot); the legs still walk.
	if (bSheetOpen)
	{
		Frame.Buttons = 0;
	}
	Frame.Buttons = ScreenButtons(Frame.Buttons, DeltaTime);
	TellMode();
	if (UWowHands* Hands = UWowHands::Of(this))
	{
		Frame.Buttons = Hands->Finish(*this, Frame.Buttons, Frame.Move);
	}
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		Frame.ViewTick = GS->ViewTick();
	}
	// Movement every rendered frame (the movement component sends and replays it itself).
	Soldier->ApplyInput(Frame, DeltaTime);
	// The weapons at a fixed 60 a second, whatever the frame rate: the server steps each frame it
	// gets by exactly that much, so a 30 fps client fires as fast as a 144 fps one and a click
	// shorter than a frame is never lost (it is held into the next weapon tick).
	FrameAccumulator = FMath::Min(FrameAccumulator + DeltaTime, 4.0 / AWowCharacter::PoseRate);
	HeldSinceTick |= Frame.Buttons;
	while (FrameAccumulator >= 1.0 / AWowCharacter::PoseRate)
	{
		FrameAccumulator -= 1.0 / AWowCharacter::PoseRate;
		FWowInputFrame Step = Frame;
		Step.Seq = ++Seq;
		Step.Buttons |= HeldSinceTick;
		if (Soldier->IsSeenFromBehind())
		{
			// The shot leaves the soldier's eye, for the point under the crosshair of the view behind it.
			const FRotator Aim = Soldier->ShoulderAim();
			Step.Yaw = static_cast<float>(Aim.Yaw);
			Step.Pitch = static_cast<float>(Aim.Pitch);
		}
		HeldSinceTick = 0;
		Soldier->StepWeapon(Step, static_cast<float>(1.0 / AWowCharacter::PoseRate));
	}
	if (UWowWeaponComponent* W = Soldier->GetWeapon())
	{
		W->SendInput();
	}
}
