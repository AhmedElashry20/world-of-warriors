// The settings page: graphics, sound, controls and the game, each a tab of rows; beside them what the
// chosen row does, with a drawing of it where words are not enough (the crosshair, a key taken from
// another action). Everything takes hold as it is changed; a new resolution or window asks to be kept
// and goes back by itself when nobody answers.
#include "UI/WowShell.h"

#include "Framework/Application/SlateApplication.h"
#include "Game/WowUserSettings.h"
#include "GenericPlatform/GenericApplication.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCombat.h"
#include "Rules/WowKeys.h"
#include "Scalability.h"
#include "UI/WowUiSubsystem.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
	using namespace WowUi;

	enum class ETab : uint8 { Graphics, Sound, Controls, Game, Count };

	UWowUserSettings* Mine()
	{
		return UWowUserSettings::Mutable();
	}

	// Sets one of the player's own settings and lets it take hold.
	template <typename T>
	TFunction<void(T)> Putting(T UWowUserSettings::*Which)
	{
		return [Which](T V) {
			if (UWowUserSettings* S = Mine())
			{
				S->*Which = V;
				S->Changed();
			}
		};
	}

	template <typename T>
	TFunction<T()> Getting(T UWowUserSettings::*Which)
	{
		return [Which]() { return UWowUserSettings::Get().*Which; };
	}

	// What the keys do, in the order they are shown; the action's name as AWowPlayerController made it.
	struct FAct
	{
		FString Action;
		const TCHAR* Key;
		const TCHAR* DefaultKey = nullptr;  // only this one of its slots (the four ways to walk)
	};
	struct FActs
	{
		const TCHAR* Heading;
		TArray<FAct> All;
	};

	FString Bit(uint32 B)
	{
		return FString::Printf(TEXT("Button%u"), B);
	}

	const TArray<FActs>& Acts()
	{
		static const TArray<FActs> All = {
			{TEXT("ui.keys.move"), {{TEXT("Move"), TEXT("ui.act.forward"), TEXT("W")}, {TEXT("Move"), TEXT("ui.act.back"), TEXT("S")}, {TEXT("Move"), TEXT("ui.act.left"), TEXT("A")},
				{TEXT("Move"), TEXT("ui.act.right"), TEXT("D")}, {Bit(Wow::Input::Sprint), TEXT("ui.act.sprint")}, {Bit(Wow::Input::Walk), TEXT("ui.act.walk")},
				{Bit(Wow::Input::Jump), TEXT("ui.act.jump")}, {Bit(Wow::Input::Crouch), TEXT("ui.act.crouch")}, {Bit(Wow::Input::Prone), TEXT("ui.act.prone")},
				{Bit(Wow::Input::LeanLeft), TEXT("ui.act.lean_left")}, {Bit(Wow::Input::LeanRight), TEXT("ui.act.lean_right")}}},
			{TEXT("ui.keys.fight"), {{Bit(Wow::Input::Fire), TEXT("ui.act.fire")}, {Bit(Wow::Input::Aim), TEXT("ui.act.aim")}, {Bit(Wow::Input::Reload), TEXT("ui.act.reload")},
				{TEXT("Primary"), TEXT("ui.act.primary")}, {TEXT("Pistol"), TEXT("ui.act.pistol")}, {TEXT("Second"), TEXT("ui.act.second")}, {TEXT("NextGun"), TEXT("ui.act.next_gun")},
				{TEXT("Holster"), TEXT("ui.act.holster")}, {Bit(Wow::Input::FireMode), TEXT("ui.act.fire_mode")}, {TEXT("LookOver"), TEXT("ui.act.look_over")}, {TEXT("PickGun"), TEXT("ui.act.pick_gun")},
				{Bit(Wow::Input::Grenade), TEXT("ui.act.grenade")}, {TEXT("GrenadeKind"), TEXT("ui.act.kind")},
				{Bit(Wow::Input::Melee), TEXT("ui.act.melee")}}},
			{TEXT("ui.keys.body"), {{Bit(Wow::Input::Use), TEXT("ui.act.use")}, {Bit(Wow::Input::Heal), TEXT("ui.act.heal")}, {Bit(Wow::Input::Boost), TEXT("ui.act.boost")},
				{TEXT("Eat"), TEXT("ui.act.eat")}, {TEXT("Drink"), TEXT("ui.act.drink")}, {TEXT("NightVision"), TEXT("ui.act.nvg")}}},
			{TEXT("ui.keys.windows"), {{TEXT("Sheet"), TEXT("ui.act.board")}, {TEXT("SheetOnly"), TEXT("ui.act.sheet")}, {TEXT("Map"), TEXT("ui.act.map")}, {TEXT("ThirdPerson"), TEXT("ui.act.behind")}}},
		};
		return All;
	}

	// The name of the action a slot belongs to, for "that key was on ...".
	FText SlotName(const FString& Slot)
	{
		FString Action, Default;
		Slot.Split(TEXT(":"), &Action, &Default);
		for (const FActs& G : Acts())
		{
			for (const FAct& A : G.All)
			{
				if (A.Action == Action && (!A.DefaultKey || Default == A.DefaultKey))
				{
					return Str(A.Key);
				}
			}
		}
		return FText::AsCultureInvariant(Action);
	}
}

