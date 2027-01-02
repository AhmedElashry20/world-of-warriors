#include "UI/WowShell.h"

#include "Framework/Application/SlateApplication.h"
#include "Game/WowUserSettings.h"
#include "Internationalization/Internationalization.h"
#include "Internationalization/TextLocalizationManager.h"
#include "Online/WowOnline.h"
#include "Player/WowPlayerController.h"
#include "UI/WowUiSubsystem.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SSafeZone.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

using namespace WowUi;

namespace
{
	// Fingers alone: a phone with no gamepad in use.
	bool OnGlass()
	{
		return (PLATFORM_ANDROID != 0 || PLATFORM_IOS != 0) && !UWowUiSubsystem::UsingPad();
	}
}

void SWowShell::Construct(const FArguments& Args)
{
	bPause = Args._bPause;
	Of = Args._Owner;
	OnResume = Args._OnResume;
	OnPage = Args._OnPage;
	FollowLanguage(AsShared());
	// Words are looked up when a page is made: another language, another page.
	Language = FTextLocalizationManager::Get().OnTextRevisionChangedEvent.AddSP(this, &SWowShell::LanguageChanged);
	Build();
	SetVisibility(EVisibility::Visible);
}

SWowShell::~SWowShell()
{
	FTextLocalizationManager::Get().OnTextRevisionChangedEvent.Remove(Language);
	if (Page)
	{
		Page->Closing();
	}
}

void SWowShell::LanguageChanged()
{
	Build();
	TakeHand();
}

void SWowShell::Build()
{
	if (Page)
	{
		Page->Closing();
	}
	FollowLanguage(AsShared());
	Page = WowPages::Make(At, *this);
	Page->Shell = this;
	HeadText = Page->Title();
	const bool bHome = At == EWowPage::Home;
	// The ground: dark where the words are, so the scene behind stays a scene.
	const TSharedRef<SWowDrawing> Ground = SNew(SWowDrawing).Draw([this, bHome](const FWowPen& Pen, double) {
		const FVector2f S = Pen.Size;
		if (bPause || !bHome)
		{
			Pen.Box({0.f, 0.f}, S, Rgb(0x060A09, bPause ? 0.80f : At == EWowPage::Weapons || At == EWowPage::Soldier || At == EWowPage::Store ? 0.16f : 0.62f));
		}
		const FBox2f Side = Pen.bRtl ? FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)) : FBox2f(FVector2f(1.f, 0.f), FVector2f(0.f, 1.f));
		const float W = bHome ? 0.56f : 0.62f;
		Pen.Part(PictureOf("shade_side"), Pen.Side(0.f, 0.f, S.X * W), {S.X * W, S.Y}, Side, Rgb(0x050807, 0.92f), 1);
		Pen.Part(PictureOf("shade_up"), {0.f, S.Y * 0.72f}, {S.X, S.Y * 0.28f}, FBox2f(FVector2f(0.f, 0.f), FVector2f(1.f, 1.f)), Rgb(0x050807, 0.9f), 1);
		if (!bHome)
		{
			Pen.Part(PictureOf("shade_up"), {0.f, 0.f}, {S.X, S.Y * 0.2f}, FBox2f(FVector2f(0.f, 1.f), FVector2f(1.f, 0.f)), Rgb(0x050807, 0.85f), 1);
		}
	});
	// The head of a page that is not the first: its name with the star, a line of the band under it.
	TSharedRef<SWidget> Head = SNullWidget::NullWidget;
	if (!bHome)
	{
		TSharedRef<FWowLabel> Name = MakeShared<FWowLabel>(33.f, true);
		Name->Set(HeadText);
		Head = SNew(SBox).HeightOverride(92.f)
		[
			SNew(SWowDrawing).Draw([Name](const FWowPen& Pen, double) {
				Pen.Icon("star8", Pen.Side(20.f, 34.f), 40.f, Colour::Brass, 1);
				Pen.Icon("star8_line", Pen.Side(20.f, 34.f), 26.f, Rgb(0x17120A), 2);
				Pen.Text(*Name, Pen.Side(56.f, 34.f), FLinearColor::White, {Pen.Lead(), 0.5f}, 2);
				Pen.Box(Pen.Side(0.f, 74.f, Pen.Size.X), {Pen.Size.X, 1.f}, Fade(Colour::Sand, 0.16f), nullptr, 1);
				Pen.Box(Pen.Side(0.f, 69.f, 132.f), {132.f, 11.f}, Colour::Brass, PictureOf("band_najdi"), 2);
			})
		];
	}
	// The foot: what the keys do; on a phone there are none, and what they did is a button to touch.
	const TSharedRef<SWidget> Keys = SNew(SBox).HeightOverride(36.f).Visibility_Lambda([bPlace = bHome && !bPause]() { return !OnGlass() ? EVisibility::HitTestInvisible : bPlace ? EVisibility::Hidden : EVisibility::Collapsed; })
		[SNew(SWowPrompts).Prompts([this]() { return Prompts(); })];
	TSharedRef<SWidget> Foot = Keys;
	if (!bHome || bPause)
	{
		Foot = SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight()[Keys]
			+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Left)
			[
				SNew(SBox).Visibility_Lambda([]() { return OnGlass() ? EVisibility::Visible : EVisibility::Collapsed; })
				[
					SNew(SWowButton).Width(240.f).Height(64.f).Text(Str(TEXT("ui.do.back"))).OnPress([this]() { Back(); })
				]
			];
	}
	ChildSlot
	[
		SNew(SOverlay)
		+ SOverlay::Slot()[Ground]
		+ SOverlay::Slot()
		[
			SNew(SSafeZone)
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight().Padding(80.f, bHome ? 0.f : 44.f, 80.f, 0.f)[Head]
				+ SVerticalBox::Slot().FillHeight(1.f).Padding(80.f, bHome ? 56.f : 8.f, 80.f, 0.f)[SAssignNew(Place, SBox)[Page.ToSharedRef()]]
				+ SVerticalBox::Slot().AutoHeight().Padding(80.f, 14.f, 80.f, 30.f)[Foot]
			]
		]
		+ SOverlay::Slot()[SAssignNew(Over, SBox).Visibility(EVisibility::SelfHitTestInvisible)]
	];
	if (Question)
	{
		Over->SetContent(Question.ToSharedRef());
	}
	In = 0.f;
}

