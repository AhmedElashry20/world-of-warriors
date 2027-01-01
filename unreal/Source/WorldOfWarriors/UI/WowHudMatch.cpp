// The match as it is told to the player: the score and the clock, the mode's goals under them, who fell
// to whom, what is called out as the end comes near, what a key would do here, his own death, the score
// table on its key and the match's end.
#include "UI/WowHudGlass.h"

#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "Online/WowStore.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCombat.h"
#include "Rules/WowDrop.h"
#include "Rules/WowStory.h"
#include "Rules/WowWeather.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowUiSubsystem.h"
#include "World/WowLivingNpc.h"
#include "World/WowPlane.h"

void SWowGlass::StepMatch(float Dt)
{
	const AWowGameState* G = Now.Match;
	if (!G)
	{
		return;
	}
	const FWowOffer* Mode = UWowUiSubsystem::ModeOf(G);
	bEach = Mode && Mode->Id == FName("ffa");
	const bool bEnd = G->Phase == EWowMatchPhase::Results && !G->bWorld;
	BoardIn = WowUi::Ease(BoardIn, Now.PC->IsBoardOpen() ? 1.f : 0.f, Dt, 0.14f);
	EndIn = WowUi::Ease(EndIn, bEnd ? 1.f : 0.f, Dt, bEnd ? 0.35f : 0.15f);
	DeadFor = Now.Me && !Now.bAlive ? DeadFor + Dt : 0.f;

	if (Now.At > TableAt || Now.At < TableAt - 1.0)
	{
		TableAt = Now.At + 0.25;
		Table.Reset();
		Standing[0] = Standing[1] = 0;
		for (const APlayerState* Any : G->PlayerArray)
		{
			const AWowPlayerState* PS = Cast<AWowPlayerState>(Any);
			if (!PS || PS->Team < 0)
			{
				continue;
			}
			FPlace P;
			P.Name = WowHud::NameOf(PS->GetPlayerName());
			P.Team = PS->Team;
			P.Kills = PS->Kills;
			P.Deaths = PS->Deaths;
			P.Score = PS->MatchScore;
			P.Id = PS->GetPlayerId();
			P.bMe = P.Id == Now.MyId;
			P.bBot = PS->IsABot() || PS->GetPlayerName().StartsWith(TEXT("BOT "));
			P.Ping = FMath::RoundToInt(PS->GetPingInMilliseconds());
			const FMan* Man = Now.Men.FindByPredicate([&P](const FMan& M) { return M.Id == P.Id; });
			P.bAlive = P.bMe ? Now.bAlive : Man && Man->bAlive;
			if (P.bAlive && P.Team < 2)
			{
				++Standing[P.Team];
			}
			Table.Add(P);
		}
		Table.Sort([](const FPlace& A, const FPlace& B) {
			return Wow::Hud::Above({A.Score, A.Kills, A.Deaths, A.Id}, {B.Score, B.Kills, B.Deaths, B.Id});
		});
		MyDown = BestDown = 0;
		for (const FPlace& P : Table)
		{
			(P.bMe ? MyDown : BestDown) = P.bMe ? P.Kills : FMath::Max(BestDown, P.Kills);
		}
	}

	// What Use would do, and the last message: each kept while it fades.
	const FText& Prompt = Now.PC->PromptText();
	if (!Prompt.IsEmpty() && Prompt.ToString() != PromptWas)
	{
		PromptWas = Prompt.ToString();
		PromptIn = 0.f;
		Say("prompt", 23.f, true).Set(Prompt);
	}
	PromptIn = WowUi::Ease(PromptIn, Prompt.IsEmpty() ? 0.f : 1.f, Dt, 0.12f);
	const FText Toast = Now.PC->ToastText();
	if (!Toast.IsEmpty() && !Toast.IdenticalTo(ToastWas))
	{
		if (!Toast.EqualTo(ToastWas))
		{
			ToastIn = 0.f;
		}
		ToastWas = Toast;
		Say("toast", 23.f).Set(Toast);
	}
	ToastIn = WowUi::Ease(ToastIn, Toast.IsEmpty() ? 0.f : 1.f, Dt, 0.16f);

	if (Now.At > LinesAt || Now.At < LinesAt - 1.0)
	{
		LinesAt = Now.At + 0.25;
		StepLines();
	}
	StepCalls(Dt);
}

