// The player's keyboard, mouse and gamepad (Enhanced Input) turned into one input frame a tick,
// as the test bed's (move, look, buttons). The actions and their keys are made here in code, so
// the project needs no input assets to start; designers can replace them with assets later.
#pragma once

#include "CoreMinimal.h"
#include "Game/WowRadio.h"
#include "GameFramework/PlayerController.h"
#include "InputActionValue.h"
#include "Rules/WowKeys.h"
#include "Rules/WowVoice.h"

#include "WowPlayerController.generated.h"

class AWowCharacter;
class AWowPickup;
class UAudioComponent;
class UInputAction;
class UInputMappingContext;
class SWowShell;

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

	// Mouse look, degrees a count at a sensitivity of 1 (the test bed's 0.0025 of a radian).
	UPROPERTY(EditAnywhere, Category = "Wow")
	float LookSensitivity = 0.1432f;

	virtual void PlayerTick(float DeltaTime) override;
	// The gamepad and the glass turn the view here, once the frame's input is read (Player/WowHands.h).
	virtual void PostProcessInput(const float DeltaTime, const bool bGamePaused) override;
	// Asks for that one of the things in reach (the touch screen's list); the server judges it as any other.
	UFUNCTION(Server, Reliable)
	void ServerTake(AWowPickup* Thing);
	// What he wears (Wow::Store::Wardrobe::Pack): looks only, for the others to see.
	UFUNCTION(Server, Reliable)
	void ServerWear(const TArray<uint8>& Numbers);
	// Server: the body leaves with the player (a logout): Life mode keeps its gear first.
	virtual void PawnLeavingGame() override;

	// Something said on this player's side's radio: passed to whoever listens on this machine
	// (AWowGameState::OnRadio: the HUD, the sound).
	UFUNCTION(Client, Reliable)
	void ClientSquadRadio(const FWowRadioCall& Call);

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
	// Whether Use does it (else it is only a word of advice: how to steer the canopy).
	bool PromptHasKey() const { return bPromptKey; }

	// Server: one of our shots hit someone (the hit mark and its sound: a body, a head, a kill, or the
	// vest or the helmet that took part of it).
	UFUNCTION(Client, Unreliable)
	void ClientHitConfirm(bool bHead, bool bKilled, bool bArmour = false);

	// ---- What the player's screen shows, and the lobby's choices ---- (Player/WowPlayerScreens.cpp)
	// This player's soldier was hurt, by something at `From` (AWowCharacter::ClientHurt).
	void NoteHurt(const FVector& From, float Amount);
	struct FHurt
	{
		FVector From;
		float Amount = 0.f;
		double At = -100.0;
	};
	// The last few hurts, and the last of our own hits (a Wow::Hud::Hit; `Count` tells two apart).
	const TArray<FHurt>& Hurts() const { return LastHurts; }
	struct FHit
	{
		int32 Kind = 0;
		int32 Count = 0;
		double At = -100.0;
	};
	const FHit& LastHit() const { return Hit; }
	// The menu over the match (Escape, the gamepad's menu button). Alone, the match waits behind it.
	void OpenPause();
	void ClosePause();
	bool IsPauseOpen() const { return Pause.IsValid(); }
	TSharedPtr<SWowShell> GetPause() const { return Pause; }
	// The score table, while its key is held; the whole map, opened and closed.
	bool IsBoardOpen() const { return bBoard; }
	bool IsMapOpen() const { return bMap; }
	void ShowMap(bool bOn) { bMap = bOn; }
	// The grenade the next throw takes (Wow::Throwables::Kind).
	int32 GrenadeKind() const { return ThrowKind; }
	// The long gun chosen in the lobby: asked of the server, in the hands from the next body on (at
	// once while this one has only just come in).
	void ChooseGun(FName Row);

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
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

private:
	UInputAction* MakeAction(const TCHAR* Name, bool bAxis2D);
	void OnMove(const FInputActionValue& Value);
	void OnLook(const FInputActionValue& Value);
	void OnPrimary();
	void OnPistol();
	void OnSecond();
	void OnSwitch(int32 Way);
	void OnNextGun() { OnSwitch(1); }
	void OnLast() { OnSwitch(-1); }
	void OnHolster();
	void OnLookOver();
	void OnPickGun();
	// The slot in the hands now, as this machine predicts it (0 the long gun, 1 the pistol, 2 the second).
	int32 HeldSlot() const;
	// The held weapon's fire mode changed: said once.
	void TellMode();
	int32 SeenMode = -1;
	FName SeenWeapon;
	void OnHealWith(FName Kind);
	void OnEat();
	void OnDrink();
	void OnThirdPerson();
	void OnSheet();
	void OnBoard();
	void OnBoardOff();
	void OnMap();
	void OnStick(const FInputActionValue& Value);
	void OnGrenadeKind();
	void NoteHit(bool bHead, bool bKilled, bool bArmour);
	// Turns the view by so many degrees, slower through a sight as the player set it.
	void Turn(double Right, double Up);
	// The screens' own part of a frame: the taps instead of holds, the grenade's kind, which gun.
	uint32 ScreenButtons(uint32 Held, float DeltaTime);
	// Once his soldier stands: the name and the gun chosen in the lobby go to the server.
	void TellChoices();
	// A match that was played to its end, counted once for what he has (Online/WowStore.h).
	void CountMatch();
	bool bInMatch = false;
	FString MatchName;
	void OnNightVision();
	void OnSheetUp();
	void OnSheetDown();
	void OnSheetSpend();
	int32 SheetChoice = 0;
	void RefreshPrompt();
	bool bPromptKey = true;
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

	UPROPERTY()
	UInputAction* StickAction = nullptr;

	FVector2D MoveValue = FVector2D::ZeroVector;
	uint32 Seq = 0;
	double FrameAccumulator = 0.0;
	double TookAt = -1.0;  // server: ServerTake's last
	// Buttons pressed since the last weapon tick (a click between ticks still counts).
	uint32 HeldSinceTick = 0;
	// The weapon asked for, whether it is put away and what is thrown are levels the player sets.
	int32 AskedSlot = 0;
	float SlotApart = 0.f;  // seconds the hands have held another than the one asked for
	bool bHolster = false;
	int32 ThrowKind = 0;  // Wow::Throwables: 0 frag, 1 smoke, 2 flash
	Wow::Keys::Toggles Taps;
	TArray<FHurt> LastHurts;
	FHit Hit;
	TSharedPtr<SWowShell> Pause;
	bool bBoard = false;
	bool bMap = false;
	bool bTold = false;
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