TArray<FWowPrompt> SWowShell::Prompts() const
{
	TArray<FWowPrompt> Out;
	Out.Add({EKeys::Enter, EKeys::Gamepad_FaceButton_Bottom, Str(TEXT("ui.do.choose"))});
	if (At != EWowPage::Home || bPause || Question)
	{
		Out.Add({EKeys::Escape, EKeys::Gamepad_FaceButton_Right, Str(TEXT("ui.do.back"))});
	}
	if (Page && !Question)
	{
		Page->AddPrompts(Out);
	}
	return Out;
}

void SWowShell::Go(EWowPage To)
{
	if (To == At)
	{
		return;
	}
	Was = At;
	At = To;
	Build();
	TakeHand();
	if (OnPage)
	{
		OnPage(At);
	}
}

void SWowShell::Back()
{
	if (Question)
	{
		Answer(false);
		return;
	}
	if (At != EWowPage::Home)
	{
		UWowUiSubsystem::Play("back");
		// (The cities belong to the match's page, the account to the soldier's.)
		Go(At == EWowPage::Maps ? EWowPage::Play : At == EWowPage::Account && !bPause ? EWowPage::Soldier : EWowPage::Home);
		return;
	}
	if (bPause)
	{
		UWowUiSubsystem::Play("back");
		Resume();
	}
}