class SWowSettings : public SWowPage
{
public:
	SLATE_BEGIN_ARGS(SWowSettings) {}
	SLATE_END_ARGS()

	void Construct(const FArguments&, SWowShell& Of)
	{
		Shell = &Of;
		static const TPair<const TCHAR*, FName> Tabs[] = {{TEXT("ui.set.graphics"), FName("ui_screen")}, {TEXT("settings.tab_sound"), FName("ui_sound")},
			{TEXT("settings.tab_controls"), FName("ui_gamepad")}, {TEXT("ui.set.game"), FName("btn_settings")}};
		const TSharedRef<SHorizontalBox> Line = SNew(SHorizontalBox);
		for (int32 I = 0; I < UE_ARRAY_COUNT(Tabs); ++I)
		{
			Line->AddSlot().AutoWidth()
			[
				SNew(SWowChip).bTab(true).Icon(Tabs[I].Value).Text(Str(Tabs[I].Key)).Width(264.f).Height(62.f).IsChosen([this, I]() { return static_cast<int32>(Tab) == I; })
					.OnPress([this, I]() { Open(static_cast<ETab>(I), true); })
			];
		}
		ChildSlot
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 20.f)[Line]
			+ SVerticalBox::Slot().FillHeight(1.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(1.f).Padding(0.f, 0.f, 28.f, 0.f)[SAssignNew(List, SWowColumn)]
				+ SHorizontalBox::Slot().AutoWidth()
				[
					SNew(SBox).WidthOverride(520.f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().FillHeight(1.f)
						[
							SNew(SWowPanel).Padding(FMargin(32.f, 28.f)).Shade(0.88f)
							[
								SNew(SVerticalBox)
								+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 12.f)
								[
									SNew(STextBlock).Font(Font(20.f, true)).ColorAndOpacity(Colour::Bright).AutoWrapText(true).Text_Lambda([this]() { return Seen.IsValid() ? Seen.Pin()->Name : FText::GetEmpty(); })
								]
								+ SVerticalBox::Slot().AutoHeight()
								[
									SNew(STextBlock).Font(Font(15.f)).ColorAndOpacity(Colour::Sand).AutoWrapText(true).LineHeightPercentage(1.15f)
										.Text_Lambda([this]() { return Seen.IsValid() ? Seen.Pin()->Hint : FText::GetEmpty(); })
								]
								+ SVerticalBox::Slot().FillHeight(1.f).Padding(0.f, 20.f, 0.f, 0.f)[SNew(SWowDrawing).Draw([this](const FWowPen& Pen, double Now) { Aside(Pen, Now); })]
								+ SVerticalBox::Slot().AutoHeight()
								[
									SNew(STextBlock).Font(Font(15.f, true)).ColorAndOpacity(Rgb(0xF08A78)).AutoWrapText(true).Text_Lambda([this]() { return Taken; })
								]
							]
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 16.f, 0.f, 0.f)
						[
							SNew(SWowButton).Icon("ui_reset").Text_Lambda([this]() { return Str(Tab == ETab::Controls ? TEXT("ui.set.reset_keys") : TEXT("ui.set.reset")); }).OnPress([this]() { AskReset(); })
						]
					]
				]
			]
		];
		Open(ETab::Graphics, false);
	}
	virtual TSharedPtr<SWidget> First() const override { return List->First(); }
	virtual FText Title() const override { return Str(TEXT("menu.settings")); }
	virtual bool StepTab(int32 Way) override
	{
		const int32 N = static_cast<int32>(ETab::Count);
		Open(static_cast<ETab>((static_cast<int32>(Tab) + Way + N) % N), true);
		return true;
	}
	virtual void AddPrompts(TArray<FWowPrompt>& Out) const override
	{
		Out.Add({EKeys::Q, EKeys::Gamepad_LeftShoulder, FText::GetEmpty()});
		Out.Add({EKeys::E, EKeys::Gamepad_RightShoulder, Str(TEXT("ui.do.tabs"))});
		if (Tab == ETab::Controls && Seen.IsValid() && Seen.Pin()->Preview == FName("keys"))
		{
			Out.Add({EKeys::Delete, EKeys::Gamepad_FaceButton_Top, Str(TEXT("ui.do.unbind"))});
		}
	}
	virtual void Closing() override
	{
		if (UWowUserSettings* S = Mine())
		{
			S->SaveSettings();
		}
	}
	void OpenTab(int32 I) { Open(static_cast<ETab>(I), true); }