// The mission he is on and the air about him, worked out four times a second.
void SWowGlass::StepLines()
{
	using namespace WowUi;
	Lines.Reset();
	const AWowGameState* G = Now.Match;
	const auto Add = [this](FName Icon, const FText& Text, const FLinearColor& C = Colour::Sand) { Lines.Add({Text, Icon, C}); };

	if (G->StoryState >= 0 && G->Phase == EWowMatchPhase::Playing)
	{
		if (G->StoryState == static_cast<int32>(Wow::Story::State::Won))
		{
			Add("ui_check", Str(G->StoryEnd.IsNone() ? FString(TEXT("story.won")) : G->StoryEnd.ToString()), Colour::Leaf);
		}
		else if (G->StoryState == static_cast<int32>(Wow::Story::State::Failed))
		{
			Add("ui_close", Str(G->StoryEnd.IsNone() ? FString(TEXT("story.failed")) : G->StoryEnd.ToString()), Colour::Red);
		}
		else if (!G->StoryObjective.IsNone())
		{
			Add("hud_objective", Str(G->StoryObjective.ToString()), Colour::Bright);
			if (G->StoryHoldLeft > 0.f)
			{
				Add("time_noon", Fill(TEXT("story.seconds_left"), {{TEXT("n"), Number(FMath::CeilToInt(G->StoryHoldLeft))}}));
			}
			// (The test bed's strings, with its printf places.)
			if (G->StoryCount > 0)
			{
				FString Found = Str(TEXT("story.search_count")).ToString();
				for (const int32 N : {G->StoryFound, G->StoryCount})
				{
					const int32 At = Found.Find(TEXT("%d"));
					if (At != INDEX_NONE)
					{
						Found = Found.Left(At) + Number(N).ToString() + Found.Mid(At + 2);
					}
				}
				Add("ui_check", FText::FromString(Found));
			}
			if (G->StoryLimitLeft > 0.f)
			{
				const int32 Left = FMath::CeilToInt(G->StoryLimitLeft);
				const FString Clock = FString::Printf(TEXT("%d:%02d"), Left / 60, Left % 60);
				Add("time_noon", FText::FromString(Str(TEXT("story.time_left")).ToString().Replace(TEXT("%d:%02d"), *Clock)), Left <= 10 ? Colour::Red : Colour::Sand);
			}
			if (G->bStoryUnseen)
			{
				Add("ui_close", Str(TEXT("story.unseen")));
			}
		}
	}
	if (Now.Body && Now.bAlive)
	{
		const UWowVitalsComponent& V = *Now.Body;
		// A mission from a conversation: what to do, how far along, the hours left.
		if (!V.GetLivingKind().IsEmpty())
		{
			const FString& Kind = V.GetLivingKind();
			const FName Want = V.GetLivingTarget();
			// (Only the name the step's kind has: a person's, or a place's.)
			const bool bPerson = Kind == TEXT("talk");
			const bool bPlace = !bPerson && Kind != TEXT("escort") && Kind != TEXT("hunt");
			const FString Key = Kind == TEXT("delivery") ? (V.GetLivingGot() > 0 ? TEXT("living.hud_deliver") : TEXT("living.hud_pick")) : TEXT("living.hud_") + Kind;
			FText Line = Fill(Key, {{TEXT("place"), bPlace && !Want.IsNone() ? Str(TEXT("place.") + Want.ToString()) : FText::GetEmpty()},
				{TEXT("name"), bPerson && !Want.IsNone() ? AWowLivingNpc::NameOf(Want) : FText::GetEmpty()}, {TEXT("got"), Number(V.GetLivingGot())},
				{TEXT("need"), Number(V.GetLivingNeed())}, {TEXT("hours"), Number(FMath::Max(0, FMath::CeilToInt(V.GetLivingDeadline() - V.ClockHours())))}});
			if (V.GetLivingSteps() > 1)
			{
				Line = FText::Format(INVTEXT("{0} ({1}/{2})"), Line, Number(V.GetLivingStep() + 1), Number(V.GetLivingSteps()));
			}
			Add("hud_objective", Line, Colour::Bright);
		}
		// A caravan escorted: how far and its health, or that it waits.
		if (V.GetEscortProgress() >= 0.f)
		{
			Add("hud_ally", V.IsEscortWaiting() ? Str(TEXT("hud.escort_wait"))
				: Fill(TEXT("hud.escort"), {{TEXT("pct"), Number(FMath::FloorToInt(V.GetEscortProgress() * 100.f))}, {TEXT("hp"), Number(FMath::CeilToInt(V.GetEscortHealth()))}}));
		}
		if (!V.GetJobTo().IsNone())
		{
			Add("hud_pickup", Fill(TEXT("hud.job"), {{TEXT("item"), Str(TEXT("place.") + V.GetJobTo().ToString())},
				{TEXT("hours"), Number(FMath::Max(0, FMath::CeilToInt(V.GetJobDeadline() - V.ClockHours())))}}));
		}
		if (V.IsSwimming())
		{
			Add("need_water", Str(TEXT("hud.swimming")), Rgb(0x9CC7E8));
		}
		// The wind, against the way he moves (or faces, standing).
		const Wow::Balance& B = Now.Me->Rules();
		const Wow::Vec2 W = G->WindNow(B);
		const FVector Speed = Now.Me->GetVelocity();
		const FVector Way = Speed.SizeSquared2D() > 900.0 ? Speed : Now.Me->GetActorForwardVector();
		const double Along = Wow::Wind::Along(WowConvert::DirToRules(Way.GetSafeNormal2D()), W) / FMath::Max(0.001, W.Length());
		Add("wind", FText::Format(INVTEXT("{0} {1}  \u00B7  {2}"), Number(FMath::RoundToInt(W.Length() * 3.6)), Str(TEXT("unit.kmh")),
			Str(Along < -0.35 ? TEXT("hud.headwind") : Along > 0.35 ? TEXT("hud.tailwind") : TEXT("hud.crosswind"))), Colour::Dim);
		// The weather when it is not clear; a storm on its way is told first.
		const Wow::Weather::Sky Sky = G->SkyNow(B);
		if (Sky.Dust >= 0.6)
		{
			Add("storm", Str(TEXT("weather.storm")), Colour::Bright);
		}
		else if (Sky.Next == Wow::Weather::Kind::Storm && Sky.Now != Wow::Weather::Kind::Storm && Sky.NextIn <= 300.0)
		{
			Add("storm", Fill(TEXT("weather.storm_coming"), {{TEXT("n"), Number(FMath::Max(1, FMath::CeilToInt(Sky.NextIn / 60.0)))}}), Colour::Bright);
		}
		else if (Sky.Dust >= 0.05)
		{
			Add("storm", Str(TEXT("weather.dusty")), Colour::Dim);
		}
		else if (Sky.Rain >= 0.3)
		{
			Add("time_rain", Str(TEXT("weather.rain")), Colour::Dim);
		}
		else if (Sky.Wet >= 0.3)
		{
			Add("need_water", Str(TEXT("weather.wet")), Colour::Dim);
		}
	}
}

