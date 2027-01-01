// The foot of the screen. Left: how he stands, his health, armour and breath, his wounds, and in Life
// mode's world his hunger, thirst and weariness. Right: the weapon in his hands and what is in it, and
// what else he carries, each with the key that uses it.
#include "UI/WowHudGlass.h"

#include "Combat/WowWeaponComponent.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCombat.h"
#include "Survival/WowVitalsComponent.h"

void SWowGlass::StepBody(float Dt)
{
	if (Now.Body)
	{
		const float Health = FMath::Max(0.f, Now.Body->GetHealth());
		LostHealth.Step(Health, Dt);
		ShownHealth = WowUi::Ease(ShownHealth, Health, Dt, 0.1f);
		ShownVest = WowUi::Ease(ShownVest, Now.Body->GetVest(), Dt, 0.15f);
		const float Breath = Now.Body->GetMaxStamina() > 0.f ? FMath::Clamp(Now.Body->GetStamina() / Now.Body->GetMaxStamina(), 0.f, 1.f) : 1.f;
		ShownStamina = WowUi::Ease(ShownStamina, Breath, Dt, 0.1f);
		// Whole: out of sight.
		StaminaSeen = WowUi::Ease(StaminaSeen, Breath < 0.985f ? 1.f : 0.f, Dt, Breath < 0.985f ? 0.1f : 0.5f);
	}
	if (Now.Gun)
	{
		const FWowWeaponState& St = Now.Gun->GetState();
		const Wow::Loadout* L = Now.Gun->GetLoadout();
		const FName Held = L ? FName(UTF8_TO_TCHAR(L->Current().Data.Id.c_str())) : St.WeaponId;
		if (Held != WasGun)
		{
			WasGun = Held;
			GunIn = 0.f;
			WasAmmo = -1;
		}
		GunIn = FMath::Min(1.f, GunIn + Dt * 5.f);
		const int32 Ammo = L ? L->Current().Ammo : St.Ammo;
		AmmoLit = Ammo > WasAmmo && WasAmmo >= 0 ? 1.f : FMath::Max(0.f, AmmoLit - Dt * 2.2f);
		WasAmmo = Ammo;
	}
}

