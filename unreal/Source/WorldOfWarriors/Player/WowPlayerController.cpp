#include "Player/WowPlayerController.h"

#include "Audio/WowSoundSubsystem.h"

#include "EnhancedInputComponent.h"
#include "EnhancedInputSubsystems.h"
#include "EnhancedPlayerInput.h"
#include "Game/WowGameState.h"
#include "Game/WowModes.h"
#include "Combat/WowWeaponComponent.h"
#include "InputAction.h"
#include "InputMappingContext.h"
#include "InputModifiers.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowInputFrame.h"
#include "Rules/WowCombat.h"
#include "Survival/WowInteractable.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowLivingNpc.h"
#include "Components/AudioComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Sound/SoundWaveProcedural.h"
#include "TimerManager.h"

AWowPlayerController::AWowPlayerController()
{
	bShowMouseCursor = false;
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
	// Look: the mouse and the right stick.
	LookAction = MakeAction(TEXT("Look"), true);
	Context->MapKey(LookAction, EKeys::Mouse2D);
	Context->MapKey(LookAction, EKeys::Gamepad_Right2D);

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
		{EKeys::H, Wow::Input::Heal},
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
	// goes from one to the next; 4 puts the weapon away. T changes what G throws, I looks the weapon over,
	// B picks the next long gun there is (for the next life).
	UInputAction* One = MakeAction(TEXT("Primary"), false);
	UInputAction* Two = MakeAction(TEXT("Pistol"), false);
	UInputAction* Three = MakeAction(TEXT("Second"), false);
	UInputAction* Next = MakeAction(TEXT("NextWeapon"), false);
	UInputAction* Last = MakeAction(TEXT("LastWeapon"), false);
	UInputAction* Away = MakeAction(TEXT("Holster"), false);
	UInputAction* Kind = MakeAction(TEXT("Throwable"), false);
	UInputAction* Over = MakeAction(TEXT("LookOver"), false);
	UInputAction* Gun = MakeAction(TEXT("NextGun"), false);
	Context->MapKey(One, EKeys::One);
	Context->MapKey(Two, EKeys::Two);
	Context->MapKey(Three, EKeys::Three);
	Context->MapKey(Next, EKeys::MouseScrollDown);
	Context->MapKey(Next, EKeys::Gamepad_FaceButton_Top);
	Context->MapKey(Last, EKeys::MouseScrollUp);
	Context->MapKey(Away, EKeys::Four);
	Context->MapKey(Kind, EKeys::T);
	Context->MapKey(Over, EKeys::I);
	Context->MapKey(Gun, EKeys::B);
	// Life mode: X eats the best food carried, V drinks from the flask (asked of the server).
	UInputAction* Eat = MakeAction(TEXT("Eat"), false);
	UInputAction* Drink = MakeAction(TEXT("Drink"), false);
	Context->MapKey(Eat, EKeys::X);
	Context->MapKey(Drink, EKeys::V);
	Context->MapKey(Eat, EKeys::Gamepad_DPad_Up);
	Context->MapKey(Drink, EKeys::Gamepad_DPad_Down);
	// Tab (the gamepad's view button) opens and closes the character sheet.
	UInputAction* Sheet = MakeAction(TEXT("Sheet"), false);
	Context->MapKey(Sheet, EKeys::Tab);
	Context->MapKey(Sheet, EKeys::Gamepad_Special_Left);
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

	if (UEnhancedInputComponent* EIC = Cast<UEnhancedInputComponent>(InputComponent))
	{
		EIC->BindAction(MoveAction, ETriggerEvent::Triggered, this, &AWowPlayerController::OnMove);
		EIC->BindAction(MoveAction, ETriggerEvent::Completed, this, &AWowPlayerController::OnMove);
		EIC->BindAction(LookAction, ETriggerEvent::Triggered, this, &AWowPlayerController::OnLook);
		EIC->BindAction(One, ETriggerEvent::Started, this, &AWowPlayerController::OnPrimary);
		EIC->BindAction(Two, ETriggerEvent::Started, this, &AWowPlayerController::OnPistol);
		EIC->BindAction(Three, ETriggerEvent::Started, this, &AWowPlayerController::OnSecond);
		EIC->BindAction(Next, ETriggerEvent::Started, this, &AWowPlayerController::OnNext);
		EIC->BindAction(Last, ETriggerEvent::Started, this, &AWowPlayerController::OnLast);
		EIC->BindAction(Away, ETriggerEvent::Started, this, &AWowPlayerController::OnHolster);
		EIC->BindAction(Kind, ETriggerEvent::Started, this, &AWowPlayerController::OnThrowable);
		EIC->BindAction(Over, ETriggerEvent::Started, this, &AWowPlayerController::OnLookOver);
		EIC->BindAction(Gun, ETriggerEvent::Started, this, &AWowPlayerController::OnNextGun);
		EIC->BindAction(Eat, ETriggerEvent::Started, this, &AWowPlayerController::OnEat);
		EIC->BindAction(Drink, ETriggerEvent::Started, this, &AWowPlayerController::OnDrink);
		EIC->BindAction(Sheet, ETriggerEvent::Started, this, &AWowPlayerController::OnSheet);
		EIC->BindAction(Nvg, ETriggerEvent::Started, this, &AWowPlayerController::OnNightVision);
		EIC->BindAction(SheetUp, ETriggerEvent::Started, this, &AWowPlayerController::OnSheetUp);
		EIC->BindAction(SheetDown, ETriggerEvent::Started, this, &AWowPlayerController::OnSheetDown);
		EIC->BindAction(SheetSpend, ETriggerEvent::Started, this, &AWowPlayerController::OnSheetSpend);
	}
	if (UEnhancedInputLocalPlayerSubsystem* Sub = ULocalPlayer::GetSubsystem<UEnhancedInputLocalPlayerSubsystem>(GetLocalPlayer()))
	{
		Sub->AddMappingContext(Context, 0);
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
	// (In deep water or asleep, F does nothing: no prompt.)
	const AWowInteractable* Thing = S && !S->HandsBusy() ? AWowInteractable::Nearest(S) : nullptr;
	const FText P = Thing ? Thing->Prompt(S) : FText::GetEmpty();
	Prompt = P.IsEmpty() ? P : FText::Format(INVTEXT("{0}  [F]"), P);
}

FText AWowPlayerController::ToastText() const
{
	return GetWorld() && GetWorld()->GetTimeSeconds() - ToastAt < ToastSeconds ? Toast : FText::GetEmpty();
}

void AWowPlayerController::ClientHitConfirm_Implementation(bool bHead, bool bKilled)
{
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->Handling({Wow::Sound::HitCue(bHead, bKilled)});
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

int32 AWowPlayerController::HeldSlot() const
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	return W && W->GetLoadout() ? W->GetLoadout()->Slot : AskedSlot;
}

void AWowPlayerController::OnPrimary()
{
	AskedSlot = 0;
	bHolster = false;
}

void AWowPlayerController::OnPistol()
{
	AskedSlot = 1;
	bHolster = false;
}

void AWowPlayerController::OnSecond()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	if (W && W->GetLoadout() && W->GetLoadout()->Primary2 >= 0)
	{
		AskedSlot = 2;
		bHolster = false;
	}
}

