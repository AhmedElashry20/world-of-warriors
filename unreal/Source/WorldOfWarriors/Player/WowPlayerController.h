// The player's keyboard, mouse and gamepad (Enhanced Input) turned into one input frame a tick,
// as the test bed's (move, look, buttons). The actions and their keys are made here in code, so
// the project needs no input assets to start; designers can replace them with assets later.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "InputActionValue.h"
#include "Rules/WowVoice.h"

#include "WowPlayerController.generated.h"

class AWowCharacter;
class UAudioComponent;
class UInputAction;
class UInputMappingContext;

// A mission a person of the Living World offers, as the owner's screen shows it (the server keeps
// the card itself: Wow::Living::Card).
USTRUCT()
struct FWowTalkCard
{
	GENERATED_BODY()

	UPROPERTY()
	FString Id;
	UPROPERTY()
	FString Title;
	UPROPERTY()
	FString Brief;  // one sentence in the player's language
	UPROPERTY()
	int64 Money = 0;
	UPROPERTY()
	int32 Xp = 0;
	// The steps, in order: each one's kind (delivery, escort, hunt, clear, goto, talk) and its line
	// of the story.
	UPROPERTY()
	TArray<FString> StepKinds;
	UPROPERTY()
	TArray<FString> StepLines;
};

// One line of a conversation on screen: the player's or the person's.
struct FWowTalkLine
{
	bool bMine = false;
	FText Text;
};

UCLASS()
class WORLDOFWARRIORS_API AWowPlayerController : public APlayerController
{
	GENERATED_BODY()

public:
	AWowPlayerController();

	// Mouse look, degrees per unit.
	UPROPERTY(EditAnywhere, Category = "Wow")
	float LookSensitivity = 0.25f;

	virtual void PlayerTick(float DeltaTime) override;
	// Server: the body leaves with the player (a logout): Life mode keeps its gear first.
	virtual void PawnLeavingGame() override;

	// A stun grenade went off in view: the screen goes white, holds, then fades (the HUD draws it).
	UFUNCTION(Client, Reliable)
	void ClientFlash(float Strength, float Seconds);

	// Server: a short message for the player (a string table key; {item} the item's name, {ml} and
	// {n} the number).
	UFUNCTION(Client, Reliable)
	void ClientToast(const FString& Key, FName Item, int32 Number);

	// A story mission's radio line: who speaks and what (string keys), shown as a toast.
	UFUNCTION(Client, Reliable)
	void ClientRadio(FName Who, FName Say);
	// The message shown now (empty when none or it has faded).
	FText ToastText() const;
	// What Use (F) would do here (the nearest interactable's prompt, refreshed ten times a second).
	const FText& PromptText() const { return Prompt; }

	// Server: one of our shots hit someone (the hit marker's sound: a body, a head, a kill).
	UFUNCTION(Client, Unreliable)
	void ClientHitConfirm(bool bHead, bool bKilled);

	// The white over the screen now, 0..1.
	float FlashWhite() const;

	// The view from behind the soldier's shoulder (V), kept from one life to the next.
	bool IsThirdPerson() const { return bThirdPerson; }
	void SetThirdPerson(bool bOn) { bThirdPerson = bOn; }

	// Server: our soldier died, by whom (none: a fall, the zone, or too far off to be known here)
	// and with what: the fall is watched, then the killer's view of it (UWowDeathView).
	UFUNCTION(Client, Reliable)
	void ClientDied(AWowCharacter* By, FName With, bool bHead);
	class UWowDeathView* GetDeathView() const { return DeathView; }