void SWowGlass::DrawBody(const FWowPen& Pen) const
{
	if (!Now.Body || !Now.Me || !Now.bAlive)
	{
		return;
	}
	using namespace WowUi;
	const float Foot = Size.Y - Safe.Bottom, X = bLeftHanded ? Size.X - Safe.Right - 380.f : Safe.Left;
	const float Max = FMath::Max(1.f, Now.Body->GetMaxHealth());
	const float Health = FMath::Max(0.f, Now.Body->GetHealth());
	// (Down, it is his blood that runs out: red, however much there is.)
	const Wow::Hud::Level Level = Now.Me->IsKnocked() ? Wow::Hud::Level::Low : Wow::Hud::HealthLevel(Health / Max);
	const float Beat = 0.7f + 0.3f * FMath::Sin(static_cast<float>(Now.At) * 6.f);
	const FLinearColor Life = Level == Wow::Hud::Level::Low ? FMath::Lerp(Colour::Red, FLinearColor::White, 0.25f * Beat) : Level == Wow::Hud::Level::Half ? Colour::Bright : Rgb(0xF4EFE4);

	// A soft dark behind it all, so the numbers hold on sand and on sky.
	Pen.Haze({X + 170.f, Foot - 34.f}, {400.f, 150.f}, 0.72f);

	// How he stands.
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(Now.Me->GetCharacterMovement());
	const int32 Stance = Now.Me->Stance();
	const bool bRuns = Move && Move->bWantsToSprint && Move->CanSprintNow() && Now.Me->GetVelocity().Size2D() > 200.0;
	const FName How = Now.bInAir ? FName("parachute") : Stance == Wow::Movement::Prone ? FName("btn_prone") : Stance == Wow::Movement::Crouch ? FName("btn_crouch") : bRuns ? FName("btn_sprint") : FName("stand");
	const FVector2f Post(X + 36.f, Foot - 36.f);
	Pen.Box({X, Foot - 72.f}, {72.f, 72.f}, Fade(Colour::Ink, 0.6f), Round(10.f));
	Pen.Box({X, Foot - 72.f}, {72.f, 72.f}, Fade(FLinearColor::White, 0.55f), Frame(10.f, 1.5f, Colour::Brass), 1);
	Pen.Icon(How, Post, Stance == Wow::Movement::Prone && !Now.bInAir ? 60.f : 50.f, Colour::Sand, 2);

	// Health: the number, the bar, and what was just lost running down behind it.
	const float Bx = X + 88.f, W = 292.f, Hy = Foot - 24.f;
	constexpr float Tall = 15.f;
	Pen.Icon("hud_health", {Bx + 13.f, Hy - 27.f}, 38.f, Life, 2, true);
	FWowLabel& Number = Say("health", 35.f, true);
	Number.SetNumber(FMath::CeilToInt(Health));
	Pen.Text(Number, {Bx + 32.f, Hy - 26.f}, Life, {0.f, 0.5f}, 2);
	Pen.Box({Bx - 1.5f, Hy - 1.5f}, {W + 3.f, Tall + 3.f}, FLinearColor(0.f, 0.f, 0.f, 0.62f), Round(4.f), 1);
	const float Lost = FMath::Clamp(static_cast<float>(LostHealth.Shown) / Max, 0.f, 1.f), Has = FMath::Clamp(ShownHealth / Max, 0.f, 1.f);
	if (Lost > Has + 0.002f)
	{
		Pen.Box({Bx, Hy}, {W * Lost, Tall}, Fade(Colour::Red, 0.85f), Round(3.f), 1);
	}
	Pen.Box({Bx, Hy}, {W * Has, Tall}, Life, Round(3.f), 2);
	for (int32 I = 1; I < 4; ++I)
	{
		Pen.Box({Bx + W * I / 4.f - 1.f, Hy}, {2.f, Tall}, FLinearColor(0.f, 0.f, 0.f, 0.35f), nullptr, 3);
	}

	// Armour: the vest's share in four plates, the helmet beside it.
	const float Vest = FMath::Clamp(ShownVest / 100.f, 0.f, 1.f);
	const float Helmet = FMath::Clamp(Now.Body->GetHelmet() / 100.f, 0.f, 1.f);
	const FLinearColor Steel = Rgb(0x9CC7E8);
	float Rx = Bx + W;
	if (Now.Body->GetVest() > 0.f)
	{
		FWowLabel& V = Say("vest", 21.f, true);
		V.SetNumber(FMath::CeilToInt(Now.Body->GetVest()));
		Pen.Text(V, {Rx, Hy - 25.f}, Steel, {1.f, 0.5f}, 2);
		Rx -= V.Measure(Pen.Geo.Scale).X + 17.f;
		Pen.Icon("hud_armor", {Rx, Hy - 26.f}, 34.f, Steel, 2, true);
		Rx -= 30.f;
		for (int32 I = 0; I < 4; ++I)
		{
			const float Part = (W - 9.f) / 4.f, Px = Bx + I * (Part + 3.f);
			Pen.Box({Px, Hy - 8.f}, {Part, 5.f}, FLinearColor(0.f, 0.f, 0.f, 0.5f), Round(2.f), 1);
			Pen.Box({Px, Hy - 8.f}, {Part * FMath::Clamp(Vest * 4.f - I, 0.f, 1.f), 5.f}, Steel, Round(2.f), 2);
		}
	}
	if (Helmet > 0.f)
	{
		Pen.Icon("helmet_2", {Rx, Hy - 26.f}, 34.f, FMath::Lerp(Colour::Red, Steel, FMath::Clamp(Helmet * 1.6f, 0.f, 1.f)), 2, true);
		Rx -= 34.f;
	}

	// The breath, only while it is short.
	if (StaminaSeen > 0.01f)
	{
		Pen.Box({Bx, Foot - 5.f}, {W, 4.f}, FLinearColor(0.f, 0.f, 0.f, 0.5f * StaminaSeen), Round(2.f), 1);
		Pen.Box({Bx, Foot - 5.f}, {W * ShownStamina, 4.f}, Fade(ShownStamina < 0.25f ? Colour::Red : Colour::Leaf, StaminaSeen), Round(2.f), 2);
	}

	// Above: the pills' energy, then what ails him and what helps against it.
	float Y = Foot - 98.f;
	const FWowWeaponState* St = Now.Gun ? &Now.Gun->GetState() : nullptr;
	if (St && St->Boost > 0.5f)
	{
		Pen.Icon("hud_power", {X + 12.f, Y}, 24.f, Colour::Leaf, 2, true);
		Pen.Box({X + 30.f, Y - 3.f}, {190.f, 6.f}, FLinearColor(0.f, 0.f, 0.f, 0.55f), Round(3.f), 1);
		Pen.Box({X + 30.f, Y - 3.f}, {190.f * FMath::Clamp(St->Boost / 100.f, 0.f, 1.f), 6.f}, Colour::Leaf, Round(3.f), 2);
		Y -= 34.f;
	}
	const FWowProgress& P = Now.Body->GetProgress();
	struct FAil
	{
		bool bHas;
		const TCHAR* Key;
		FName Icon;
		FLinearColor Colour;
		bool bCured;  // he carries what helps: its key
	};
	const FAil Ails[] = {
		{P.bBleeding, TEXT("hud.bleeding"), "bandage", Colour::Red, St && St->Bandages + St->Kits > 0},
		{P.bLegWound, TEXT("hud.leg_wound"), "first_aid", Colour::Bright, St && St->Kits > 0},
		{P.bArmWound, TEXT("hud.arm_wound"), "first_aid", Colour::Bright, St && St->Kits > 0},
		{P.bOverloaded, TEXT("hud.overloaded"), "backpack_m", Colour::Bright, false},
	};
	for (int32 I = 0; I < UE_ARRAY_COUNT(Ails); ++I)
	{
		const FAil& A = Ails[I];
		if (!A.bHas)
		{
			continue;
		}
		FWowLabel& L = SayAt(TEXT("ail"), I, 20.f, true);
		L.SetKey(A.Key);
		const float Tw = L.Measure(Pen.Geo.Scale).X;
		const FKey K = A.bCured ? KeyFor(Wow::Input::Heal) : FKey();
		const float Kw = K.IsValid() ? WowKey::Width(K, 26.f, Pen.Geo.Scale) + 12.f : 0.f;
		const float All = 40.f + Tw + Kw + 26.f;
		Plate(Pen, {X, Y - 19.f}, {All, 38.f}, 0.62f);
		// (Read from its own side: the icon first, then the words, then the key.)
		const auto At = [&](float From, float Wide) { return Pen.bRtl ? X + All - From - Wide : X + From; };
		Pen.Icon(A.Icon, {At(10.f, 26.f) + 13.f, Y}, 30.f, Fade(A.Colour, A.Colour == Colour::Red ? Beat : 1.f), 2);
		Pen.Text(L, {At(44.f, Tw), Y}, Colour::Sand, {0.f, 0.5f}, 2);
		if (K.IsValid())
		{
			WowKey::Paint(Pen, K, {At(44.f + Tw + 12.f, Kw - 12.f), Y - 13.f}, 26.f, 1.f, 2);
		}
		Y -= 44.f;
	}
	if (Now.Body->bNeedsEnabled)
	{
		DrawNeeds(Pen);
	}
}