void SWowGlass::StepCalls(float Dt)
{
	const AWowGameState* G = Now.Match;
	const int32 Ours = Now.Team == 1 ? 1 : 0;
	Wow::Calls::Now S;
	S.bPlaying = G->Phase == EWowMatchPhase::Playing && !G->bWorld && G->StoryState < 0 && Now.Team >= 0;
	S.Round = G->Round;
	S.Clock = G->Clock;
	S.Mine = bEach ? MyDown : Ours == 0 ? G->ScoreTeam0 : G->ScoreTeam1;
	S.Theirs = bEach ? BestDown : Ours == 0 ? G->ScoreTeam1 : G->ScoreTeam0;
	S.Limit = G->ScoreLimit;
	for (const FWowFlagState& F : G->Flags)
	{
		S.Flags.push_back(F.Owner < 0 ? -1 : F.Owner == Ours ? 0 : 1);
	}
	if (G->HardpointRadius > 0.f)
	{
		// (The zone's place in its round is not sent: counted here as it moves.)
		if (!G->HardpointCentre.Equals(ZoneWas, 10.0))
		{
			ZoneWas = G->HardpointCentre;
			++ZoneCount;
		}
		S.Zone = FMath::Max(0, ZoneCount);
		S.ZoneLeft = G->HardpointClock;
	}
	S.bBattle = G->ZoneRadius > 0.f || G->ModeKey == FName("mode.op");
	S.Foes = S.bBattle ? Standing[1 - Ours] : -1;
	S.bClosing = G->ZoneState == 1;
	for (const Wow::Calls::Call& C : Caller.Look(S, Dt))
	{
		if (!C.Sound.empty())
		{
			UWowUiSubsystem::Play(FName(UTF8_TO_TCHAR(C.Sound.c_str())), 0.8f);
		}
		if (!C.Key.empty())
		{
			FCall Said;
			Said.Text = WowUi::Fill(UTF8_TO_TCHAR(C.Key.c_str()), {{TEXT("n"), WowUi::Number(C.N)}, {TEXT("l"), FText::AsCultureInvariant(UTF8_TO_TCHAR(C.Letter.c_str()))}});
			Said.Tone = C.Is;
			Waiting.Add(Said);
		}
	}
	// One after another, the next one hurrying the last off.
	CalledFor += Dt;
	const float Stays = Waiting.Num() > 0 ? 1.3f : 2.8f;
	if (CalledFor > Stays && Waiting.Num() > 0)
	{
		Called = Waiting[0];
		Waiting.RemoveAt(0);
		CalledFor = 0.f;
		Say("call", 38.f, true).Set(Called.Text);
	}
}

void SWowGlass::DrawScore(const FWowPen& Pen) const
{
	using namespace WowUi;
	const AWowGameState* G = Now.Match;
	if (G->StoryState >= 0)
	{
		return;  // (a mission has no score)
	}
	const int32 Ours = Now.Team == 1 ? 1 : 0;
	const bool bBattle = G->ZoneRadius > 0.f || G->ModeKey == FName("mode.op");
	const float Mid = Size.X * 0.5f, Y = Safe.Top + 40.f;
	constexpr float ClockW = 124.f, SideW = 138.f, Tall = 48.f, Gap = 4.f;
	Plate(Pen, {Mid - ClockW * 0.5f, Y}, {ClockW, Tall}, 0.72f, 6.f);
	FWowLabel& Time = Say("clock", 31.f, true);
	Time.SetClock(G->Clock);
	const bool bLast = G->Phase == EWowMatchPhase::Playing && G->Clock < 60.f;
	Pen.Text(Time, {Mid, Y + Tall * 0.5f}, bLast ? Colour::Red : Colour::Sand, {0.5f, 0.5f}, 2);
	// Ours at the left, theirs at the right: how near each is to winning runs in from the outside.
	for (int32 I = 0; I < 2; ++I)
	{
		const int32 Team = I == 0 ? Ours : 1 - Ours;
		const float X = I == 0 ? Mid - ClockW * 0.5f - Gap - SideW : Mid + ClockW * 0.5f + Gap;
		const FLinearColor C = I == 0 ? UWowUserSettings::Friend() : UWowUserSettings::Foe();
		const int32 Score = bEach ? (I == 0 ? MyDown : BestDown) : bBattle ? Standing[Team] : Team == 0 ? G->ScoreTeam0 : G->ScoreTeam1;
		Plate(Pen, {X, Y}, {SideW, Tall}, 0.58f, 6.f);
		FWowLabel& L = SayAt(TEXT("score"), I, 33.f, true);
		L.SetNumber(Score);
		Pen.Text(L, {I == 0 ? X + SideW - 18.f : X + 18.f, Y + Tall * 0.5f - 1.f}, C, {I == 0 ? 1.f : 0.f, 0.5f}, 2);
		Pen.Icon(bBattle ? FName("ui_soldier") : I == 0 ? FName("hud_ally") : FName("hud_enemy"), {I == 0 ? X + 26.f : X + SideW - 26.f, Y + Tall * 0.5f}, 28.f, Fade(C, 0.9f), 2);
		if (!bBattle)
		{
			const float Share = FMath::Clamp(static_cast<float>(Score) / FMath::Max(1, G->ScoreLimit), 0.f, 1.f);
			Pen.Box({X, Y + Tall + 3.f}, {SideW, 5.f}, FLinearColor(0.f, 0.f, 0.f, 0.5f), nullptr, 1);
			Pen.Box({I == 0 ? X + SideW * (1.f - Share) : X, Y + Tall + 3.f}, {SideW * Share, 5.f}, C, nullptr, 2);
		}
	}
	const float Under = Y + Tall + 34.f;
	if (G->Phase == EWowMatchPhase::Warmup)
	{
		// (Before the plane there is a man talking to them: the clock over it is enough.)
		if (Now.Me && Now.Me->DropPhase() == Wow::Drop::Phase::Plane)
		{
			return;
		}
		const FWowOffer* Mode = UWowUiSubsystem::ModeOf(G);
		const TCHAR* Goal = Mode && Mode->Id == FName("war") ? TEXT("ui.hud.goal_war") : bEach ? TEXT("ui.hud.goal_ffa") : G->HardpointRadius > 0.f ? TEXT("ui.hud.goal_hp")
			: !G->Flags.IsEmpty() ? TEXT("ui.hud.goal_dom") : bBattle ? TEXT("ui.hud.goal_op") : TEXT("ui.hud.goal_tdm");
		FWowLabel& Starts = Say("starts", 28.f, true);
		Starts.SetKey(TEXT("ui.hud.starts_in"));
		FWowLabel& N = Say("starts_n", 92.f, true);
		N.SetNumber(FMath::Max(0, FMath::CeilToInt(G->Clock)));
		FWowLabel& What = Say("goal", 23.f);
		What.SetKey(Goal);
		const float Top = Size.Y * 0.27f;
		Pen.Haze({Mid, Top + 60.f}, {460.f, 210.f}, 0.74f);
		Pen.Text(Starts, {Mid, Top}, Colour::Sand, {0.5f, 0.5f}, 2);
		Pen.Text(N, {Mid, Top + 62.f}, Colour::Bright, {0.5f, 0.5f}, 2);
		Pen.Text(What, {Mid, Top + 126.f}, Colour::Dim, {0.5f, 0.5f}, 2);
		return;
	}
	if (!G->Flags.IsEmpty())
	{
		const float Step = 54.f;
		int32 I = 0;
		for (const FMark& M : Marks)
		{
			if (!M.Letter.IsEmpty())
			{
				const float X = Mid + (I++ - (G->Flags.Num() - 1) * 0.5f) * Step;
				Diamond(Pen, {X, Under}, 34.f, M, 1.f);
				if (M.Fill > 0.02f && M.Fill < 0.99f)
				{
					// How far it is taken, round it.
					Pen.Ring({X, Under}, 24.f, M.Colour, 3.f, 0.f, 360.f * M.Fill, 2);
				}
			}
		}
		return;
	}
	const TCHAR* Key = nullptr;
	float Seconds = -1.f;
	FLinearColor C = Colour::Sand;
	if (G->HardpointRadius > 0.f)
	{
		const int32 H = G->HardpointHolder;
		Key = H == 2 ? TEXT("ui.hud.zone_fight") : H < 0 ? TEXT("ui.hud.zone_free") : IsOurs(H) ? TEXT("ui.hud.zone_ours") : TEXT("ui.hud.zone_theirs");
		C = H == 2 ? Colour::Bright : H < 0 ? Colour::Sand : SideColour(H);
		Seconds = G->HardpointClock;
	}
	else if (bBattle && G->ZoneState < 2)
	{
		// (It waits until everybody is on the ground.)
		Key = G->bZoneHeld ? TEXT("op.zone_held") : G->ZoneState == 0 ? TEXT("ui.hud.zone_wait") : TEXT("ui.hud.zone_closing");
		C = G->ZoneState == 0 ? Colour::Sand : Rgb(0x9CC7E8);
		Seconds = G->bZoneHeld ? -1.f : G->ZoneClock;
	}
	if (Key)
	{
		FWowLabel& L = Say("goal_now", 21.f, true);
		L.SetKey(Key);
		FWowLabel& T = Say("goal_time", 21.f, true);
		T.SetClock(Seconds);
		const float A = L.Measure(Pen.Geo.Scale).X, B = Seconds >= 0.f ? T.Measure(Pen.Geo.Scale).X + 14.f : 0.f, W = A + B;
		Plate(Pen, {Mid - W * 0.5f - 16.f, Under - 18.f}, {W + 32.f, 36.f}, 0.55f, 6.f);
		Pen.Text(L, {Pen.bRtl ? Mid + W * 0.5f - A : Mid - W * 0.5f, Under}, C, {0.f, 0.5f}, 2);
		if (Seconds >= 0.f)
		{
			Pen.Text(T, {Pen.bRtl ? Mid - W * 0.5f : Mid + W * 0.5f - B + 14.f, Under}, Colour::Bright, {0.f, 0.5f}, 2);
		}
	}
	// Outside the circle: said until he is in.
	if (bBattle && Now.Me && Now.bAlive && !Now.bInAir && FVector::Dist2D(Now.Me->GetActorLocation(), G->ZoneCentre) > G->ZoneRadius)
	{
		FWowLabel& L = Say("outside", 28.f, true);
		L.SetKey(TEXT("ui.hud.out"));
		const float Beat = 0.7f + 0.3f * FMath::Sin(static_cast<float>(Now.At) * 6.f);
		const float W = L.Measure(Pen.Geo.Scale).X;
		Plate(Pen, {Mid - W * 0.5f - 54.f, Under + 34.f}, {W + 80.f, 50.f}, 0.66f);
		Pen.Icon("hud_zone_warning", {Pen.bRtl ? Mid + W * 0.5f + 4.f : Mid - W * 0.5f - 28.f, Under + 59.f}, 34.f, Fade(Colour::Red, Beat), 2);
		Pen.Text(L, {Mid + (Pen.bRtl ? -14.f : 14.f), Under + 59.f}, Fade(Colour::Red, Beat), {0.5f, 0.5f}, 2);
	}
}