void SWowShell::Ask(const FText& Title, const FText& Body, const FText& Yes, const FText& No, TFunction<void()> InYes, TFunction<void()> InNo, float Seconds, bool bDanger)
{
	OnYes = MoveTemp(InYes);
	OnNo = MoveTemp(InNo);
	AnswerIn = Seconds;
	TSharedPtr<SWowButton> NoButton;
	Question = SNew(SOverlay).Visibility(EVisibility::Visible)
		+ SOverlay::Slot()[SNew(SWowDrawing).Draw([](const FWowPen& Pen, double) { Pen.Box({0.f, 0.f}, Pen.Size, Rgb(0x040706, 0.78f)); })]
		+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center)
		[
			SNew(SBox).WidthOverride(760.f)
			[
				SNew(SWowPanel).Padding(FMargin(44.f, 38.f, 44.f, 36.f)).Shade(0.98f)
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Center)[Words(Title, 34.f, true, FLinearColor::White)]
					+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Center).Padding(0.f, 14.f, 0.f, 30.f)
					[
						SNew(STextBlock).Font(Font(16.5f)).ColorAndOpacity(Colour::Dim).AutoWrapText(true).Justification(ETextJustify::Center).Text_Lambda([this, Body, Seconds]() {
							return Seconds > 0.f ? FText::Format(INVTEXT("{0}  {1}"), Body, Number(FMath::CeilToInt(FMath::Max(0.f, AnswerIn)))) : Body;
						})
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						SNew(SHorizontalBox)
						+ SHorizontalBox::Slot().FillWidth(1.f).Padding(0.f, 0.f, 10.f, 0.f)
						[
							SNew(SWowButton).Look(bDanger ? SWowButton::ELook::Danger : SWowButton::ELook::Main).Text(Yes).OnPress([this]() { Answer(true); })
						]
						+ SHorizontalBox::Slot().FillWidth(1.f).Padding(10.f, 0.f, 0.f, 0.f)[SAssignNew(NoButton, SWowButton).Text(No).OnPress([this]() { Answer(false); })]
					]
				]
			]
		];
	QuestionFirst = NoButton;
	Over->SetContent(Question.ToSharedRef());
	TakeHand();
}

void SWowShell::Answer(bool bYes)
{
	if (!Question)
	{
		return;
	}
	const TFunction<void()> Do = bYes ? OnYes : OnNo;
	Question.Reset();
	OnYes = nullptr;
	OnNo = nullptr;
	AnswerIn = 0.f;
	Over->SetContent(SNullWidget::NullWidget);
	TakeHand();
	if (Do)
	{
		Do();
	}
}

void SWowShell::TakeHand()
{
	TSharedPtr<SWidget> First = Question ? QuestionFirst.Pin() : Page ? Page->First() : nullptr;
	FSlateApplication::Get().SetAllUserFocus(First ? First : TSharedPtr<SWidget>(AsShared()), EFocusCause::SetDirectly);
}

void SWowShell::Tick(const FGeometry& Geo, const double Now, const float Dt)
{
	SCompoundWidget::Tick(Geo, Now, Dt);
	const float Step = FMath::Min(Dt, 0.05f);
	Shown = FMath::Min(1.f, Shown + Step / 0.16f);
	In = FMath::Min(1.f, In + Step / 0.17f);
	SetRenderOpacity(Smooth(Shown));
	if (Place)
	{
		const float Off = 1.f - Smooth(In);
		Place->SetRenderOpacity(1.f - Off);
		Place->SetRenderTransform(FSlateRenderTransform(FVector2f((IsRtl() ? 26.f : -26.f) * Off, 0.f)));
	}
	if (Question && AnswerIn > 0.f)
	{
		AnswerIn -= Dt;
		if (AnswerIn <= 0.f)
		{
			Answer(false);
			return;
		}
	}
	HearOthers();
	// The hand is always on something (a click beside everything, the window coming back).
	if (FSlateApplication::Get().IsActive() && !HasFocusedDescendants() && !HasAnyUserFocus().IsSet())
	{
		TakeHand();
	}
}