// Life mode's body: a ring for each, emptying; red when it wants seeing to.
void SWowGlass::DrawNeeds(const FWowPen& Pen) const
{
	using namespace WowUi;
	struct FNeed
	{
		FName Icon;
		float Share;
		const TCHAR* Key;
		FName Action;
	};
	const float Flask = static_cast<float>(Now.Me->Rules().FlaskCapacityMl);
	const FNeed Needs[] = {
		{"need_food", Now.Body->GetHunger() / 100.f, TEXT("hud.hunger"), "Eat"},
		{"need_water", Now.Body->GetThirst() / 100.f, TEXT("hud.thirst"), "Drink"},
		{"need_rest", 1.f - Now.Body->GetFatigue() / 100.f, TEXT("hud.fatigue"), NAME_None},
		{"need_flask", Flask > 0.f ? Now.Body->GetFlaskMl() / Flask : 0.f, nullptr, NAME_None},
	};
	const float X = bLeftHanded ? Size.X - Safe.Right - 690.f : Safe.Left + 412.f, Y = Size.Y - Safe.Bottom - 36.f;
	for (int32 I = 0; I < UE_ARRAY_COUNT(Needs); ++I)
	{
		const FNeed& N = Needs[I];
		const float Share = FMath::Clamp(N.Share, 0.f, 1.f);
		const FVector2f At(X + 30.f + I * 74.f, Y);
		const FLinearColor C = Share < 0.2f ? Colour::Red : Share < 0.45f ? Colour::Bright : I == 1 || I == 3 ? Rgb(0x9CC7E8) : Colour::Sand;
		Pen.Box(At - FVector2f(30.f, 30.f), {60.f, 60.f}, Fade(Colour::Ink, 0.6f), Round(30.f));
		Pen.Ring(At, 27.f, FLinearColor(1.f, 1.f, 1.f, 0.14f), 4.f, 0.f, 360.f, 1);
		Pen.Ring(At, 27.f, C, 4.f, 0.f, 360.f * FMath::Max(Share, 0.01f), 2);
		Pen.Icon(N.Icon, At, 30.f, C, 2);
	}
	if (Now.Body->GetMoney() >= 0)
	{
		FWowLabel& L = Say("money", 21.f, true);
		L.Set(Fill(TEXT("hud.money"), {{TEXT("n"), WowUi::Number(Now.Body->GetMoney())}}));
		Pen.Text(L, {X + 30.f + 4.f * 74.f - 12.f, Y}, Colour::Bright, {0.f, 0.5f}, 2);
	}
}