void SWowGlass::DrawLines(const FWowPen& Pen) const
{
	using namespace WowUi;
	// Under the small map (236 across), from the screen's edge inwards in either language.
	float Y = Safe.Top + 236.f + 32.f;
	for (int32 I = 0; I < Lines.Num(); ++I)
	{
		const FLine& L = Lines[I];
		FWowLabel& W = SayAt(TEXT("told"), I, 19.f, L.Colour.Equals(Colour::Bright));
		W.Set(L.Text);
		Plate(Pen, {Safe.Left - 4.f, Y - 16.f}, {W.Measure(Pen.Geo.Scale).X + 52.f, 32.f}, 0.6f, 6.f);
		Pen.Icon(L.Icon, {Safe.Left + 14.f, Y}, 24.f, L.Colour, 2);
		Pen.Text(W, {Safe.Left + 36.f, Y}, L.Colour, {0.f, 0.5f}, 2);
		Y += 36.f;
	}
}

void SWowGlass::DrawFallen(const FWowPen& Pen) const
{
	using namespace WowUi;
	const TArray<FWowFallen>& All = Now.Match->Fallen();
	constexpr float Told = 6.5f, Tall = 38.f;
	const float Right = Size.X - Safe.Right;
	float Y = Safe.Top;
	int32 Shown = 0;
	for (int32 I = All.Num() - 1; I >= 0 && Shown < 6; --I)
	{
		const FWowFallen& F = All[I];
		const float For = static_cast<float>(Now.At - F.At);
		if (For > Told || For < 0.f)
		{
			continue;
		}
		const float In = Smooth(For / 0.2f), A = In * Smooth((Told - For) / 0.6f);
		const bool bMine = F.KillerId == Now.MyId && !F.Killer.IsEmpty(), bMe = F.VictimId == Now.MyId;
		FWowLabel& K = SayAt(TEXT("killer"), Shown, 19.f, true);
		FWowLabel& V = SayAt(TEXT("victim"), Shown, 19.f, true);
		K.Set(F.Killer.IsEmpty() ? FText::GetEmpty() : WowHud::NameOf(F.Killer));
		V.Set(WowHud::NameOf(F.Victim));
		const FName Gun = GunPicture(F.With);
		const bool bGun = Gun.ToString().StartsWith(TEXT("gun_"));
		const float Kw = K.Measure(Pen.Geo.Scale).X, Vw = V.Measure(Pen.Geo.Scale).X;
		const float Gw = bGun ? 78.f : 28.f, Hw = F.bHead ? 28.f : 0.f, Gap = 11.f, Edge = 13.f;
		const float W = Edge * 2.f + (Kw > 0.f ? Kw + Gap : 0.f) + Gw + (Hw > 0.f ? Hw + 4.f : 0.f) + Gap + Vw;
		const float X = Right - W + 40.f * (1.f - In);
		Pen.Box({X, Y}, {W, Tall}, Fade(bMe ? Rgb(0x3A1512) : Colour::Ink, 0.66f * A), Round(5.f));
		if (bMine)
		{
			Pen.Box({X, Y}, {W, Tall}, Fade(FLinearColor::White, A), Frame(5.f, 1.5f, Colour::Brass), 1);
		}
		// Who, with what, whom: in the order the language is read.
		float From = Edge;
		const auto Next = [&](float Wide, float Space) {
			const float At = Pen.bRtl ? X + W - From - Wide : X + From;
			From += Wide + Space;
			return At;
		};
		if (Kw > 0.f)
		{
			Pen.Text(K, {Next(Kw, Gap), Y + Tall * 0.5f}, Fade(bMine ? Colour::Bright : SideColour(F.KillerTeam), A), {0.f, 0.5f}, 2);
		}
		Pen.Mirrored(Gun, {Next(Gw, Hw > 0.f ? 4.f : Gap) + Gw * 0.5f, Y + Tall * 0.5f}, Gw, Pen.bRtl && bGun, Fade(Colour::Sand, A), 2);
		if (Hw > 0.f)
		{
			Pen.Icon("hud_headshot", {Next(Hw, Gap) + Hw * 0.5f, Y + Tall * 0.5f}, 28.f, Fade(Colour::Bright, A), 2);
		}
		Pen.Text(V, {Next(Vw, 0.f), Y + Tall * 0.5f}, Fade(bMe ? Colour::Bright : SideColour(F.VictimTeam), A), {0.f, 0.5f}, 2);
		Y += (Tall + 6.f) * A;
		++Shown;
	}
}

