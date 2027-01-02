#include "UI/WowHudGlass.h"

#include "Camera/PlayerCameraManager.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "Player/WowCharacter.h"
#include "Player/WowHands.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCompass.h"
#include "Rules/WowDrop.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowUiSubsystem.h"

FText WowHud::NameOf(const FString& PlayerName)
{
	constexpr int32 Signs = 24;  // (ui.bot.0 .. 23)
	if (PlayerName.StartsWith(TEXT("BOT ")))
	{
		const int32 N = FMath::Max(1, FCString::Atoi(*PlayerName.RightChop(4))) - 1;
		const FText Name = WowUi::Str(FString::Printf(TEXT("ui.bot.%d"), N % Signs));
		return N < Signs ? Name : FText::Format(INVTEXT("{0} {1}"), Name, WowUi::Number(N / Signs + 1));
	}
	return PlayerName == TEXT("WARRIOR") ? WowUi::Str(TEXT("ui.soldier.unnamed")) : FText::AsCultureInvariant(PlayerName);
}

FText WowHud::GunName(FName Row)
{
	const FString Key = TEXT("weapon.") + Row.ToString();
	return WowUi::HasStr(Key) ? WowUi::Str(Key) : FText::GetEmpty();
}

void SWowGlass::Construct(const FArguments& Args)
{
	Now.PC = nullptr;
	Of = Args._Owner;
	SetCanTick(true);
	ForceVolatile(true);
	SetVisibility(EVisibility::HitTestInvisible);
}

FWowLabel& SWowGlass::Say(FName Place, float Px, bool bBold) const
{
	TUniquePtr<FWord>& W = Words.FindOrAdd(Place);
	if (!W)
	{
		W = MakeUnique<FWord>();
		W->Label = FWowLabel(Px * 0.75f, bBold);
	}
	W->Label.SetSize(Px * 0.75f);
	return W->Label;
}

FWowLabel& SWowGlass::SayAt(const TCHAR* Place, int32 I, float Px, bool bBold) const
{
	return Say(FName(Place, I + 1), Px, bBold);
}

FLinearColor SWowGlass::SideColour(int32 Team) const
{
	return Team < 0 || (Team > 1 && !bEach) ? WowUi::Colour::Sand : IsOurs(Team) ? UWowUserSettings::Friend() : UWowUserSettings::Foe();
}

FKey SWowGlass::KeyFor(FName Action) const
{
	if (bFingers)
	{
		return EKeys::Invalid;  // (no keys there: the buttons on the glass say what they do)
	}
	const UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Now.PC);
	const bool bPad = UWowUiSubsystem::UsingPad();
	FKey K = Ui ? Ui->KeyFor(Action, bPad) : EKeys::Invalid;
	if (Ui && bPad && !K.IsValid())
	{
		K = Ui->KeyFor(Action, false);  // (some things only the keyboard does)
	}
	return K;
}

FKey SWowGlass::KeyFor(uint32 Button) const
{
	return KeyFor(FName(*FString::Printf(TEXT("Button%u"), Button)));
}

void SWowGlass::Plate(const FWowPen& Pen, FVector2f At, FVector2f Extent, float Dark, float Radius)
{
	Pen.Box(At, Extent, WowUi::Fade(WowUi::Colour::Ink, Dark), WowUi::Round(Radius));
}

