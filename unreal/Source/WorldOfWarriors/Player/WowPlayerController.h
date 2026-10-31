// The player's keyboard, mouse and gamepad (Enhanced Input) turned into one input frame a tick,
// as the test bed's (move, look, buttons). The actions and their keys are made here in code, so
// the project needs no input assets to start; designers can replace them with assets later.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "InputActionValue.h"

#include "WowPlayerController.generated.h"

class UInputAction;
class UInputMappingContext;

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

	// The character sheet (Tab): open, the mouse is free, the weapons rest and the look holds.
	bool IsSheetOpen() const { return bSheetOpen; }
	// From the sheet: a free point into attribute `Attribute` (asked of the server).
	void SpendPoint(int32 Attribute);
	// The attribute the gamepad has chosen on the open sheet (the d-pad moves it, right spends).
	int32 SheetPick() const { return SheetChoice; }

protected:
	virtual void SetupInputComponent() override;

private:
	UInputAction* MakeAction(const TCHAR* Name, bool bAxis2D);
	void OnMove(const FInputActionValue& Value);
	void OnLook(const FInputActionValue& Value);
	void OnPrimary();
	void OnPistol();
	void OnEat();
	void OnDrink();
	void OnSheet();
	void OnNightVision();
	void OnSheetUp();
	void OnSheetDown();
	void OnSheetSpend();
	int32 SheetChoice = 0;
	void RefreshPrompt();

	UPROPERTY()
	TObjectPtr<UInputMappingContext> Context;

	// Button actions, by the rules' button bit.
	UPROPERTY()
	TMap<TObjectPtr<UInputAction>, int32> Buttons;

	UPROPERTY()
	TObjectPtr<UInputAction> MoveAction;

	UPROPERTY()
	TObjectPtr<UInputAction> LookAction;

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
};
