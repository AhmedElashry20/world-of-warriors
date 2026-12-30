#include "UI/WowAccountPage.h"

#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowDiary.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Styling/CoreStyle.h"
#include "Styling/SlateTypes.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/Layout/SWrapBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#if __has_include("UI/WowShell.h")
#include "Player/WowPlayerController.h"
#include "UI/WowShell.h"
#endif

namespace WowAccountLook
{
	// The menus' colours (UI/WowStyle.h, where they are there).
	FLinearColor Rgb(uint32 Hex, float Alpha = 1.f)
	{
		FLinearColor C = FLinearColor::FromSRGBColor(FColor(static_cast<uint8>(Hex >> 16), static_cast<uint8>(Hex >> 8), static_cast<uint8>(Hex)));
		C.A = Alpha;
		return C;
	}
	const FLinearColor Sand = Rgb(0xF1E7D3);
	const FLinearColor Dim = Rgb(0xB9AE98);
	const FLinearColor Brass = Rgb(0xC59A4E);
	const FLinearColor Leaf = Rgb(0x6FBF8B);
	const FLinearColor Red = Rgb(0xD8594A);
	const FLinearColor Panel = Rgb(0x0F1714, 0.97f);

	FSlateFontInfo Font(int32 Size, bool bBold = false)
	{
#if __has_include("UI/WowShell.h")
		return WowUi::Font(static_cast<float>(Size), bBold);
#else
		return FCoreStyle::GetDefaultFontStyle(bBold ? "Bold" : "Regular", Size);
#endif
	}

	FText Str(const FString& Key)
	{
		return FText::FromStringTable(FName(TEXT("WowStrings")), Key);
	}
	FText Fill(const TCHAR* Key, const TCHAR* Name, const FText& With)
	{
		FFormatNamedArguments A;
		A.Add(Name, With);
		return FText::Format(FTextFormat(Str(Key)), A);
	}
	bool IsRtl()
	{
		return FInternationalization::Get().GetCurrentLanguage()->IsRightToLeft();
	}

	const FButtonStyle& Button(bool bMain, bool bDanger)
	{
		auto Made = [](uint32 Base, uint32 Lit, uint32 Edge, uint32 Words = 0xF1E7D3) {
			FButtonStyle S;
			S.SetNormal(FSlateRoundedBoxBrush(Rgb(Base), 6.f, Rgb(Edge), 1.f));
			S.SetHovered(FSlateRoundedBoxBrush(Rgb(Lit), 6.f, Rgb(0xF0CB7E), 1.f));
			S.SetPressed(FSlateRoundedBoxBrush(Rgb(Base, 0.7f), 6.f, Rgb(0xF0CB7E), 1.f));
			S.SetDisabled(FSlateRoundedBoxBrush(Rgb(Base, 0.4f), 6.f, Rgb(Edge, 0.4f), 1.f));
			S.SetNormalForeground(Rgb(Words)).SetHoveredForeground(Rgb(Words)).SetPressedForeground(Rgb(Words)).SetDisabledForeground(Dim);
			S.SetNormalPadding(FMargin(0.f)).SetPressedPadding(FMargin(0.f));
			return S;
		};
		static const FButtonStyle Plain = Made(0x1C2823, 0x2A3A33, 0x3A4A42);
		static const FButtonStyle Main = Made(0xE0B768, 0xF0CB7E, 0xF0CB7E, 0x14100A);
		static const FButtonStyle Danger = Made(0x4A211C, 0x74332B, 0xD8594A);
		return bDanger ? Danger : bMain ? Main : Plain;
	}

	const FEditableTextBoxStyle& Field()
	{
		static const FEditableTextBoxStyle S = []() {
			FEditableTextBoxStyle B = FCoreStyle::Get().GetWidgetStyle<FEditableTextBoxStyle>("NormalEditableTextBox");
			B.SetBackgroundImageNormal(FSlateRoundedBoxBrush(Rgb(0x070B0A), 6.f, Rgb(0x3A4A42), 1.f));
			B.SetBackgroundImageHovered(FSlateRoundedBoxBrush(Rgb(0x070B0A), 6.f, Rgb(0xC59A4E), 1.f));
			B.SetBackgroundImageFocused(FSlateRoundedBoxBrush(Rgb(0x070B0A), 6.f, Rgb(0xF0CB7E), 1.f));
			B.SetForegroundColor(Sand).SetFocusedForegroundColor(Sand).SetPadding(FMargin(12.f, 9.f));
			return B;
		}();
		return S;
	}