	// Living World: the talk window with person `Npc` (opened by the server when Use reached them).
	UFUNCTION(Client, Reliable)
	void ClientOpenTalk(FName Npc);
	// Server: the person's answer to the last line. `Error`: a refusal's string key (empty: they
	// answered); `Say`: their words, or a string key when `bCanned`; a mission card when `bCard`.
	UFUNCTION(Client, Reliable)
	void ClientLivingReply(FName Npc, const FString& Say, bool bCanned, const FString& Error, const FWowTalkCard& Card, bool bCard);
	// Server: a part of person `Npc`'s spoken line `Line` (a WVA1 stream cut in parts); once whole,
	// it is decoded and played at the person.
	UFUNCTION(Client, Reliable)
	void ClientLivingVoice(FName Npc, int32 Line, int32 Part, int32 Parts, const TArray<uint8>& Bytes);
	bool IsTalkOpen() const { return !TalkWith.IsNone(); }
	FName TalkNpc() const { return TalkWith; }
	const TArray<FWowTalkLine>& TalkLines() const { return Talk; }
	bool IsTalkWaiting() const { return bTalkWaiting; }
	const TOptional<FWowTalkCard>& TalkOffer() const { return Offer; }
	// From the talk window: say a line; take or turn down the offered mission; close.
	void SayLine(const FString& Text);
	void AnswerOffer(bool bAccept);
	void CloseTalk();
	// From the sheet: give up the mission from a conversation. The first press arms it (the button
	// asks again), a second within a few seconds sends it.
	void AbandonMission();
	bool IsAbandonArmed() const;

	// The character sheet (Tab): open, the mouse is free, the weapons rest and the look holds.
	bool IsSheetOpen() const { return bSheetOpen; }
	// From the sheet: a free point into attribute `Attribute` (asked of the server).
	void SpendPoint(int32 Attribute);
	// The attribute the gamepad has chosen on the open sheet (the d-pad moves it, right spends).
	int32 SheetPick() const { return SheetChoice; }

protected:
	virtual void SetupInputComponent() override;

	UFUNCTION(Server, Reliable)
	void ServerLivingSay(FName Npc, const FString& Text);
	UFUNCTION(Server, Reliable)
	void ServerLivingAnswer(const FString& MissionId, bool bAccept);
	UFUNCTION(Server, Reliable)
	void ServerLivingAbandon();

private:
	UInputAction* MakeAction(const TCHAR* Name, bool bAxis2D);
	void OnMove(const FInputActionValue& Value);
	void OnLook(const FInputActionValue& Value);
	void OnPrimary();
	void OnPistol();
	void OnEat();
	void OnDrink();
	void OnThirdPerson();
	void OnSheet();
	void OnNightVision();
	void OnSheetUp();
	void OnSheetDown();
	void OnSheetSpend();
	int32 SheetChoice = 0;
	void RefreshPrompt();
	// What there is to say of a squad's man down, himself or a mate at his side; true: nothing else is.
	bool TellDown(const class AWowCharacter* S);
	bool bToldDown = false;

	bool bThirdPerson = false;
	UPROPERTY()
	class UWowDeathView* DeathView = nullptr;

	UPROPERTY()
	UInputMappingContext* Context = nullptr;

	// Button actions, by the rules' button bit.
	UPROPERTY()
	TMap<UInputAction*, int32> Buttons;

	UPROPERTY()
	UInputAction* MoveAction = nullptr;

	UPROPERTY()
	UInputAction* LookAction = nullptr;

	FVector2D MoveValue = FVector2D::ZeroVector;
	uint32 Seq = 0;
	double FrameAccumulator = 0.0;
	// Buttons pressed since the last weapon tick (a click between ticks still counts).
	uint32 HeldSinceTick = 0;
	// The secondary weapon and the grenade kind are levels the player toggles.
	bool bPistol = false;
	FText Toast;
	FText Prompt;
	double PromptAt = -1.0;
	double ToastAt = -100.0;
	static constexpr double ToastSeconds = 3.5;
	float FlashStrength = 0.f;
	float FlashFor = 0.f;
	double FlashAt = -100.0;
	bool bSheetOpen = false;
	// The conversation on screen (the owner's machine).
	FName TalkWith;
	TArray<FWowTalkLine> Talk;
	bool bTalkWaiting = false;
	TOptional<FWowTalkCard> Offer;
	static constexpr int32 TalkKeep = 12;  // lines kept on screen
	Wow::Voice::Gather VoiceParts;
	int32 VoiceLineDone = 0;  // the last spoken line played
	double AbandonArmedAt = -100.0;
	static constexpr double AbandonConfirmSeconds = 4.0;
	UPROPERTY()
	UAudioComponent* VoicePlaying = nullptr;
	void UiMode(bool bUi);
};