float SWowGlass::KeyLine(const FWowPen& Pen, const FKey& Key, const FWowLabel& Does, FVector2f Middle, float Height, float Alpha, const FLinearColor& C) const
{
	const float Gap = 14.f, Side = 16.f;
	const float K = Key.IsValid() ? WowKey::Width(Key, Height, Pen.Geo.Scale) : 0.f;
	const float T = Does.Measure(Pen.Geo.Scale).X;
	const float W = K + (K > 0.f ? Gap : 0.f) + T;
	Plate(Pen, Middle - FVector2f(W * 0.5f + Side, Height * 0.5f + 9.f), {W + Side * 2.f, Height + 18.f}, 0.62f * Alpha);
	// The key where the reading starts.
	const float Left = Middle.X - W * 0.5f;
	if (K > 0.f)
	{
		WowKey::Paint(Pen, Key, {Pen.bRtl ? Left + W - K : Left, Middle.Y - Height * 0.5f}, Height, Alpha, 2);
	}
	Pen.Text(Does, {Pen.bRtl ? Left : Left + W - T, Middle.Y}, WowUi::Fade(C, Alpha), {0.f, 0.5f}, 2);
	return W + Side * 2.f;
}

void SWowGlass::Gather()
{
	Now = FLook();
	AWowPlayerController* PC = Of.Get();
	const UWorld* World = PC ? PC->GetWorld() : nullptr;
	if (!World)
	{
		return;
	}
	Now.PC = PC;
	Now.At = World->GetTimeSeconds();
	Now.Match = World->GetGameState<AWowGameState>();
	Now.Me = PC->GetPawn<AWowCharacter>();
	if (const AWowPlayerState* Mine = PC->GetPlayerState<AWowPlayerState>())
	{
		Now.Team = Mine->Team;
		Now.MyId = Mine->GetPlayerId();
	}
	if (Now.Me)
	{
		Now.Body = Now.Me->GetVitals();
		Now.Gun = Now.Me->GetWeapon();
		Now.Data = Now.Gun ? Now.Gun->HeldData() : nullptr;
		Now.bAlive = Now.Me->IsAlive();
		Now.bInAir = Wow::Drop::InAir(Now.Me->DropPhase());
		Now.Ads = Now.Gun ? Now.Gun->AdsAmount() : 0.f;
		Now.bScoped = Now.bAlive && Now.Gun && Now.Gun->IsScoped();
	}
	if (PC->PlayerCameraManager)
	{
		Now.Eye = PC->PlayerCameraManager->GetCameraLocation();
		Now.View = PC->PlayerCameraManager->GetCameraRotation();
		Now.Fov = PC->PlayerCameraManager->GetFOVAngle();
	}
	Now.Heading = Wow::Compass::HeadingOf(WowConvert::DirToRules(PC->GetControlRotation().Vector()));
	const bool bWorld = Now.Match && Now.Match->bWorld;  // Life mode: no sides
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const AWowCharacter* C = *It;
		if (C == Now.Me || C->IsHidden())
		{
			continue;
		}
		const AWowPlayerState* PS = C->GetPlayerState<AWowPlayerState>();
		FMan M;
		M.Body = C;
		M.At = C->GetActorLocation() - FVector(0.0, 0.0, C->GetDefaultHalfHeight());
		M.Yaw = C->GetActorRotation().Yaw;
		M.bAlive = C->IsAlive();
		M.bOurs = !bWorld && PS && IsOurs(PS->Team);
		M.Id = PS ? PS->GetPlayerId() : 0;
		Now.Men.Add(M);
	}
}

bool SWowGlass::OnGlass(const FVector& World, FVector2f& Out) const
{
	const FVector D = World - Now.Eye;
	const FRotationMatrix Axes(Now.View);
	const double Ahead = FVector::DotProduct(D, Axes.GetUnitAxis(EAxis::X));
	const double Right = FVector::DotProduct(D, Axes.GetUnitAxis(EAxis::Y));
	const double Up = FVector::DotProduct(D, Axes.GetUnitAxis(EAxis::Z));
	const double Away = FMath::Max(FMath::Abs(Ahead), 1.0) * FMath::Tan(FMath::DegreesToRadians(Now.Fov * 0.5));
	Out = FVector2f(Size.X * 0.5f * (1.f + static_cast<float>(Right / Away)), Size.Y * 0.5f - Size.X * 0.5f * static_cast<float>(Up / Away));
	return Ahead > 1.0;
}