	TSharedRef<STextBlock> Words(TAttribute<FText> Text, int32 Size, const FLinearColor& Colour, bool bBold = false)
	{
		return SNew(STextBlock).Text(Text).Font(Font(Size, bBold)).ColorAndOpacity(Colour).AutoWrapText(true);
	}
}
using namespace WowAccountLook;

void SWowAccountPage::Construct(const FArguments& Args)
{
	Of = Args._Account;
	OnClose = Args._OnClose;
	bFramed = Args._bFramed;
	SetFlowDirectionPreference(EFlowDirectionPreference::Culture);
	ChildSlot[SAssignNew(Place, SBox).WidthOverride(760.f)];
	if (UWowAccountSubsystem* A = Of.Get())
	{
		Changed = A->OnChanged.AddSP(this, &SWowAccountPage::Build);
		if (!A->HasPass())
		{
			bBusy = true;
			A->SignIn(Then(nullptr));
		}
		else
		{
			A->Refresh(FWowAccountDone());
		}
	}
	Build();
}

SWowAccountPage::~SWowAccountPage()
{
	if (UWowAccountSubsystem* A = Of.Get())
	{
		A->OnChanged.Remove(Changed);
	}
}

void SWowAccountPage::Say(const FText& Words, bool bBad)
{
	bBusy = false;
	Said = Words;
	bSaidBad = bBad;
	Build();
}

void SWowAccountPage::SayKey(const FString& Key, bool bBad)
{
	Say(Key.IsEmpty() ? FText::GetEmpty() : Str(Key), bBad);
}

FWowAccountDone SWowAccountPage::Then(const TCHAR* Good)
{
	const FString Key = Good ? Good : TEXT("");
	return FWowAccountDone::CreateSP(this, &SWowAccountPage::SayAfter, Key);
}

void SWowAccountPage::Ask(const FText& Words, TFunction<void()> OnYes)
{
	Question = Words;
	Yes = MoveTemp(OnYes);
	Said = FText::GetEmpty();
	bBusy = false;
	Build();
}

TSharedRef<SWidget> SWowAccountPage::Press(const FText& Words, TFunction<void()> OnPress, bool bMain, bool bDanger)
{
	return SNew(SButton)
		.ButtonStyle(&Button(bMain, bDanger))
		.ContentPadding(FMargin(22.f, 11.f))
		.IsEnabled_Lambda([this]() { return !bBusy; })
		.OnClicked_Lambda([Does = MoveTemp(OnPress)]() { Does(); return FReply::Handled(); })
		[SNew(STextBlock).Text(Words).Font(Font(16, true)).Justification(ETextJustify::Center)];
}