void SWowShell::HearOthers()
{
	UWowOnline* Online = Owner() ? UWowOnline::Get(Owner()) : nullptr;
	if (!Online)
	{
		return;
	}
	if (bInvited && Question && !Online->Invitation())
	{
		bInvited = false;
		OnNo = nullptr;
		Answer(false);  // (whoever called has given up)
	}
	else if (!Question && Online->Invitation() && !bPause)
	{
		bInvited = true;
		UWowUiSubsystem::Play("confirm");
		TWeakObjectPtr<UWowOnline> Held(Online);
		const auto Say = [this, Held](bool bYes) {
			bInvited = false;
			if (Held.IsValid())
			{
				Held->AnswerInvitation(bYes);
			}
			if (bYes)
			{
				Go(EWowPage::Together);
			}
		};
		Ask(Str(TEXT("together.call")), Fill(TEXT("together.call_body"), {{TEXT("who"), FText::AsCultureInvariant(FString(UTF8_TO_TCHAR(Online->Invitation()->Name.c_str())))}}),
			Str(TEXT("together.accept")), Str(TEXT("together.decline")), [Say]() { Say(true); }, [Say]() { Say(false); }, 0.f, false);
	}
	// (In the menu: the page that says how it stands comes up by itself, once for each thing.)
	const bool bTell = Online->IsReturning() || !Online->Trouble().IsEmpty();
	if (!bPause && !Question && At == EWowPage::Home && bTell)
	{
		Go(EWowPage::Together);
	}
}

FReply SWowShell::OnKeyDown(const FGeometry&, const FKeyEvent& Event)
{
	const FKey Key = Event.GetKey();
	if (Key == EKeys::Escape || Key == EKeys::Gamepad_FaceButton_Right || Key == EKeys::Android_Back)
	{
		if (!Event.IsRepeat())
		{
			Back();
		}
		return FReply::Handled();
	}
	if (bPause && !Question && Key == EKeys::Gamepad_Special_Right && !Event.IsRepeat())
	{
		Resume();
		return FReply::Handled();
	}
	if (!Question && Page && !Event.IsRepeat() && Page->Pressed(Key))
	{
		return FReply::Handled();
	}
	if (!Question && Page)
	{
		const int32 Way = Key == EKeys::Q || Key == EKeys::Gamepad_LeftShoulder ? -1 : Key == EKeys::E || Key == EKeys::Gamepad_RightShoulder ? 1 : 0;
		if (Way != 0)
		{
			// (Towards the side the key is on: in Arabic the next tab lies to the left.)
			Page->StepTab(IsRtl() ? -Way : Way);
			return FReply::Handled();
		}
	}
	return FReply::Handled();  // nothing of the menus reaches the match behind
}

FReply SWowShell::OnMouseButtonDown(const FGeometry&, const FPointerEvent& Event)
{
	if (Event.GetEffectingButton() == EKeys::LeftMouseButton && Page && !Question)
	{
		bTurning = Page->Turned(0.f);
	}
	return bTurning ? FReply::Handled().CaptureMouse(AsShared()) : FReply::Handled();
}

FReply SWowShell::OnMouseButtonUp(const FGeometry&, const FPointerEvent&)
{
	bTurning = false;
	return FReply::Handled().ReleaseMouseCapture();
}

FReply SWowShell::OnMouseMove(const FGeometry&, const FPointerEvent& Event)
{
	if (bTurning && Page)
	{
		Page->Turned(static_cast<float>(-Event.GetCursorDelta().X) * 0.35f);
		return FReply::Handled();
	}
	return FReply::Unhandled();
}

FReply SWowShell::OnAnalogValueChanged(const FGeometry&, const FAnalogInputEvent& Event)
{
	if (Event.GetKey() == EKeys::Gamepad_RightX && Page && !Question && FMath::Abs(Event.GetAnalogValue()) > 0.2f)
	{
		Page->Turned(-Event.GetAnalogValue() * 160.f * static_cast<float>(FSlateApplication::Get().GetDeltaTime()));
		return FReply::Handled();
	}
	return FReply::Unhandled();
}

FNavigationReply SWowShell::OnNavigation(const FGeometry&, const FNavigationEvent&)
{
	return FNavigationReply::Stop();
}