void SWowGlass::DrawCall(const FWowPen& Pen) const
{
	using namespace WowUi;
	constexpr float Stays = 2.8f;
	if (CalledFor > Stays || Now.Match->Phase != EWowMatchPhase::Playing)
	{
		return;
	}
	const float In = Smooth(CalledFor / 0.16f), A = In * Smooth((Stays - CalledFor) / 0.45f);
	const FLinearColor C = Called.Tone == Wow::Calls::Tone::Good ? UWowUserSettings::Friend() : Called.Tone == Wow::Calls::Tone::Bad ? UWowUserSettings::Foe()
		: Called.Tone == Wow::Calls::Tone::Big ? Colour::Bright : Colour::Sand;
	const FWowLabel& L = Say("call", 38.f, true);
	const float W = L.Measure(Pen.Geo.Scale).X;
	const FVector2f At(Size.X * 0.5f, Size.Y * 0.245f - 14.f * (1.f - In));
	Pen.Haze(At + FVector2f(0.f, 8.f), {W * 0.5f + 220.f, 100.f}, 0.76f * A);
	Pen.Text(L, At, Fade(C, A), {0.5f, 0.5f}, 2);
	const float Band = FMath::Min(W, 240.f) * In;
	Pen.Box(At + FVector2f(-Band * 0.5f, 34.f), {Band, 9.f}, Fade(Colour::Brass, A), PictureOf("band_najdi"), 2);
}

void SWowGlass::DrawPrompts(const FWowPen& Pen) const
{
	using namespace WowUi;
	const float Mid = Size.X * 0.5f;
	bool bAir = false;
	float Lower = 0.f;  // (falling, he is in the middle of the picture himself: what is said stands under him)
	if (Now.Me && Now.bAlive && Now.bInAir)
	{
		// The drop: when to jump, when the parachute can be opened.
		const Wow::Drop::Phase P = Now.Me->DropPhase();
		Lower = P == Wow::Drop::Phase::Plane ? 0.f : Size.Y * 0.19f;
		const UWowMovementComponent* Move = Cast<UWowMovementComponent>(Now.Me->GetCharacterMovement());
		const bool bChute = P == Wow::Drop::Phase::FreeFall && Move && Move->HeightOverGround() <= Wow::Drop::ChuteEarliest;
		// (The plane: only over the area, the green light on; before that the prompt says what to do.)
		const AWowPlane* Plane = P == Wow::Drop::Phase::Plane ? AWowPlane::In(Now.Me->GetWorld()) : nullptr;
		if (bChute || (Plane && Plane->Seconds() >= 0.0))
		{
			bAir = true;
			FWowLabel& L = Say("drop", 25.f, true);
			L.SetKey(bChute ? TEXT("ui.hud.chute") : TEXT("ui.hud.jump"));
			KeyLine(Pen, KeyFor(Wow::Input::Use), L, {Mid, Size.Y * 0.7f + Lower * 0.8f}, 36.f, 1.f, Colour::Bright);
		}
	}
	// Off a roof: the canopy again.
	const UWowMovementComponent* Legs = Now.Me && Now.bAlive && !Now.bInAir ? Cast<UWowMovementComponent>(Now.Me->GetCharacterMovement()) : nullptr;
	if (Legs && Legs->CanOpenAgain())
	{
		bAir = true;
		FWowLabel& L = Say("drop", 25.f, true);
		L.SetKey(TEXT("ui.hud.chute"));
		KeyLine(Pen, KeyFor(Wow::Input::Jump), L, {Mid, Size.Y * 0.7f}, 36.f, 1.f, Colour::Bright);
	}
	if (!bAir && PromptIn > 0.01f && Now.bAlive)
	{
		KeyLine(Pen, Now.PC->PromptHasKey() ? KeyFor(Wow::Input::Use) : FKey(), Say("prompt", 23.f, true), {Mid, Size.Y * 0.665f + Lower + 8.f * (1.f - PromptIn)}, 34.f, PromptIn);
	}
	if (ToastIn > 0.01f)
	{
		const FWowLabel& L = Say("toast", 23.f);
		const float W = L.Measure(Pen.Geo.Scale).X;
		const FVector2f At(Mid, Size.Y - Safe.Bottom - (bFingers ? 232.f : 132.f) + 10.f * (1.f - ToastIn));
		Plate(Pen, At - FVector2f(W * 0.5f + 48.f, 24.f), {W + 72.f, 48.f}, 0.7f * ToastIn);
		Pen.Box({Pen.bRtl ? At.X + W * 0.5f + 20.f : At.X - W * 0.5f - 48.f, At.Y - 24.f}, {4.f, 48.f}, Fade(Colour::Brass, ToastIn), nullptr, 1);
		Pen.Icon("star8", {Pen.bRtl ? At.X + W * 0.5f + 2.f : At.X - W * 0.5f - 26.f, At.Y}, 19.f, Fade(Colour::Brass, ToastIn), 2);
		Pen.Text(L, {At.X + (Pen.bRtl ? -14.f : 0.f), At.Y}, Fade(Colour::Sand, ToastIn), {0.5f, 0.5f}, 2);
	}
}