void SWowGlass::Tick(const FGeometry& Geo, const double InNow, const float Dt)
{
	SLeafWidget::Tick(Geo, InNow, Dt);
	Scale = FMath::Clamp(UWowUserSettings::Get().HudScale, 0.6f, 1.6f);
	Size = FVector2f(Geo.GetLocalSize()) / Scale;
	FMargin Notch;
	FSlateApplication::Get().GetSafeZoneSize(Notch, FVector2D(Geo.GetAbsoluteSize()));
	const float ToUnits = 1.f / FMath::Max(0.01f, Geo.Scale * Scale);
	constexpr float Edge = 40.f;
	Safe = FMargin(FMath::Max(Edge, Notch.Left * ToUnits + 12.f), FMath::Max(Edge * 0.9f, Notch.Top * ToUnits + 12.f), FMath::Max(Edge, Notch.Right * ToUnits + 12.f),
		FMath::Max(Edge, Notch.Bottom * ToUnits + 12.f));
	Gather();
	if (!Now.PC)
	{
		return;
	}
	const UWowHands* Hands = UWowHands::Of(Now.PC);
	bFingers = Hands && Hands->OnGlass();
	bLeftHanded = bFingers && Hands->Glass().Set.bLeftHanded;
	FadeIn = FMath::Min(1.f, FadeIn + Dt * 2.f);
	StepSights(Dt);
	StepBody(Dt);
	StepMap(Dt);
	StepMatch(Dt);
}

int32 SWowGlass::OnPaint(const FPaintArgs&, const FGeometry& Geo, const FSlateRect&, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle&, bool) const
{
	if (!Now.PC || !IsValid(Now.PC) || Now.PC->IsPauseOpen() || !Now.Match)
	{
		return Layer;
	}
	const FGeometry Mine = Geo.MakeChild(FVector2f(Size), FSlateLayoutTransform(Scale));
	const bool bEnd = Now.Match->Phase == EWowMatchPhase::Results && !Now.Match->bWorld;
	const float Clear = FadeIn * (1.f - 0.9f * MapIn) * (1.f - EndIn);
	{
		FWowPen Pen(Mine, Out, Layer, FadeIn);
		DrawHurts(Pen);
	}
	if (Clear > 0.01f && !bEnd)
	{
		FWowPen Pen(Mine, Out, Layer + 1, Clear);
		if (!Now.PC->IsSheetOpen())
		{
			DrawMarks(Pen);
			DrawSights(Pen);
			DrawScope(Pen);
		}
		DrawHits(Pen);
		DrawGrenades(Pen);
		DrawNotice(Pen);
		FWowPen Quiet(Mine, Out, Layer + 4, Clear * (1.f - 0.75f * BoardIn));
		DrawBody(Quiet);
		DrawGun(Quiet);
		DrawSmallMap(Quiet);
		DrawLines(Quiet);
		DrawFallen(Quiet);
		DrawPrompts(Quiet);
		DrawDeath(Quiet);
		DrawCall(Quiet);
	}
	if (!bEnd)
	{
		// (The whole map has the screen to itself: its name stands where these do.)
		FWowPen Pen(Mine, Out, Layer + 8, FadeIn * (1.f - EndIn) * (1.f - MapIn));
		if (!Now.Match->bWorld)
		{
			DrawScore(Pen);
		}
		DrawCompass(Pen);
	}
	if (MapIn > 0.01f)
	{
		FWowPen Pen(Mine, Out, Layer + 12, MapIn * FadeIn);
		DrawWholeMap(Pen);
	}
	if (BoardIn > 0.01f && EndIn < 0.01f)
	{
		FWowPen Pen(Mine, Out, Layer + 18, BoardIn);
		DrawBoard(Pen);
	}
	if (EndIn > 0.01f)
	{
		FWowPen Pen(Mine, Out, Layer + 18, EndIn);
		DrawResults(Pen);
	}
	return Layer + 26;
}