void AWowPlayerController::OnSwitch(int32 Way)
{
	if (bHolster)
	{
		bHolster = false;  // (drawn again before it is changed)
		return;
	}
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	const Wow::Loadout* Kit = W ? W->GetLoadout() : nullptr;
	// In the order they are on the keys: the long gun, the pistol, the second long gun if there is one.
	const int32 Count = Kit && Kit->Primary2 >= 0 ? 3 : 2;
	AskedSlot = (HeldSlot() + Way + Count) % Count;
	if (AskedSlot == 0 && Kit && Kit->PrimaryEmpty())
	{
		AskedSlot = Count == 3 && HeldSlot() == 1 ? 2 : 1;
	}
}

void AWowPlayerController::OnHolster()
{
	bHolster = !bHolster;
}

void AWowPlayerController::OnThrowable()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	const Wow::Loadout* Kit = W ? W->GetLoadout() : nullptr;
	const int32 Have[] = {Kit ? Kit->GrenadeCount : 0, Kit ? Kit->SmokeCount : 0, Kit ? Kit->FlashCount : 0};
	for (int32 Step = 1; Step <= 3; ++Step)
	{
		const int32 Next = (ThrowKind + Step) % 3;
		if (Have[Next] > 0)
		{
			ThrowKind = Next;
			break;
		}
	}
	static const TCHAR* const Names[] = {TEXT("item.frag"), TEXT("item.smoke"), TEXT("item.flash")};
	ClientToast_Implementation(TEXT("toast.throwable"), FName(Names[ThrowKind]), Have[ThrowKind]);
}