void SWowGlass::DrawDeath(const FWowPen& Pen) const
{
	using namespace WowUi;
	if (!Now.Me || Now.bAlive || DeadFor <= 0.f)
	{
		return;
	}
	const float A = Smooth((DeadFor - 0.25f) / 0.4f);
	const float Mid = Size.X * 0.5f, Y = Size.Y * 0.62f;
	Pen.Box({0.f, 0.f}, Size, Fade(FLinearColor::Black, 0.75f * A), PictureOf("vignette"));
	Pen.Haze({Mid, Y + 66.f}, {640.f, 230.f}, 0.8f * A);
	FWowLabel& Down = Say("down", 46.f, true);
	Down.SetKey(TEXT("ui.hud.spectate"));
	Pen.Text(Down, {Mid, Y}, Fade(Colour::Red, A), {0.5f, 0.5f}, 2);
	// By whom, and with what.
	const FWowFallen* Mine = nullptr;
	for (const FWowFallen& F : Now.Match->Fallen())
	{
		Mine = F.VictimId == Now.MyId ? &F : Mine;
	}
	float Next = Y + 48.f;
	if (Mine && !Mine->Killer.IsEmpty() && Now.At - Mine->At < DeadFor + 1.0)
	{
		const FText Gun = WowHud::GunName(Mine->With);
		FWowLabel& By = Say("down_by", 24.f);
		By.Set(Gun.IsEmpty() ? Fill(TEXT("ui.hud.killed_by"), {{TEXT("name"), WowHud::NameOf(Mine->Killer)}})
			: Fill(TEXT("ui.hud.killed_by_with"), {{TEXT("name"), WowHud::NameOf(Mine->Killer)}, {TEXT("gun"), Gun}}));
		Pen.Text(By, {Mid, Next}, Fade(Colour::Sand, A), {0.5f, 0.5f}, 2);
		Pen.Mirrored(GunPicture(Mine->With), {Mid, Next + 46.f}, 150.f, Pen.bRtl, Fade(Colour::Sand, 0.85f * A), 2, true);
		Next += 104.f;
	}
	// When he is back; in a battle he is not, and his side fights on.
	FWowLabel& Back = Say("down_back", 22.f, true);
	if (Now.Match->ZoneRadius > 0.f)
	{
		Back.SetKey(TEXT("ui.hud.out_of_round"));
	}
	else if (const AWowGameMode* Mode = Cast<AWowGameMode>(Now.Match->GetDefaultGameMode()))
	{
		const float Left = FMath::Max(0.f, Mode->RespawnTime - DeadFor);
		Back.Set(Fill(TEXT("ui.hud.next_in"), {{TEXT("n"), WowUi::Number(FMath::CeilToInt(Left))}}));
		const float Share = FMath::Clamp(DeadFor / FMath::Max(0.1f, Mode->RespawnTime), 0.f, 1.f);
		Pen.Box({Mid - 120.f, Next + 22.f}, {240.f, 5.f}, FLinearColor(1.f, 1.f, 1.f, 0.16f * A), Round(2.f), 1);
		Pen.Box({Pen.bRtl ? Mid + 120.f - 240.f * Share : Mid - 120.f, Next + 22.f}, {240.f * Share, 5.f}, Fade(Colour::Brass, A), Round(2.f), 2);
	}
	Pen.Text(Back, {Mid, Next}, Fade(Colour::Bright, A), {0.5f, 0.5f}, 2);
}

float SWowGlass::RowTall() const
{
	int32 Most = (Table.Num() + 1) / 2;
	for (int32 T = 0; T < 2 && !bEach; ++T)
	{
		Most = FMath::Max(Most, Table.FilterByPredicate([T](const FPlace& P) { return P.Team == T; }).Num());
	}
	return FMath::Clamp((Size.Y - Safe.Bottom - 564.f) / FMath::Max(1, Most), 30.f, 46.f);
}

