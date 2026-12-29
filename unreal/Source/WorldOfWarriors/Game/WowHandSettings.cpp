#include "Game/WowHandSettings.h"

Wow::AimHelp::Numbers UWowAimHelpSettings::Numbers() const
{
	Wow::AimHelp::Numbers N;
	N.BodyHalf = BodyHalf;
	N.MinDegrees = MinDegrees;
	N.MaxDegrees = MaxDegrees;
	N.Slow = Slow;
	N.Snap = Snap;
	N.SnapDegrees = SnapDegrees;
	N.Follow = Follow;
	N.FollowMost = FollowMost;
	N.Reach = Reach;
	N.Clean();
	return N;
}

UWowHandSettings& UWowHandSettings::Get()
{
	return *GetMutableDefault<UWowHandSettings>();
}

Wow::Touch::Options UWowHandSettings::Touch() const
{
	Wow::Touch::Options O;
	O.Size = ButtonSize;
	O.Opacity = ButtonOpacity;
	O.Look = TouchLook;
	O.Aim = TouchAim;
	O.Scope = TouchScope;
	O.Firing = TouchFiring;
	O.Swiftness = TouchSwift;
	O.Fire = static_cast<Wow::Touch::FireBy>(FMath::Clamp(TouchFire, 0, 2));
	O.Gyro = static_cast<Wow::Touch::GyroWhen>(FMath::Clamp(Gyro, 0, 2));
	O.GyroSpeed = GyroSpeed;
	O.bLeftFire = bLeftFire;
	O.bMore = bMoreButtons;
	O.bLeftHanded = bLeftHanded;
	O.bHoldAim = bHoldAim;
	O.Places = Wow::Touch::Layout::Load(TCHAR_TO_UTF8(*Places));
	O.Clean();
	return O;
}

Wow::Pads::Options UWowHandSettings::Pad() const
{
	Wow::Pads::Options O;
	O.Move.Inner = MoveInner;
	O.Look.Inner = LookInner;
	O.Move.Outer = O.Look.Outer = StickOuter;
	O.Look.Shape = static_cast<Wow::Pads::Curve>(FMath::Clamp(LookCurve, 0, static_cast<int32>(Wow::Pads::Curve::Count) - 1));
	O.Turn.Yaw = PadYaw;
	O.Turn.Pitch = PadPitch;
	O.Turn.Aim = PadAim;
	O.Turn.Scope = PadScope;
	O.Turn.Rush = PadRush;
	O.Turn.bInvert = bPadInvert;
	O.TriggerAt = TriggerAt;
	O.Layout = PadLayout;
	O.bSticksSwapped = bSticksSwapped;
	O.bToggleAim = bPadToggleAim;
	O.bToggleCrouch = bPadToggleCrouch;
	O.bToggleSprint = bPadToggleSprint;
	O.bToggleLean = bPadToggleLean;
	O.bAutoSprint = bAutoSprint;
	for (const FString& One : PadSwaps)
	{
		FString Logical, Pressed;
		if (One.Split(TEXT("="), &Logical, &Pressed))
		{
			const Wow::Pads::Key L = Wow::Pads::ByEngineName(TCHAR_TO_UTF8(*Logical)), P = Wow::Pads::ByEngineName(TCHAR_TO_UTF8(*Pressed));
			if (L != Wow::Pads::Key::None && P != Wow::Pads::Key::None)
			{
				O.Swapped[static_cast<size_t>(L)] = static_cast<int>(P);
			}
		}
	}
	O.Clean();
	return O;
}

void UWowHandSettings::TakeLayout(const Wow::Touch::Layout& L)
{
	Places = UTF8_TO_TCHAR(L.Save().c_str());
	Changed();
}

void UWowHandSettings::TakePreset(int32 Which)
{
	Wow::Touch::Options O = Touch();
	Wow::Touch::Preset(O, Which);
	TouchLook = static_cast<float>(O.Look);
	TouchAim = static_cast<float>(O.Aim);
	TouchFiring = static_cast<float>(O.Firing);
	TouchSwift = static_cast<float>(O.Swiftness);
	Changed();
}

int32 UWowHandSettings::PresetNow() const
{
	return Wow::Touch::PresetOf(Touch());
}

void UWowHandSettings::SwapPadKeys(Wow::Pads::Key Logical, Wow::Pads::Key Pressed)
{
	Wow::Pads::Options O = Pad();
	O.Swap(Logical, Pressed);
	PadSwaps.Reset();
	for (int32 I = 0; I < Wow::Pads::Keys; ++I)
	{
		const int32 P = O.Swapped[static_cast<size_t>(I)];
		if (P != I)
		{
			PadSwaps.Add(FString::Printf(TEXT("%s=%s"), UTF8_TO_TCHAR(Wow::Pads::EngineName(static_cast<Wow::Pads::Key>(I))),
				UTF8_TO_TCHAR(Wow::Pads::EngineName(static_cast<Wow::Pads::Key>(P)))));
		}
	}
	Changed();
}

void UWowHandSettings::ResetPadKeys()
{
	PadSwaps.Reset();
	Changed();
}

void UWowHandSettings::Changed(bool bSave)
{
	if (bSave)
	{
		SaveConfig();
	}
	OnChanged.Broadcast();
}