void SWowAccountPage::Build()
{
	UWowAccountSubsystem* A = Of.Get();
	const TSharedRef<SVerticalBox> List = SNew(SVerticalBox);
	auto Row = [&List](const TSharedRef<SWidget>& What, float Gap = 10.f, float Above = 0.f) { List->AddSlot().AutoHeight().Padding(0.f, Above, 0.f, Gap)[What]; };
	// Only as wide as it is, from the side reading starts at (a row left to fill hugs the left in Arabic too).
	auto Start = [&List](const TSharedRef<SWidget>& What, float Gap = 10.f) { List->AddSlot().AutoHeight().HAlign(HAlign_Left).Padding(0.f, 0.f, 0.f, Gap)[What]; };
	auto Beside = [](const TSharedRef<SWidget>& Wide, const TSharedRef<SWidget>& Button) {
		return SNew(SHorizontalBox) + SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center).Padding(0.f, 0.f, 12.f, 0.f)[Wide]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[Button];
	};
	const FText Typed = NameBox.IsValid() ? NameBox->GetText() : FText::GetEmpty();
	NameBox.Reset();
	CodeBox.Reset();
	if (bFramed)
	{
		Row(Beside(Words(Str(TEXT("account.title")), 28, Brass, true), Press(Str(TEXT("account.close")), [this]() { if (OnClose) { OnClose(); } })), 18.f);
	}
	if (!Said.IsEmpty() || bBusy)
	{
		Row(Words(bBusy ? Str(TEXT("account.wait")) : Said, 17, bBusy ? Dim : bSaidBad ? Red : Leaf, true), 16.f);
	}
	if (!Question.IsEmpty())
	{
		Row(Words(Question, 19, Sand), 20.f);
		Start(SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().Padding(0.f, 0.f, 12.f, 0.f)[Press(Str(TEXT("account.no")), [this]() { Question = FText::GetEmpty(); Yes = nullptr; Build(); }, true)]
			+ SHorizontalBox::Slot().AutoWidth()[Press(Str(TEXT("account.yes")), [this]() {
				const TFunction<void()> Does = MoveTemp(Yes);
				Question = FText::GetEmpty();
				Yes = nullptr;
				bBusy = true;
				Build();
				Does();
			}, false, true)]);
	}
	else if (A && A->HasPass() && A->Account().Soldiers.Num() > 0)
	{
		const FWowAccount& Mine = A->Account();
		const FWowSoldier& S = Mine.Soldiers[0];
		// The soldier.
		Row(Words(FText::FromString(S.Name), 24, Sand, true), 2.f);
		Row(Words(Fill(TEXT("account.level"), TEXT("n"), FText::AsNumber(S.Level)), 16, Dim), 6.f);
		FText How = Str(TEXT("account.guest"));
		if (Mine.Links.Num() > 0)
		{
			TArray<FText> Names;
			for (const FString& L : Mine.Links)
			{
				Names.Add(Str(TEXT("account.link.") + L));
			}
			How = Fill(TEXT("account.tied"), TEXT("who"), FText::Join(FText::FromString(IsRtl() ? TEXT("\u060C ") : TEXT(", ")), Names));
		}
		Row(Words(How, 16, Dim), 18.f);
		SAssignNew(NameBox, SEditableTextBox).Style(&Field()).Font(Font(17)).HintText(Str(TEXT("account.name"))).Text(Typed);
		Row(Beside(NameBox.ToSharedRef(), Press(Str(TEXT("account.name.save")), [this, Id = S.Id]() {
			UWowAccountSubsystem* Now = Of.Get();
			const FString New = NameBox.IsValid() ? NameBox->GetText().ToString().TrimStartAndEnd() : FString();
			if (Now && !New.IsEmpty())
			{
				bBusy = true;
				Now->RenameSoldier(Id, New, Then(TEXT("account.name.saved")));
			}
		})), 18.f);
		// Another device.
		if (!Code.IsEmpty())
		{
			Start(Words(FText::FromString(Code), 40, Rgb(0xF0CB7E), true), 2.f);
			Row(Words(TAttribute<FText>::CreateSPLambda(this, [this]() {
				const int32 Left = FMath::Max(0, FMath::CeilToInt32(CodeUntil - FPlatformTime::Seconds()));
				return Fill(TEXT("account.code.told"), TEXT("time"), FText::AsTimespan(FTimespan::FromSeconds(Left)));
			}), 16, Dim), 14.f);
		}
		SAssignNew(CodeBox, SEditableTextBox).Style(&Field()).Font(Font(17)).HintText(Str(TEXT("account.code.have")));
		Row(Beside(CodeBox.ToSharedRef(), Press(Str(TEXT("account.code.use")), [this]() { MoveHere(CodeBox.IsValid() ? CodeBox->GetText().ToString() : FString(), false); })));
		const TSharedRef<SWrapBox> Ways = SNew(SWrapBox).UseAllottedSize(true).InnerSlotPadding(FVector2D(12.0, 10.0));
		auto Way = [&Ways](const TSharedRef<SWidget>& B) { Ways->AddSlot()[B]; };
		Way(Press(Str(TEXT("account.code.make")), [this]() {
			if (UWowAccountSubsystem* Now = Of.Get())
			{
				bBusy = true;
				Now->NewMoveCode(FWowMoveCode::CreateSP(this, &SWowAccountPage::Told));
			}
		}, true));
		// The sign-ins this device can show (none until their products are made), and those tied.
		for (const FString& P : UWowAccountSubsystem::Providers())
		{
			if (!Mine.Links.Contains(P))
			{
				Way(Press(Fill(TEXT("account.tie"), TEXT("who"), Str(TEXT("account.link.") + P)), [this, P]() {
					if (UWowAccountSubsystem* Now = Of.Get())
					{
						bBusy = true;
						Now->Tie(P, Then(nullptr));
					}
				}));
			}
		}
		for (const FString& P : Mine.Links)
		{
			Way(Press(Fill(TEXT("account.untie"), TEXT("who"), Str(TEXT("account.link.") + P)), [this, P]() {
				if (UWowAccountSubsystem* Now = Of.Get())
				{
					bBusy = true;
					Now->RemoveLink(P, Then(nullptr));
				}
			}));
		}
		Row(Ways, 20.f);
		// The age group: asked once, said plainly why.
		if (Mine.Age.IsEmpty())
		{
			Row(Words(Str(TEXT("account.age")), 16, Dim), 8.f);
			const TSharedRef<SHorizontalBox> Ages = SNew(SHorizontalBox);
			for (const TCHAR* Band : {TEXT("child"), TEXT("teen"), TEXT("adult")})
			{
				Ages->AddSlot().AutoWidth().Padding(0.f, 0.f, 12.f, 0.f)[Press(Str(FString(TEXT("account.age.")) + Band), [this, Band]() {
					if (UWowAccountSubsystem* Now = Of.Get())
					{
						bBusy = true;
						Now->SetAge(Band, Then(nullptr));
					}
				})];
			}
			Start(Ages, 20.f);
		}
		// One's own data: a copy, or gone.
		Start(SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().Padding(0.f, 0.f, 12.f, 0.f)[Press(Str(TEXT("account.copy")), [this]() {
				if (UWowAccountSubsystem* Now = Of.Get())
				{
					bBusy = true;
					Now->SaveCopy(FWowAccountCopy::CreateSP(this, &SWowAccountPage::Copied));
				}
			})]
			+ SHorizontalBox::Slot().AutoWidth()[Press(Str(TEXT("account.delete")), [this]() {
				Ask(Str(TEXT("account.delete.sure")), [this]() {
					if (UWowAccountSubsystem* Now = Of.Get())
					{
						Code.Reset();
						Now->Erase(Then(TEXT("account.delete.done")));
					}
				});
			}, false, true)], 0.f);
	}