// One side's players, the best first: `At` its corner, `W` its width; `First` tells the two sides' words apart.
// Where every man is a side of his own, all of them (`Team` under 0), the two halves one after the other.
void SWowGlass::DrawTeam(const FWowPen& Pen, int32 Team, FVector2f At, float W, float Alpha, int32 First) const
{
	using namespace WowUi;
	const FLinearColor C = Team < 0 ? Colour::Brass : SideColour(Team);
	const float Row = RowTall();
	const int32 HalfOf = (Table.Num() + 1) / 2;
	// A place `From` in from the side reading starts at; words there keep to that side, numbers to their middle.
	const auto In = [&](float From) { return Pen.bRtl ? At.X + W - From : At.X + From; };
	const auto Middle = [&](float FromEnd) { return Pen.bRtl ? At.X + FromEnd : At.X + W - FromEnd; };
	const float Lead = Pen.Lead();
	Pen.Box(At, {W, 62.f}, Fade(C, 0.24f * Alpha), nullptr, 1);
	Pen.Box(At, {W, 3.f}, Fade(C, Alpha), nullptr, 2);
	FWowLabel& Name = SayAt(TEXT("side"), First, 27.f, true);
	Name.SetKey(Team < 0 ? TEXT("ui.board.all") : IsOurs(Team) ? TEXT("ui.board.ours") : TEXT("ui.board.theirs"));
	Pen.Text(Name, {In(22.f), At.Y + 32.f}, Fade(Colour::Sand, Alpha), {Lead, 0.5f}, 3);
	FWowLabel& Points = SayAt(TEXT("side_points"), First, 38.f, true);
	Points.SetNumber(Team < 0 ? FMath::Max(MyDown, BestDown) : Now.Match->ZoneRadius > 0.f ? Standing[FMath::Clamp(Team, 0, 1)] : Team == 0 ? Now.Match->ScoreTeam0 : Now.Match->ScoreTeam1);
	if (Team >= 0 || First == 0)
	{
		Pen.Text(Points, {In(W - 22.f), At.Y + 31.f}, Fade(C, Alpha), {1.f - Lead, 0.5f}, 3);
	}

	// What each column is (its middle, from the far side).
	struct FColumn
	{
		const TCHAR* Key;
		float FromEnd;
	};
	static const FColumn Columns[] = {{TEXT("ui.board.kills"), 330.f}, {TEXT("ui.board.deaths"), 240.f}, {TEXT("ui.board.score"), 144.f}, {TEXT("ui.board.ping"), 48.f}};
	const float Heads = At.Y + 82.f;
	for (int32 I = 0; I < UE_ARRAY_COUNT(Columns); ++I)
	{
		FWowLabel& L = SayAt(TEXT("column_name"), First * 10 + I, 17.f);
		L.SetKey(Columns[I].Key);
		Pen.Text(L, {Middle(Columns[I].FromEnd), Heads}, Fade(Colour::Dim, Alpha), {0.5f, 0.5f}, 3, false);
	}
	FWowLabel& Who = SayAt(TEXT("column_who"), First, 17.f);
	Who.SetKey(TEXT("ui.board.name"));
	Pen.Text(Who, {In(66.f), Heads}, Fade(Colour::Dim, Alpha), {Lead, 0.5f}, 3, false);

	float Y = At.Y + 102.f;
	int32 Place = 0;
	for (const FPlace& P : Table)
	{
		if (Team >= 0 && P.Team != Team)
		{
			continue;
		}
		const int32 Id = First * 100 + Place++;
		if (Team < 0 && (Place > HalfOf) != (First == 1))
		{
			continue;
		}
		if (P.bMe)
		{
			Pen.Box({At.X, Y}, {W, Row - 3.f}, Fade(Colour::Brass, 0.3f * Alpha), nullptr, 1);
			Pen.Box({Pen.bRtl ? At.X + W - 4.f : At.X, Y}, {4.f, Row - 3.f}, Fade(Colour::Bright, Alpha), nullptr, 2);
		}
		else if (Place % 2 == 1)
		{
			Pen.Box({At.X, Y}, {W, Row - 3.f}, FLinearColor(1.f, 1.f, 1.f, 0.035f * Alpha), nullptr, 1);
		}
		const float My = Y + (Row - 3.f) * 0.5f;
		const float Seen = Alpha * (P.bAlive || Now.Match->Phase == EWowMatchPhase::Results ? 1.f : 0.5f);
		const FLinearColor Ink = Fade(P.bMe ? Colour::Bright : Colour::Sand, Seen);
		const auto Put = [&](const TCHAR* What, int64 N, float FromEnd, bool bBold) {
			FWowLabel& L = SayAt(What, Id, 21.f, bBold);
			L.SetNumber(N);
			Pen.Text(L, {Middle(FromEnd), My}, Ink, {0.5f, 0.5f}, 3, false);
		};
		FWowLabel& Nth = SayAt(TEXT("row_place"), Id, 19.f, true);
		Nth.SetNumber(Place);
		Pen.Text(Nth, {In(32.f), My}, Fade(Colour::Dim, Seen), {0.5f, 0.5f}, 3, false);
		FWowLabel& N = SayAt(TEXT("row_name"), Id, 21.f, true);
		N.Set(P.Name);
		Pen.Text(N, {In(66.f), My}, Ink, {Lead, 0.5f}, 3, false);
		if (!P.bAlive && Now.Match->Phase != EWowMatchPhase::Results)
		{
			Pen.Icon("skull", {In(66.f + N.Measure(Pen.Geo.Scale).X + 24.f), My}, 20.f, Fade(Colour::Red, 0.9f * Alpha), 3);
		}
		Put(TEXT("row_kills"), P.Kills, Columns[0].FromEnd, false);
		Put(TEXT("row_deaths"), P.Deaths, Columns[1].FromEnd, false);
		Put(TEXT("row_score"), P.Score, Columns[2].FromEnd, true);
		if (P.bBot)
		{
			Pen.Box({Middle(Columns[3].FromEnd) - 7.f, My - 1.f}, {14.f, 2.f}, Fade(Colour::Faint, Seen), nullptr, 3);
		}
		else
		{
			Put(TEXT("row_ping"), P.Ping, Columns[3].FromEnd, false);
		}
		Y += Row;
	}
}

void SWowGlass::DrawBoard(const FWowPen& Pen) const
{
	using namespace WowUi;
	const int32 Ours = Now.Team == 1 ? 1 : 0;
	int32 Most = 0;
	for (int32 T = 0; T < 2 && !bEach; ++T)
	{
		Most = FMath::Max(Most, Table.FilterByPredicate([T](const FPlace& P) { return P.Team == T; }).Num());
	}
	Most = bEach ? (Table.Num() + 1) / 2 : Most;
	const float W = FMath::Min(1480.f, Size.X - 120.f), Half = (W - 24.f) * 0.5f, Tall = 176.f + 26.f + Most * RowTall();
	const FVector2f At(Size.X * 0.5f - W * 0.5f, FMath::Max(150.f, Size.Y * 0.5f - Tall * 0.5f));
	Pen.Box(At - FVector2f(28.f, 24.f), {W + 56.f, Tall + 48.f}, Fade(Colour::Ink, 0.88f), Round(10.f));
	Pen.Box(At - FVector2f(28.f, 24.f), {W + 56.f, Tall + 48.f}, Fade(FLinearColor::White, 0.5f), Frame(10.f, 1.5f, Colour::Brass), 1);
	// The mode and the place, over both sides.
	const AWowGameState* G = Now.Match;
	const FWowOffer* Known = UWowUiSubsystem::ModeOf(G);
	const TCHAR* Mode = Known ? *Known->NameKey : G->HardpointRadius > 0.f ? TEXT("ui.mode.hp") : !G->Flags.IsEmpty() ? TEXT("ui.mode.dom") : G->ZoneRadius > 0.f ? TEXT("ui.mode.op") : TEXT("ui.mode.tdm");
	FWowLabel& Title = Say("board_title", 32.f, true);
	Title.SetKey(Mode);
	const float Lead = Pen.Lead();
	Pen.Text(Title, {Pen.bRtl ? At.X + W : At.X, At.Y + 22.f}, Colour::Sand, {Lead, 0.5f}, 3);
	FWowLabel& Where = Say("board_where", 22.f);
	const FString Key = TEXT("ui.map.") + MapName.ToString().ToLower();
	Where.Set(HasStr(Key) ? Str(Key) : FText::GetEmpty());
	Pen.Text(Where, {Pen.bRtl ? At.X : At.X + W, At.Y + 22.f}, Colour::Dim, {1.f - Lead, 0.5f}, 3);
	const float Top = At.Y + 62.f;
	const float FirstX = Pen.bRtl ? At.X + Half + 24.f : At.X, OtherX = Pen.bRtl ? At.X : At.X + Half + 24.f;
	DrawTeam(Pen, bEach ? -1 : Ours, {FirstX, Top}, Half, 1.f, 0);
	DrawTeam(Pen, bEach ? -1 : 1 - Ours, {OtherX, Top}, Half, 1.f, 1);
}