private:
	void Open(ETab To, bool bHand)
	{
		Tab = To;
		Taken = FText::GetEmpty();
		List->Clear();
		Seen.Reset();
		switch (Tab)
		{
		case ETab::Graphics:
			Graphics();
			break;
		case ETab::Sound:
			Sound();
			break;
		case ETab::Controls:
			Controls();
			break;
		default:
			Game();
			break;
		}
		if (bHand && List->First())
		{
			FSlateApplication::Get().SetAllUserFocus(List->First(), EFocusCause::SetDirectly);
		}
	}

	// ---- Adding rows ----
	void Row(const TSharedRef<SWowRow>& R, FName Preview = NAME_None)
	{
		if (!Preview.IsNone())
		{
			R->Preview = Preview;
		}
		TWeakPtr<SWowRow> Weak = R;
		R->OnLit = [this, Weak]() {
			Seen = Weak;
			Taken = FText::GetEmpty();
		};
		List->Add(R);
		if (!Seen.IsValid())
		{
			Seen = R;
		}
	}

	void Heading(const TCHAR* Key)
	{
		List->Add(SNew(SBox).Padding(FMargin(6.f, 18.f, 6.f, 4.f))[Words(Str(Key), 20.f, true, Colour::Brass)], false);
	}

	static FText Hint(const TCHAR* Key)
	{
		return Str(FString(Key) + TEXT(".hint"));
	}

	void Switch(const TCHAR* Key, bool UWowUserSettings::*Which)
	{
		Row(SNew(SWowSwitchRow).Name(Str(Key)).Hint(Hint(Key)).Get(Getting(Which)).Set(Putting(Which)));
	}

	void Slider(const TCHAR* Key, float UWowUserSettings::*Which, float Min, float Max, float Step, TFunction<FText(float)> Shown = nullptr, FName Preview = NAME_None)
	{
		Row(SNew(SWowSliderRow).Name(Str(Key)).Hint(Hint(Key)).Min(Min).Max(Max).Step(Step).Get(Getting(Which)).Set(Putting(Which)).Shown(MoveTemp(Shown)), Preview);
	}

	// The graphics levels: low .. cinematic (the last for a machine with a desk under it).
	static constexpr int32 Levels = PLATFORM_DESKTOP ? 5 : 4;
	static FText NameOfLevel(int32 I)
	{
		static const TCHAR* Names[] = {TEXT("settings.gfx_low"), TEXT("settings.gfx_medium"), TEXT("settings.gfx_high"), TEXT("settings.gfx_ultra"), TEXT("ui.set.cinematic")};
		return Str(Names[FMath::Clamp(I, 0, 4)]);
	}

	// The level all of them are at, or -1. (The engine's own question also wants the picture's size to be the level's.)
	static int32 OneLevel()
	{
		const Scalability::FQualityLevels Q = Scalability::GetQualityLevels();
		for (const int32 L : {Q.AntiAliasingQuality, Q.ShadowQuality, Q.GlobalIlluminationQuality, Q.ReflectionQuality, Q.PostProcessQuality, Q.TextureQuality, Q.EffectsQuality, Q.FoliageQuality})
		{
			if (L != Q.ViewDistanceQuality)
			{
				return -1;
			}
		}
		return FMath::Min(Levels - 1, Q.ViewDistanceQuality);
	}

	void Level(const TCHAR* Key, int32 Scalability::FQualityLevels::*Which)
	{
		Row(SNew(SWowChoiceRow).Name(Str(Key)).Hint(Hint(Key)).Count([]() { return Levels; }).NameOf([](int32 I) { return NameOfLevel(I); })
			.Get([Which]() { return FMath::Clamp(Scalability::GetQualityLevels().*Which, 0, Levels - 1); })
			.Set([Which](int32 I) {
				if (UWowUserSettings* S = Mine())
				{
					Scalability::FQualityLevels Q = Scalability::GetQualityLevels();
					Q.*Which = I;
					S->ScalabilityQuality = Q;
					S->ApplyNonResolutionSettings();
					S->SaveSettings();
				}
			}));
	}

	void Graphics()
	{
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("ui.set.preset"))).Hint(Hint(TEXT("ui.set.preset"))).Count([]() { return Levels; })
			.NameOf([](int32 I) { return I < 0 ? Str(TEXT("settings.preset_custom")) : NameOfLevel(I); })
			.Get([]() { return OneLevel(); })
			.Set([](int32 I) {
				if (UWowUserSettings* S = Mine())
				{
					// (The render scale is a row of its own: a preset leaves it as it is.)
					const float Scale = S->ScalabilityQuality.ResolutionQuality;
					S->SetOverallScalabilityLevel(I);
					S->ScalabilityQuality.ResolutionQuality = Scale;
					S->ApplyNonResolutionSettings();
					S->SaveSettings();
				}
			}));

		if (FWowFitting::CanMeasure())
		{
			List->Add(SNew(SWowButton).Icon("btn_settings").Width(520.f)
				.Text_Lambda([this]() {
					const UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell->Owner());
					return Str(Ui && Ui->Fitting.IsOn() ? TEXT("ui.set.fitting") : TEXT("ui.set.fit"));
				})
				.OnPress([this]() {
					if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell->Owner()))
					{
						Ui->Fitting.Begin();
					}
				}));
		}

		Heading(TEXT("ui.set.screen"));
		static const TCHAR* Windows[] = {TEXT("ui.window.full"), TEXT("ui.window.borderless"), TEXT("ui.window.window")};
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("ui.set.window"))).Hint(Hint(TEXT("ui.set.window"))).Count([]() { return 3; }).NameOf([](int32 I) { return Str(Windows[FMath::Clamp(I, 0, 2)]); })
			.Get([]() { return static_cast<int32>(UWowUserSettings::Get().GetFullscreenMode()); })
			.Set([this](int32 I) { Screen(UWowUserSettings::Get().GetScreenResolution(), static_cast<EWindowMode::Type>(I)); }));
		Sizes();
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("ui.set.resolution"))).Hint(Hint(TEXT("ui.set.resolution"))).Count([this]() { return AllSizes.Num(); })
			.NameOf([this](int32 I) {
				const FIntPoint P = AllSizes.IsValidIndex(I) ? AllSizes[I] : UWowUserSettings::Get().GetScreenResolution();
				return FText::Format(INVTEXT("\u2068{0} \u00D7 {1}\u2069"), InDigits(FString::FromInt(P.X)), InDigits(FString::FromInt(P.Y)));
			})
			.Get([this]() { return AllSizes.IndexOfByKey(UWowUserSettings::Get().GetScreenResolution()); })
			.Set([this](int32 I) {
				if (AllSizes.IsValidIndex(I))
				{
					Screen(AllSizes[I], UWowUserSettings::Get().GetFullscreenMode());
				}
			}));
		Row(SNew(SWowSliderRow).Name(Str(TEXT("settings.render_scale"))).Hint(Hint(TEXT("ui.set.render_scale"))).Min(50.f).Max(100.f).Step(5.f)
			.Get([]() { const float R = UWowUserSettings::Get().ScalabilityQuality.ResolutionQuality; return R > 0.f ? R : 100.f; })
			.Set([](float V) {
				if (UWowUserSettings* S = Mine())
				{
					S->ScalabilityQuality.ResolutionQuality = V;
					S->ApplyNonResolutionSettings();
					S->SaveSettings();
				}
			}).Shown([](float V) { return Percent(V / 100.f); }));
		Row(SNew(SWowSwitchRow).Name(Str(TEXT("ui.set.steady"))).Hint(Hint(TEXT("ui.set.steady"))).Get([]() { return UWowUserSettings::Get().IsDynamicResolutionEnabled(); }).Set([](bool b) {
			if (UWowUserSettings* S = Mine())
			{
				S->SetDynamicResolutionEnabled(b);
				S->ApplyNonResolutionSettings();
				S->SaveSettings();
			}
		}));
		static const float Limits[] = {30.f, 60.f, 90.f, 120.f, 144.f, 0.f};
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("settings.max_fps"))).Hint(Hint(TEXT("ui.set.fps"))).Count([]() { return static_cast<int32>(UE_ARRAY_COUNT(Limits)); })
			.NameOf([](int32 I) { return I < 0 ? Str(TEXT("settings.preset_custom")) : Limits[I] > 0.f ? Number(FMath::RoundToInt(Limits[I])) : Str(TEXT("settings.fps_none")); })
			.Get([]() {
				const float Now = UWowUserSettings::Get().GetFrameRateLimit();
				for (int32 I = 0; I < UE_ARRAY_COUNT(Limits); ++I)
				{
					if (FMath::IsNearlyEqual(Limits[I], Now, 0.5f))
					{
						return I;
					}
				}
				return -1;
			})
			.Set([](int32 I) {
				if (UWowUserSettings* S = Mine())
				{
					S->SetFrameRateLimit(Limits[I]);
					S->ApplyNonResolutionSettings();
					S->SaveSettings();
				}
			}));
		Row(SNew(SWowSwitchRow).Name(Str(TEXT("ui.set.vsync"))).Hint(Hint(TEXT("ui.set.vsync"))).Get([]() { return UWowUserSettings::Get().IsVSyncEnabled(); }).Set([](bool b) {
			if (UWowUserSettings* S = Mine())
			{
				S->SetVSyncEnabled(b);
				S->ApplyNonResolutionSettings();
				S->SaveSettings();
			}
		}));
		if (UWowUserSettings::Get().SupportsHDRDisplayOutput())
		{
			Switch(TEXT("ui.set.hdr"), &UWowUserSettings::bHdr);
		}
		Slider(TEXT("ui.set.brightness"), &UWowUserSettings::Brightness, 0.6f, 1.6f, 0.05f, nullptr, "brightness");
		Slider(TEXT("settings.fov"), &UWowUserSettings::Fov, UWowUserSettings::FovMin, UWowUserSettings::FovMax, 1.f,
			[](float V) { return FText::Format(INVTEXT("{0}\u00B0"), Number(FMath::RoundToInt(V))); }, "fov");
		Switch(TEXT("ui.set.blur"), &UWowUserSettings::bMotionBlur);
		Slider(TEXT("ui.set.sharpness"), &UWowUserSettings::Sharpness, 0.f, 1.f, 0.05f, [](float V) { return Percent(V); });
		Switch(TEXT("ui.set.sunbeams"), &UWowUserSettings::bSunbeams);
		Switch(TEXT("ui.set.grain"), &UWowUserSettings::bFilmGrain);

		Heading(TEXT("ui.set.detail"));
		Level(TEXT("settings.shadows"), &Scalability::FQualityLevels::ShadowQuality);
		Level(TEXT("ui.set.light"), &Scalability::FQualityLevels::GlobalIlluminationQuality);
		Level(TEXT("ui.set.reflections"), &Scalability::FQualityLevels::ReflectionQuality);
		Level(TEXT("ui.set.textures"), &Scalability::FQualityLevels::TextureQuality);
		Level(TEXT("ui.set.far"), &Scalability::FQualityLevels::ViewDistanceQuality);
		Level(TEXT("ui.set.foliage"), &Scalability::FQualityLevels::FoliageQuality);
		Level(TEXT("ui.set.effects"), &Scalability::FQualityLevels::EffectsQuality);
		Level(TEXT("ui.set.post"), &Scalability::FQualityLevels::PostProcessQuality);
		Level(TEXT("ui.set.edges"), &Scalability::FQualityLevels::AntiAliasingQuality);
		Switch(TEXT("ui.set.show_fps"), &UWowUserSettings::bShowFps);
	}

	void Sound()
	{
		const auto Volume = [this](const TCHAR* Key, float UWowUserSettings::*Which, FName Try) {
			Row(SNew(SWowSliderRow).Name(Str(Key)).Hint(Hint(Key)).Get(Getting(Which)).Set([this, Which, Try](float V) {
				Putting(Which)(V);
				if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell->Owner()))
				{
					Ui->ApplyVolumes();
				}
				if (!Try.IsNone())
				{
					UWowUiSubsystem::Play(Try);
				}
			}));
		};
		Volume(TEXT("ui.set.master"), &UWowUserSettings::MasterVolume, "confirm");
		Volume(TEXT("settings.sfx_volume"), &UWowUserSettings::EffectsVolume, "confirm");
		Volume(TEXT("settings.ambience_volume"), &UWowUserSettings::AmbienceVolume, NAME_None);
		Volume(TEXT("ui.set.music"), &UWowUserSettings::MusicVolume, NAME_None);
		Volume(TEXT("ui.set.voice"), &UWowUserSettings::VoiceVolume, NAME_None);
	}

	void Controls()
	{
		const auto Times = [](float V) { return FText::Format(INVTEXT("\u2068{0}\u00D7\u2069"), Decimal(V, 2)); };
		Heading(TEXT("ui.set.look"));
		Slider(TEXT("settings.mouse_sensitivity"), &UWowUserSettings::Sensitivity, 0.1f, 3.f, 0.05f, Times);
		Slider(TEXT("ui.set.aim_sensitivity"), &UWowUserSettings::AimSensitivity, 0.2f, 2.f, 0.05f, Times);
		Slider(TEXT("ui.set.scope_sensitivity"), &UWowUserSettings::ScopeSensitivity, 0.2f, 2.f, 0.05f, Times);
		Slider(TEXT("ui.set.stick_sensitivity"), &UWowUserSettings::StickSensitivity, 0.8f, 6.f, 0.1f, [](float V) { return Decimal(V, 1); });
		Switch(TEXT("settings.invert_y"), &UWowUserSettings::bInvertY);
		Heading(TEXT("ui.set.hold"));
		Switch(TEXT("ui.set.toggle_aim"), &UWowUserSettings::bToggleAim);
		Switch(TEXT("ui.set.toggle_crouch"), &UWowUserSettings::bToggleCrouch);
		Switch(TEXT("ui.set.toggle_lean"), &UWowUserSettings::bToggleLean);
		Switch(TEXT("ui.set.toggle_sprint"), &UWowUserSettings::bToggleSprint);
		UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell->Owner());
		if (!Ui)
		{
			return;
		}
		TWeakObjectPtr<UWowUiSubsystem> Weak(Ui);
		for (const FActs& G : Acts())
		{
			Heading(G.Heading);
			for (const FAct& A : G.All)
			{
				// Its place on the keyboard (or the mouse) and on the gamepad.
				TArray<SWowKeyRow::FPlace> Places = {{FString(), false}, {FString(), true}};
				for (const Wow::Keys::Slot& S : Ui->Keys().Slots())
				{
					if (UTF8_TO_TCHAR(S.Action.c_str()) != A.Action || (A.DefaultKey && FString(UTF8_TO_TCHAR(S.Default.c_str())) != A.DefaultKey))
					{
						continue;
					}
					SWowKeyRow::FPlace& P = Places[Wow::Keys::IsPad(S.Default) ? 1 : 0];
					if (P.Slot.IsEmpty())
					{
						P.Slot = UTF8_TO_TCHAR(S.Id().c_str());
					}
				}
				if (Places[0].Slot.IsEmpty() && Places[1].Slot.IsEmpty())
				{
					continue;
				}
				Row(SNew(SWowKeyRow).Name(Str(A.Key)).Hint(Str(TEXT("ui.keys.hint"))).Places(Places)
					.KeyOf([Weak](const FString& Slot) -> FKey { return Weak.IsValid() ? Weak->KeyOf(Slot) : EKeys::Invalid; })
					.Bind([this, Weak](const FString& Slot, const FKey& Key) {
						if (!Weak.IsValid())
						{
							return;
						}
						Weak->Rebind(Slot, Key);
						Taken = FText::GetEmpty();
						for (const FString& L : Weak->LastLosers())
						{
							Taken = Fill(TEXT("ui.keys.taken"), {{TEXT("key"), WowKey::LongName(Key)}, {TEXT("act"), SlotName(L)}});
						}
					}));
			}
		}
	}

	void Game()
	{
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("settings.language"))).Hint(Hint(TEXT("ui.set.language"))).Count([]() { return 2; })
			.NameOf([](int32 I) { return I == 1 ? INVTEXT("English") : INVTEXT("\u0627\u0644\u0639\u0631\u0628\u064A\u0629"); })
			.Get([]() { return UWowUserSettings::Get().LanguageNow() == TEXT("en") ? 1 : 0; })
			.Set([](int32 I) {
				if (UWowUserSettings* S = Mine())
				{
					S->Language = I == 1 ? TEXT("en") : TEXT("ar");
					S->Changed();
				}
			}));
		Heading(TEXT("ui.set.crosshair"));
		static const TCHAR* Shapes[] = {TEXT("ui.cross.cross"), TEXT("ui.cross.cross_dot"), TEXT("ui.cross.circle"), TEXT("ui.cross.dot"), TEXT("ui.cross.corners")};
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("ui.set.cross_shape"))).Hint(Hint(TEXT("ui.set.cross_shape"))).bLoops(true).Count([]() { return static_cast<int32>(EWowCrosshair::Count); })
			.NameOf([](int32 I) { return Str(Shapes[FMath::Clamp(I, 0, 4)]); }).Get([]() { return static_cast<int32>(UWowUserSettings::Get().Crosshair); })
			.Set([](int32 I) { Putting(&UWowUserSettings::Crosshair)(static_cast<EWowCrosshair>(I)); }), "crosshair");
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("ui.set.cross_colour"))).Hint(Hint(TEXT("ui.set.cross_colour"))).bLoops(true).Count([]() { return UWowUserSettings::CrosshairTints; })
			.NameOf([](int32) { return FText::GetEmpty(); }).TintOf([](int32 I) { return UWowUserSettings::CrosshairTint(I); }).Get(Getting(&UWowUserSettings::CrosshairColour))
			.Set(Putting(&UWowUserSettings::CrosshairColour)), "crosshair");
		Slider(TEXT("ui.set.cross_size"), &UWowUserSettings::CrosshairSize, 0.6f, 2.f, 0.1f, nullptr, "crosshair");
		Switch(TEXT("ui.set.hit_marker"), &UWowUserSettings::bHitMarker);
		Heading(TEXT("ui.set.sight"));
		Slider(TEXT("ui.set.hud_scale"), &UWowUserSettings::HudScale, 0.75f, 1.35f, 0.05f);
		Switch(TEXT("ui.set.map_turns"), &UWowUserSettings::bMinimapTurns);
		Switch(TEXT("ui.set.subtitles"), &UWowUserSettings::bSubtitles);
		static const TCHAR* Sights[] = {TEXT("ui.sight.normal"), TEXT("ui.sight.deuter"), TEXT("ui.sight.protan"), TEXT("ui.sight.tritan")};
		Row(SNew(SWowChoiceRow).Name(Str(TEXT("ui.set.colour_sight"))).Hint(Hint(TEXT("ui.set.colour_sight"))).Count([]() { return static_cast<int32>(EWowColourSight::Count); })
			.NameOf([](int32 I) { return Str(Sights[FMath::Clamp(I, 0, 3)]); }).Get([]() { return static_cast<int32>(UWowUserSettings::Get().ColourSight); })
			.Set([](int32 I) { Putting(&UWowUserSettings::ColourSight)(static_cast<EWowColourSight>(I)); }), "colours");
		Slider(TEXT("ui.set.colour_strength"), &UWowUserSettings::ColourStrength, 0.f, 1.f, 0.1f, nullptr, "colours");
		Heading(TEXT("ui.set.feel"));
		Switch(TEXT("ui.set.blood"), &UWowUserSettings::bBlood);
		Slider(TEXT("ui.set.shake"), &UWowUserSettings::CameraShake, 0.f, 1.f, 0.1f);
	}

	// ---- The screen ----
	void Sizes()
	{
		AllSizes.Reset();
		TArray<FIntPoint> Found;
		if (UWowUserSettings::Get().GetFullscreenMode() == EWindowMode::Windowed)
		{
			UKismetSystemLibrary::GetConvenientWindowedResolutions(Found);
		}
		else
		{
			UKismetSystemLibrary::GetSupportedFullscreenResolutions(Found);
		}
		// (Smaller ones do not hold the menus.)
		for (const FIntPoint& P : Found)
		{
			if (P.X >= 1024 && P.Y >= 640)
			{
				AllSizes.AddUnique(P);
			}
		}
		AllSizes.AddUnique(UWowUserSettings::Get().GetScreenResolution());
		AllSizes.Sort([](const FIntPoint& A, const FIntPoint& B) { return A.X != B.X ? A.X < B.X : A.Y < B.Y; });
	}

	void Screen(FIntPoint Size, EWindowMode::Type Window)
	{
		UWowUserSettings* S = Mine();
		if (!S || (Size == S->GetScreenResolution() && Window == S->GetFullscreenMode()))
		{
			return;
		}
		const FIntPoint WasSize = S->GetScreenResolution();
		const EWindowMode::Type WasWindow = S->GetFullscreenMode();
		S->SetFullscreenMode(Window);
		S->SetScreenResolution(Size);
		S->ApplyResolutionSettings(false);
		Sizes();
		Shell->Ask(Str(TEXT("ui.screen.keep")), Str(TEXT("ui.screen.body")), Str(TEXT("ui.screen.yes")), Str(TEXT("ui.screen.no")),
			[]() {
				if (UWowUserSettings* K = Mine())
				{
					K->ConfirmVideoMode();
					K->SaveSettings();
				}
			},
			[this, WasSize, WasWindow]() {
				if (UWowUserSettings* K = Mine())
				{
					K->SetFullscreenMode(WasWindow);
					K->SetScreenResolution(WasSize);
					K->ApplyResolutionSettings(false);
					Sizes();
				}
			}, 12.f, false);
	}

	void AskReset()
	{
		const bool bKeys = Tab == ETab::Controls;
		Shell->Ask(Str(bKeys ? TEXT("ui.set.reset_keys") : TEXT("ui.set.reset")), Str(TEXT("ui.set.reset_body")), Str(TEXT("ui.set.reset_yes")), Str(TEXT("ui.stay")), [this, bKeys]() {
			UWowUserSettings* S = Mine();
			UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell->Owner());
			if (!S || !Ui)
			{
				return;
			}
			if (bKeys)
			{
				const UWowUserSettings* D = GetDefault<UWowUserSettings>();
				S->Sensitivity = D->Sensitivity;
				S->AimSensitivity = D->AimSensitivity;
				S->ScopeSensitivity = D->ScopeSensitivity;
				S->StickSensitivity = D->StickSensitivity;
				S->bInvertY = S->bToggleAim = S->bToggleCrouch = S->bToggleLean = S->bToggleSprint = false;
				Ui->ResetKeys();
			}
			else
			{
				// (The window and its size stay as they are: they are what the screen can show.)
				const FIntPoint Size = S->GetScreenResolution();
				const EWindowMode::Type Window = S->GetFullscreenMode();
				const TMap<FString, FString> Kept = S->KeyChanges;
				S->SetToDefaults();
				S->KeyChanges = Kept;
				S->SetScreenResolution(Size);
				S->SetFullscreenMode(Window);
				S->ApplyNonResolutionSettings();
				Ui->ApplyVolumes();
			}
			S->Changed();
			Open(Tab, true);
		});
	}

	// ---- Beside the rows ----
	void Aside(const FWowPen& Pen, double Now) const
	{
		const FName What = Seen.IsValid() ? Seen.Pin()->Preview : NAME_None;
		const FVector2f S = Pen.Size, Mid = S * 0.5f;
		if (What == FName("crosshair"))
		{
			// On a piece of wall in the sun: it must be seen on that too.
			const float H = FMath::Min(S.Y, 300.f);
			const FVector2f At(0.f, (S.Y - H) * 0.5f);
			Pen.Part(PictureOf("art_map_riyadh"), At, {S.X, H}, FBox2f(FVector2f(0.30f, 0.22f), FVector2f(0.30f + 0.4f * S.X / H * 0.56f, 0.62f)), FLinearColor(0.8f, 0.8f, 0.8f), 1);
			const float Open = 16.f + 9.f * (0.5f + 0.5f * FMath::Sin(static_cast<float>(Now) * 2.2f));
			Crosshair(Pen, Mid, Open, 1.f, 3);
		}
		else if (What == FName("brightness"))
		{
			// Eight greys: the darkest should only just be told from the ground.
			const float Each = S.X / 8.f;
			for (int32 I = 0; I < 8; ++I)
			{
				const float V = FMath::Pow(static_cast<float>(I) / 7.f, 2.2f);
				Pen.Box({Each * I, Mid.Y - 60.f}, {Each + 0.5f, 120.f}, FLinearColor(V, V, V), nullptr, 1);
			}
			Pen.Icon("star8", {Each * 0.5f, Mid.Y}, 34.f, FLinearColor(0.012f, 0.012f, 0.012f), 2);
			Pen.Icon("star8", {S.X - Each * 0.5f, Mid.Y}, 34.f, FLinearColor(0.72f, 0.72f, 0.72f), 2);
		}
		else if (What == FName("fov"))
		{
			// The angle seen from above.
			const float Half = FMath::DegreesToRadians(UWowUserSettings::Get().Fov * 0.5f);
			const FVector2f Foot(Mid.X, FMath::Min(S.Y - 20.f, Mid.Y + 110.f));
			const float R = 210.f;
			TArray<FVector2f> Arc;
			for (int32 I = 0; I <= 24; ++I)
			{
				const float A = FMath::Lerp(-Half, Half, I / 24.f);
				Arc.Add(Foot + FVector2f(FMath::Sin(A), -FMath::Cos(A)) * R);
			}
			Pen.Line(Arc, Colour::Brass, 3.f, 2);
			Pen.Line({Arc[0], Foot, Arc.Last()}, Fade(Colour::Sand, 0.8f), 2.f, 2);
			Pen.Icon("arrow_up", Foot, 34.f, Colour::Bright, 3);
		}
		else if (What == FName("colours"))
		{
			// Friend, squad mate and foe as they are drawn now.
			const TPair<const TCHAR*, FLinearColor> Each[] = {{TEXT("match.your_team"), UWowUserSettings::Friend()}, {TEXT("ui.team.you"), UWowUserSettings::Mate()},
				{TEXT("match.enemy_team"), UWowUserSettings::Foe()}};
			for (int32 I = 0; I < 3; ++I)
			{
				const float Y = Mid.Y - 80.f + I * 80.f;
				Pen.Box({0.f, Y - 30.f}, {S.X, 60.f}, Rgb(0x070B0A, 0.6f), Round(6.f), 1);
				Pen.Icon("hud_ally", Pen.Side(44.f, Y), 34.f, Each[I].Value, 2);
				SideNames[I].Set(Str(Each[I].Key));
				Pen.Text(SideNames[I], Pen.Side(84.f, Y), Each[I].Value, {Pen.Lead(), 0.5f}, 2);
			}
		}
	}

	ETab Tab = ETab::Graphics;
	TSharedPtr<SWowColumn> List;
	TWeakPtr<SWowRow> Seen;
	FText Taken;
	TArray<FIntPoint> AllSizes;
	mutable FWowLabel SideNames[3] = {FWowLabel(16.f, true), FWowLabel(16.f, true), FWowLabel(16.f, true)};
};

TSharedRef<SWowPage> WowPages::Settings(SWowShell& Shell)
{
	return SNew(SWowSettings, Shell);
}
