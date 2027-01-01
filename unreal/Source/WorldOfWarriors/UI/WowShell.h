// The menus' frame: one page at a time (home, play, weapons, soldier, settings, credits), its title over
// it and the keys that work there under it, the way back, and a question over everything when something
// must be sure ("leave the match?"). The main menu shows it over its living scene, the pause menu over
// the match that waits. A page made anew on every visit, so it always shows how things are.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowWardrobe.h"
#include "UI/WowWidgets.h"

class AWowPlayerController;
class SBox;
class SWowShell;

enum class EWowPage : uint8 { Home, Play, Maps, Together, Players, Weapons, Soldier, Store, Account, Settings, Credits };

class SWowPage : public SCompoundWidget
{
public:
	// Where the player's hand starts.
	virtual TSharedPtr<SWidget> First() const { return nullptr; }
	// The shoulder buttons, Q and E: the next tab (-1 the one before).
	virtual bool StepTab(int32 /*Way*/) { return false; }
	// A key that is the page's own: whether it took it.
	virtual bool Pressed(const FKey& /*Key*/) { return false; }
	// Its own keys, after "choose" and "back".
	virtual void AddPrompts(TArray<FWowPrompt>& /*Out*/) const {}
	virtual FText Title() const { return FText::GetEmpty(); }
	// A stick or a drag over the empty part of the screen: the soldier's page turns him.
	virtual bool Turned(float /*Degrees*/) { return false; }
	// Left for good.
	virtual void Closing() {}

	SWowShell* Shell = nullptr;
};

class SWowShell : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SWowShell) : _bPause(false) {}
		SLATE_ARGUMENT(bool, bPause)
		SLATE_ARGUMENT(TWeakObjectPtr<AWowPlayerController>, Owner)
		SLATE_ARGUMENT(TFunction<void()>, OnResume)
		SLATE_ARGUMENT(TFunction<void(EWowPage)>, OnPage)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual ~SWowShell() override;

	void Go(EWowPage To);
	void Back();
	EWowPage Where() const { return At; }
	EWowPage CameFrom() const { return Was; }
	bool IsPause() const { return bPause; }
	AWowPlayerController* Owner() const { return Of.Get(); }
	void Resume() const { if (OnResume) { OnResume(); } }

	// A question over everything; `Seconds` over 0: answered with no by itself when they run out.
	void Ask(const FText& Title, const FText& Body, const FText& Yes, const FText& No, TFunction<void()> OnYes, TFunction<void()> OnNo = nullptr, float Seconds = 0.f,
		bool bDanger = true);
	bool IsAsking() const { return Question.IsValid(); }
	void Answer(bool bYes);

	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual void Tick(const FGeometry& Geo, const double Now, const float Dt) override;
	virtual FReply OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event) override;
	virtual FReply OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnMouseMove(const FGeometry& Geo, const FPointerEvent& Event) override;
	virtual FReply OnAnalogValueChanged(const FGeometry& Geo, const FAnalogInputEvent& Event) override;
	virtual FNavigationReply OnNavigation(const FGeometry& Geo, const FNavigationEvent& Event) override;

private:
	void Build();
	void TakeHand();
	TArray<FWowPrompt> Prompts() const;
	void LanguageChanged();
	// An invitation, a line that dropped, something that could not be done: told wherever the player is.
	void HearOthers();

	bool bPause = false;
	TWeakObjectPtr<AWowPlayerController> Of;
	TFunction<void()> OnResume;
	TFunction<void(EWowPage)> OnPage;
	EWowPage At = EWowPage::Home;
	EWowPage Was = EWowPage::Home;
	TSharedPtr<SBox> Place;       // the page
	TSharedPtr<SBox> Over;        // the question
	TSharedPtr<SWowPage> Page;
	TSharedPtr<SWidget> Question;
	TWeakPtr<SWidget> QuestionFirst;
	TFunction<void()> OnYes;
	TFunction<void()> OnNo;
	float AnswerIn = 0.f;
	float In = 0.f;               // 0 .. 1: the page coming in
	float Shown = 0.f;            // the whole frame coming in
	bool bTurning = false;
	FText HeadText;
	FDelegateHandle Language;
	bool bInvited = false;        // the question over the page is an invitation
};

// The pages (UI/WowPages.cpp, UI/WowSettingsPage.cpp).
namespace WowPages
{
	TSharedRef<SWowPage> Make(EWowPage Which, SWowShell& Shell);
	TSharedRef<SWowPage> Settings(SWowShell& Shell);
	// With others: finding them, and those of the match being played (UI/WowTogetherPage.cpp).
	TSharedRef<SWowPage> Together(SWowShell& Shell);
	TSharedRef<SWowPage> Players(SWowShell& Shell);
	// The player's account, where there is a service to keep it (UI/WowAccountPage.cpp).
	TSharedRef<SWowPage> Account(SWowShell& Shell);
	// The store and the wardrobe (UI/WowStorePage.cpp): which of its sides was open last, what the soldier on the
	// stage tries on (none: what he wears), and whether it is his weapon that is looked at.
	TSharedRef<SWowPage> Store(SWowShell& Shell);
	extern int32 StoreSide;
	extern TOptional<Wow::Store::Outfit> Trying;
	extern bool bGunLook;
	extern bool bWingLook;   // (or the parachute)
	// The weapon looked at on the weapons page (the soldier on the stage holds it).
	extern FName GunSeen;
}