void AWowPlayerController::OnLookOver()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	if (UWowArmsComponent* Hands = S ? S->GetHands() : nullptr)
	{
		Hands->LookOver();
	}
}

void AWowPlayerController::OnNextGun()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	UWowWeaponComponent* W = S ? S->GetWeapon() : nullptr;
	const AWowPlayerState* PS = GetPlayerState<AWowPlayerState>();
	if (!W || !PS || !W->GetLoadout())
	{
		return;
	}
	// From the one picked last (or the one issued) to the next he may have, in the table's order.
	const TArray<FName>& Rows = W->GetRowNames();
	const int32 From = PS->Primary.IsNone() ? W->GetLoadout()->Primary : W->IndexOf(PS->Primary);
	for (int32 Step = 1; Step < Rows.Num(); ++Step)
	{
		const FName Row = Rows[(FMath::Max(From, 0) + Step) % Rows.Num()];
		if (W->MayChoose(Row))
		{
			W->ServerChoosePrimary(Row);
			return;
		}
	}
}

void AWowPlayerController::TellMode()
{
	const AWowCharacter* S = GetPawn<AWowCharacter>();
	const Wow::Loadout* Kit = S && S->GetWeapon() ? S->GetWeapon()->GetLoadout() : nullptr;
	if (!Kit)
	{
		return;
	}
	const Wow::WeaponSim& Held = Kit->Current();
	const FName Weapon(UTF8_TO_TCHAR(Held.Data.Id.c_str()));
	if (Weapon == SeenWeapon && Held.Mode != SeenMode)
	{
		const Wow::FireMode Mode = Held.ModeNow();
		ClientToast_Implementation(TEXT("toast.fire_mode"),
			Mode == Wow::FireMode::Auto ? FName("fire_mode.auto") : Mode == Wow::FireMode::Burst ? FName("fire_mode.burst") : FName("fire_mode.single"), 0);
	}
	SeenWeapon = Weapon;
	SeenMode = Held.Mode;
}

void AWowPlayerController::OnLook(const FInputActionValue& Value)
{
	if (bSheetOpen || IsTalkOpen())
	{
		return;  // the mouse is the sheet's (or the talk window's)
	}
	const FVector2D V = Value.Get<FVector2D>();
	AddYawInput(V.X * LookSensitivity);
	AddPitchInput(-V.Y * LookSensitivity);
}

void AWowPlayerController::PlayerTick(float DeltaTime)
{
	Super::PlayerTick(DeltaTime);
	AWowCharacter* Soldier = GetPawn<AWowCharacter>();
	if (!Soldier || !IsLocalController())
	{
		return;
	}
	RefreshPrompt();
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
	// A gun picked up is put in the hands by the server: what is asked for follows it, so that the next
	// key pressed is a change (the rules hear only those).
	SlotApart = HeldSlot() == AskedSlot ? 0.f : SlotApart + DeltaTime;
	if (SlotApart > 0.4f)
	{
		AskedSlot = HeldSlot();
		SlotApart = 0.f;
	}
	Frame.Buttons |= AskedSlot == 1 ? Wow::Input::Secondary : AskedSlot == 2 ? Wow::Input::Weapon2 : 0u;
	if (ThrowKind != 0)
	{
		Frame.Buttons |= ThrowKind == 1 ? Wow::Input::Smoke : Wow::Input::Flash;
	}
	if (bHolster)
	{
		// The weapon put away: the trigger strikes.
		Frame.Buttons |= Wow::Input::Holster | ((Frame.Buttons & Wow::Input::Fire) != 0 ? Wow::Input::Melee : 0u);
	}
	TellMode();
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
	{
		Frame.ViewTick = static_cast<float>(GS->ViewTick());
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
		HeldSinceTick = 0;
		Soldier->StepWeapon(Step, static_cast<float>(1.0 / AWowCharacter::PoseRate));
	}
}