void SWowGlass::DrawGun(const FWowPen& Pen) const
{
	if (!Now.Gun || !Now.Me || !Now.bAlive || !Now.Data || Now.Me->HandsBusy())
	{
		return;
	}
	using namespace WowUi;
	const FWowWeaponState& St = Now.Gun->GetState();
	const Wow::Loadout* L = Now.Gun->GetLoadout();
	// (By fingers it stands in the middle: the corners are the thumbs'.)
	const float Right = bFingers ? Size.X * 0.5f + 190.f : Size.X - Safe.Right, Foot = Size.Y - Safe.Bottom;
	Pen.Haze({Right - 150.f, Foot - 72.f}, {430.f, 200.f}, 0.76f);

	// ---- What is in it ----
	const int32 Ammo = L ? L->Current().Ammo : St.Ammo;
	const int32 Reserve = L ? L->Current().Reserve : St.Reserve;
	const int32 Mag = FMath::Max(1, Now.Data->Magazine);
	const Wow::Hud::Ammo Left = Wow::Hud::AmmoState(Ammo, Mag, Reserve);
	const FLinearColor C = Left == Wow::Hud::Ammo::Fine ? Rgb(0xF4EFE4) : Left == Wow::Hud::Ammo::Low ? Colour::Bright : Colour::Red;
	const float Line = Foot - 62.f;  // the magazine's bar; the numbers stand on it
	FWowLabel& Big = Say("ammo", 62.f, true);
	Big.SetNumber(Ammo);
	FWowLabel& Rest = Say("reserve", 28.f, true);
	Rest.SetNumber(Reserve);
	const float RestX = Right - 58.f;
	Pen.Text(Big, {RestX - 12.f, Line - 34.f}, FMath::Lerp(C, Colour::Leaf, AmmoLit * 0.7f), {1.f, 0.5f}, 2);
	Pen.Text(Rest, {RestX + 2.f, Line - 21.f}, Reserve > 0 ? Colour::Dim : Colour::Red, {0.f, 0.5f}, 2);
	Pen.Icon(Now.Data->bAutomatic ? FName("fire_auto") : FName("fire_single"), {RestX + 16.f, Line - 49.f}, 26.f, Fade(Colour::Sand, 0.85f), 2, true);
	// Each round a tick, or a bar when they are too many to count.
	const float W = 330.f, Bx = Right - W;
	if (Mag <= 40)
	{
		const float Step = W / Mag, Tick = FMath::Max(1.5f, Step - 2.f);
		for (int32 I = 0; I < Mag; ++I)
		{
			Pen.Box({Right - (I + 1) * Step + (Step - Tick), Line}, {Tick, 7.f}, I < Ammo ? C : FLinearColor(1.f, 1.f, 1.f, 0.16f), nullptr, 1);
		}
	}
	else
	{
		Pen.Box({Bx, Line}, {W, 7.f}, FLinearColor(1.f, 1.f, 1.f, 0.16f), Round(3.f), 1);
		const float Has = W * FMath::Clamp(static_cast<float>(Ammo) / Mag, 0.f, 1.f);
		Pen.Box({Right - Has, Line}, {Has, 7.f}, C, Round(3.f), 2);
	}

	// ---- The weapon ----
	const float In = Smooth(GunIn);
	const bool bShort = Now.Data->Id.rfind("pst", 0) == 0 || Now.Data->Id == "pistol";
	FWowPen Coming(Pen.Geo, Pen.Out, Pen.Layer, Pen.Alpha * In);
	const FVector2f Gun(Bx + 74.f + 26.f * (1.f - In), Line - 40.f);
	Coming.Icon(GunPicture(WasGun), Gun, bShort ? 128.f : 186.f, Colour::Sand, 2, true);
	FWowLabel& Name = Say("gun", 20.f, true);
	Name.Set(WowHud::GunName(WasGun));
	Coming.Text(Name, {Right, Line - 88.f}, Colour::Bright, {1.f, 0.5f}, 2);
	// The other one on his back, small and dim over it.
	if (L)
	{
		const int32 Held = L->HeldIndex();
		const TArray<FName>& Rows = Now.Gun->GetRowNames();
		int32 Slot = 0;
		for (const int32 Other : {L->Primary, L->Primary2, 1})
		{
			if (Other >= 0 && Other != Held && Rows.IsValidIndex(Other) && Slot < 2)
			{
				Pen.Icon(GunPicture(Rows[Other]), {Bx + 46.f + Slot * 104.f, Line - 96.f}, Other == 1 ? 62.f : 88.f, Fade(Colour::Sand, 0.42f), 2);
				++Slot;
			}
		}
	}

	// ---- What he carries ---- (from the right: each its picture, how many, its key)
	struct FThing
	{
		FName Icon;
		int32 N;
		FKey Key;
		bool bReady;
	};
	const int32 Kind = Now.PC->GrenadeKind();
	const TPair<FName, int32> Throws[] = {{"grenade_frag", St.Grenades}, {"grenade_smoke", St.Smokes}, {"flashbang", St.Flashes}};
	TArray<FThing, TInlineAllocator<8>> Things;
	Things.Add({Throws[Kind].Key, Throws[Kind].Value, KeyFor(Wow::Input::Grenade), true});
	int32 Others = 0;
	for (int32 I = 1; I < 3; ++I)
	{
		const TPair<FName, int32>& T = Throws[(Kind + I) % 3];
		if (T.Value > 0)
		{
			Things.Add({T.Key, T.Value, Others++ == 0 ? KeyFor("GrenadeKind") : FKey(), false});
		}
	}
	Things.Add({St.Kits > 0 && St.Bandages == 0 ? FName("first_aid") : FName("bandage"), St.Kits > 0 && St.Bandages == 0 ? St.Kits : St.Bandages, KeyFor(Wow::Input::Heal), true});
	if (St.Kits > 0 && St.Bandages > 0)
	{
		Things.Add({"first_aid", St.Kits, FKey(), true});
	}
	if (St.Syringes > 0)
	{
		Things.Add({"btn_heal", St.Syringes, FKey(), true});
	}
	if (St.Pills > 0)
	{
		Things.Add({"btn_boost", St.Pills, KeyFor(Wow::Input::Boost), true});
	}
	float X = Right;
	constexpr float Picture = 36.f, Gap = 14.f;
	for (int32 I = 0; I < Things.Num(); ++I)
	{
		const FThing& T = Things[I];
		const float Kw = T.Key.IsValid() ? WowKey::Width(T.Key, 21.f, Pen.Geo.Scale) + 5.f : 0.f;
		// (The number stands beside its picture, not on it: "10" would hide it.)
		FWowLabel& N = SayAt(TEXT("thing"), I, 19.f, true);
		N.SetNumber(T.N);
		const float Nw = N.Measure(Pen.Geo.Scale).X;
		X -= Kw + Picture + 3.f + Nw + (I == 0 ? 0.f : Gap);
		const float Y = Foot - 24.f;
		const float A = T.N > 0 ? (T.bReady ? 1.f : 0.6f) : 0.3f;
		if (T.Key.IsValid())
		{
			WowKey::Paint(Pen, T.Key, {X, Y - 10.f}, 21.f, 0.9f * A, 2);
		}
		Pen.Icon(T.Icon, {X + Kw + Picture * 0.5f, Y}, Picture, Fade(Colour::Sand, A), 2, true);
		Pen.Text(N, {X + Kw + Picture + 3.f, Y}, Fade(T.N > 0 ? FLinearColor::White : Colour::Red, FMath::Max(A, 0.7f)), {0.f, 0.5f}, 2);
	}
}