#if PLATFORM_DESKTOP
	// For whoever has to tell us what went wrong: the files, theirs to read first and to send. (On a phone
	// they are not a player's to reach; there the stores collect the crashes.)
	if (Question.IsEmpty())
	{
		Row(Words(Str(TEXT("account.files.told")), 16, Dim), 8.f, 22.f);
		Start(Press(Str(TEXT("account.files")), []() { UWowDiary::OpenFolder(); }), 0.f);
	}
#endif
	const TSharedRef<SWidget> Inside = SNew(SScrollBox) + SScrollBox::Slot()[List];
	if (bFramed)
	{
		static const FSlateRoundedBoxBrush Back(WowAccountLook::Panel, 12.f, Rgb(0x3A4A42), 1.f);
		Place->SetContent(SNew(SBorder).BorderImage(&Back).Padding(FMargin(34.f, 28.f))[Inside]);
	}
	else
	{
		Place->SetContent(Inside);
	}
}

void SWowAccountPage::SayAfter(const FString& Error, FString Good)
{
	SayKey(Error.IsEmpty() ? Good : Error, !Error.IsEmpty());
}

void SWowAccountPage::Told(const FString& Error, const FString& NewCode, int32 Seconds)
{
	Code = Error.IsEmpty() ? NewCode : FString();
	CodeUntil = FPlatformTime::Seconds() + Seconds;
	SayKey(Error, true);
}

void SWowAccountPage::Copied(const FString& Error, const FString& File)
{
	if (Error.IsEmpty())
	{
		Say(Fill(TEXT("account.copy.done"), TEXT("file"), FText::FromString(File)));
	}
	else
	{
		SayKey(Error, true);
	}
}

