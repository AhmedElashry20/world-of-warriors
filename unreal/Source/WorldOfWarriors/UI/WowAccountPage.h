// The player's own page about their account: the soldier's name, how it is kept, a code for another
// device, sign-ins to tie it to, the age group (asked once, for talking to others), a copy of what is
// kept, and erasing it. It stands by itself (the console's `WowAccount` shows it over the game) and is a
// page of the menus where they are there (WowPages::Account).
#pragma once

#include "CoreMinimal.h"
#include "Online/WowAccountSubsystem.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Widgets/SCompoundWidget.h"

class SBox;
class SEditableTextBox;
class SVerticalBox;

class WORLDOFWARRIORS_API SWowAccountPage : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SWowAccountPage) : _bFramed(true) {}
		SLATE_ARGUMENT(TWeakObjectPtr<UWowAccountSubsystem>, Account)
		SLATE_ARGUMENT(bool, bFramed)                     // its own panel, title and close button
		SLATE_ARGUMENT(TFunction<void()>, OnClose)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual ~SWowAccountPage() override;

	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override;
	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual FReply OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event) override;

	// Where the player's hand starts.
	TSharedPtr<SWidget> First() const;
	// Shows it over the game, with the mouse; again: takes it away.
	static void Toggle(UWorld* World);

private:
	void Build();
	void Say(const FText& Words, bool bBad = false);
	void SayKey(const FString& Key, bool bBad = false);
	// A question in place of the page: yes or no.
	void Ask(const FText& Words, TFunction<void()> OnYes);
	// What a press leads to: the error said, or `Good` (null: nothing).
	FWowAccountDone Then(const TCHAR* Good);
	void SayAfter(const FString& Error, FString Good);
	void Told(const FString& Error, const FString& NewCode, int32 Seconds);
	void Copied(const FString& Error, const FString& File);
	void MoveHere(const FString& Typed, bool bReplace);
	TSharedRef<SWidget> Press(const FText& Words, TFunction<void()> OnPress, bool bMain = false, bool bDanger = false);

	TWeakObjectPtr<UWowAccountSubsystem> Of;
	TFunction<void()> OnClose;
	bool bFramed = true;
	TSharedPtr<SBox> Place;
	TSharedPtr<SEditableTextBox> NameBox;
	TSharedPtr<SEditableTextBox> CodeBox;
	FText Said;
	bool bSaidBad = false;
	FString Code;
	double CodeUntil = 0.0;
	TFunction<void()> Yes;
	FText Question;
	bool bBusy = false;
	FDelegateHandle Changed;
};

#if __has_include("UI/WowShell.h")
class SWowPage;
class SWowShell;
namespace WowPages
{
	TSharedRef<SWowPage> Account(SWowShell& Shell);
}
#endif