void SWowGlass::DrawResults(const FWowPen& Pen) const
{
	using namespace WowUi;
	const AWowGameState* G = Now.Match;
	const int32 Ours = Now.Team == 1 ? 1 : 0;
	const bool bWon = G->Winner == (bEach ? Now.Team : Ours), bDraw = G->Winner < 0;
	const FLinearColor C = bDraw ? Colour::Sand : bWon ? Colour::Bright : Colour::Red;
	const float Mid = Size.X * 0.5f;
	Pen.Box({0.f, 0.f}, Size, Fade(Colour::Ink, 0.9f));
	Pen.Box({0.f, 0.f}, Size, Fade(Colour::Brass, 0.05f), PictureOf("pattern_star"), 1);
	Pen.Box({Mid - 900.f, -170.f}, {1800.f, 560.f}, Fade(C, 0.16f), PictureOf("glow"), 1);

	FWowLabel& Word = Say("end_word", 104.f, true);
	Word.SetKey(bDraw ? TEXT("ui.end.draw") : bWon ? TEXT("ui.end.win") : TEXT("ui.end.loss"));
	const float Rise = 24.f * (1.f - Smooth(EndIn));
	Pen.Text(Word, {Mid, 118.f + Rise}, C, {0.5f, 0.5f}, 3);
	Pen.Box({Mid - 150.f, 190.f}, {300.f, 12.f}, Colour::Brass, PictureOf("band_najdi"), 3);

	// Where he came, and the best of them all.
	const int32 MyPlace = Table.IndexOfByPredicate([](const FPlace& P) { return P.bMe; });
	if (MyPlace != INDEX_NONE)
	{
		FWowLabel& L = Say("end_me", 25.f);
		L.Set(Fill(TEXT("ui.end.you"), {{TEXT("n"), WowUi::Number(MyPlace + 1)}, {TEXT("of"), WowUi::Number(Table.Num())}}));
		Pen.Text(L, {Mid, 232.f}, Colour::Sand, {0.5f, 0.5f}, 3);
	}
	const float W = FMath::Min(1480.f, Size.X - 120.f), Half = (W - 24.f) * 0.5f, X = Mid - W * 0.5f, Top = 286.f;
	DrawTeam(Pen, bEach ? -1 : Ours, {Pen.bRtl ? X + Half + 24.f : X, Top}, Half, 1.f, 0);
	DrawTeam(Pen, bEach ? -1 : 1 - Ours, {Pen.bRtl ? X : X + Half + 24.f, Top}, Half, 1.f, 1);

	const float Foot = Size.Y - Safe.Bottom - 60.f;
	if (Table.Num() > 0 && Table[0].Score > 0)
	{
		FWowLabel& Best = Say("end_best", 20.f);
		Best.SetKey(TEXT("ui.end.best"));
		FWowLabel& Name = Say("end_best_name", 30.f, true);
		Name.Set(Table[0].Name);
		Pen.Icon("star8", {Mid, Foot - 84.f}, 34.f, Colour::Brass, 3);
		Pen.Text(Best, {Mid, Foot - 50.f}, Colour::Dim, {0.5f, 0.5f}, 3);
		Pen.Text(Name, {Mid, Foot - 18.f}, Colour::Bright, {0.5f, 0.5f}, 3);
	}
	// What the match gave him: experience, stars, a level reached.
	if (const UWowStore* Store = UWowStore::Of(G); Store && Store->LastGain().Pay.bPaid)
	{
		const UWowStore::FGain& Got = Store->LastGain();
		int32 More = Got.Pay.Stars;
		for (const Wow::Store::LevelPay& L : Got.Levels)
		{
			More += L.Stars;
		}
		FWowLabel& Won = Say("end_stars", 24.f, true);
		Won.Set(Fill(TEXT("shop.match_stars"), {{TEXT("n"), WowUi::Number(More)}}));
		const float Aside = Mid + (Pen.bRtl ? -1.f : 1.f) * 330.f;
		Pen.Icon("star8", {Aside, Foot - 62.f}, 34.f, Colour::Bright, 3);
		Pen.Text(Won, {Aside, Foot - 30.f}, FLinearColor::White, {0.5f, 0.5f}, 3);
		FWowLabel& Rank = Say("end_level", 18.f);
		Rank.Set(Fill(Got.Levels.empty() ? TEXT("level.short") : TEXT("level.up"), {{TEXT("n"), WowUi::Number(Store->Level())}}));
		Pen.Text(Rank, {Aside, Foot - 2.f}, Got.Levels.empty() ? Colour::Dim : Colour::Bright, {0.5f, 0.5f}, 3);
	}
	FWowLabel& Next = Say("end_next", 21.f);
	Next.Set(Fill(TEXT("ui.end.next"), {{TEXT("n"), WowUi::Number(FMath::Max(0, FMath::CeilToInt(G->Clock)))}}));
	Pen.Text(Next, {Mid, Foot + 28.f}, Colour::Sand, {0.5f, 0.5f}, 3);
}