void SWowAccountPage::MoveHere(const FString& Typed, bool bReplace)
{
	UWowAccountSubsystem* A = Of.Get();
	if (!A || Typed.TrimStartAndEnd().IsEmpty())
	{
		return;
	}
	bBusy = true;
	A->MoveHere(Typed, bReplace, FWowAccountDone::CreateSPLambda(this, [this, Typed](const FString& Error) {
		if (Error == TEXT("online.err_device_in_use"))
		{
			Ask(Str(TEXT("account.code.replace")), [this, Typed]() { MoveHere(Typed, true); });
			return;
		}
		SayKey(Error.IsEmpty() ? FString(TEXT("account.code.done")) : Error, !Error.IsEmpty());
	}));
}

void SWowAccountPage::Tick(const FGeometry& Geo, const double Now, const float Dt)
{
	SCompoundWidget::Tick(Geo, Now, Dt);
	if (!Code.IsEmpty() && FPlatformTime::Seconds() >= CodeUntil)
	{
		Code.Reset();
		Build();
	}
}

TSharedPtr<SWidget> SWowAccountPage::First() const
{
	return NameBox ? TSharedPtr<SWidget>(NameBox) : ConstCastSharedRef<SWidget>(AsShared()).ToSharedPtr();
}

FReply SWowAccountPage::OnKeyDown(const FGeometry& Geo, const FKeyEvent& Event)
{
	if (bFramed && OnClose && (Event.GetKey() == EKeys::Escape || Event.GetKey() == EKeys::Gamepad_FaceButton_Right))
	{
		OnClose();
		return FReply::Handled();
	}
	return SCompoundWidget::OnKeyDown(Geo, Event);
}

void SWowAccountPage::Toggle(UWorld* World)
{
	static TWeakPtr<SWidget> Open;
	UGameViewportClient* View = World ? World->GetGameViewport() : nullptr;
	APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
	if (!View || !PC)
	{
		return;
	}
	const TWeakObjectPtr<UGameViewportClient> WeakView(View);
	const TWeakObjectPtr<APlayerController> WeakPlayer(PC);
	auto Close = [WeakView, WeakPlayer]() {
		if (const TSharedPtr<SWidget> Shown = Open.Pin(); Shown && WeakView.IsValid())
		{
			WeakView->RemoveViewportWidgetContent(Shown.ToSharedRef());
		}
		Open.Reset();
		if (APlayerController* P = WeakPlayer.Get())
		{
			P->SetShowMouseCursor(false);
			P->SetInputMode(FInputModeGameOnly());
		}
	};
	if (Open.IsValid())
	{
		Close();
		return;
	}
	const TSharedRef<SWowAccountPage> Page = SNew(SWowAccountPage).Account(UWowAccountSubsystem::Of(World)).OnClose(Close);
	const TSharedRef<SWidget> Whole = SNew(SOverlay) + SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center).Padding(20.f)[Page];
	Open = Whole;
	View->AddViewportWidgetContent(Whole, 50);
	PC->SetShowMouseCursor(true);
	FInputModeGameAndUI Mode;
	Mode.SetWidgetToFocus(Page);
	PC->SetInputMode(Mode);
}

static FAutoConsoleCommandWithWorld WowAccountCommand(TEXT("WowAccount"), TEXT("Shows the player's account page over the game."),
	FConsoleCommandWithWorldDelegate::CreateStatic(&SWowAccountPage::Toggle));

#if __has_include("UI/WowShell.h")

// The same page inside the menus: `EWowPage::Account` in WowPages::Make returns WowPages::Account(Shell).
class SWowAccountMenuPage : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowAccountMenuPage) {}
	SLATE_END_ARGS()
	void Construct(const FArguments&, SWowShell& InShell)
	{
		Shell = &InShell;
		ChildSlot.HAlign(HAlign_Center).VAlign(VAlign_Top)
			[SNew(SWowPanel).Padding(FMargin(40.f, 34.f))[SAssignNew(Inside, SWowAccountPage).Account(UWowAccountSubsystem::Of(InShell.Owner())).bFramed(false)]];
	}
	virtual TSharedPtr<SWidget> First() const override { return Inside ? Inside->First() : nullptr; }
	virtual FText Title() const override { return Str(TEXT("account.title")); }

private:
	TSharedPtr<SWowAccountPage> Inside;
};

namespace WowPages
{
	TSharedRef<SWowPage> Account(SWowShell& Shell)
	{
		return SNew(SWowAccountMenuPage, Shell);
	}
}

#endif
