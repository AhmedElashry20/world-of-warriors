// Everything of the heads-up display that is only looked at, painted by one widget: the crosshair and
// its hit marks, where a hurt came from (UI/WowHudSights.cpp); the soldier's health, armour, breath and
// needs, his weapon and what he carries (UI/WowHudBody.cpp); the compass, the small map, the whole map
// and the marks in the world (UI/WowHudMap.cpp); the score, the clock, the fallen, what is called out,
// the prompts, the score table and the match's end (UI/WowHudMatch.cpp).
//
// One look at the game a frame (Tick fills `Now`), then the painting reads only that. Places are in the
// interface's units (1080 high) times the player's own HUD size, inside the screen's safe edges. Words
// are shaped once and kept; numbers are made into words only when they change.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowCalls.h"
#include "Rules/WowHudMath.h"
#include "UI/WowStyle.h"
#include "Widgets/DeclarativeSyntaxSupport.h"
#include "Widgets/SLeafWidget.h"

class AWowCharacter;
class AWowGameState;
class AWowPlayerController;
class AWowPlayerState;
class UWowVitalsComponent;
class UWowWeaponComponent;

namespace Wow
{
	struct WeaponData;
}

namespace WowHud
{
	// The name a player goes by on this screen: "BOT 3" is one of our own call signs, in his language.
	FText NameOf(const FString& PlayerName);
	// The weapon's name (weapon.<row>), or what else took him down (a blast, a fall).
	FText GunName(FName Row);
}

class SWowGlass : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SWowGlass) {}
		SLATE_ARGUMENT(TWeakObjectPtr<AWowPlayerController>, Owner)
	SLATE_END_ARGS()

	void Construct(const FArguments& Args);
	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(1920.0, 1080.0); }
	virtual void Tick(const FGeometry& Geo, const double InNow, const float Dt) override;
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Culling, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style,
		bool bParentEnabled) const override;

private:
	// ---- What is seen this frame ----
	struct FMan
	{
		TWeakObjectPtr<const AWowCharacter> Body;
		FVector At;        // his feet
		float Yaw = 0.f;
		bool bAlive = false;
		bool bOurs = false;
		int32 Id = 0;
	};
	struct FLook
	{
		AWowPlayerController* PC = nullptr;
		const AWowCharacter* Me = nullptr;
		const UWowVitalsComponent* Body = nullptr;
		const UWowWeaponComponent* Gun = nullptr;
		const Wow::WeaponData* Data = nullptr;
		const AWowGameState* Match = nullptr;
		int32 Team = -1;
		int32 MyId = 0;
		bool bAlive = false;
		bool bInAir = false;     // the plane, the fall, the parachute
		bool bScoped = false;
		double At = 0.0;         // the world's clock
		float Ads = 0.f;
		FVector Eye = FVector::ZeroVector;
		FRotator View = FRotator::ZeroRotator;
		float Fov = 90.f;
		double Heading = 0.0;
		TArray<FMan> Men;        // the others
	};
	TWeakObjectPtr<AWowPlayerController> Of;
	FLook Now;
	FVector2f Size = FVector2f(1920.f, 1080.f);
	FMargin Safe;                // the free edges, the HUD's own margin in them
	float Scale = 1.f;
	bool bFingers = false;       // played by fingers on the glass: the foot of the screen is the buttons'
	bool bLeftHanded = false;    // ... and they stand on the other side

	void Gather();
	// Where a place in the world is on the glass; false when it is behind.
	bool OnGlass(const FVector& World, FVector2f& Out) const;
	bool IsOurs(int32 Team) const { return Team >= 0 && Team == Now.Team; }
	FLinearColor SideColour(int32 Team) const;

	// ---- The words ---- (one label for each place, kept)
	struct FWord
	{
		FWowLabel Label{20.f};
	};
	mutable TMap<FName, TUniquePtr<FWord>> Words;
	FWowLabel& Say(FName Place, float Px, bool bBold = false) const;
	// The same for a place that repeats (a row, a player).
	FWowLabel& SayAt(const TCHAR* Place, int32 I, float Px, bool bBold = false) const;
	// A dark plate behind words; its corners round.
	static void Plate(const FWowPen& Pen, FVector2f At, FVector2f Extent, float Dark = 0.55f, float Radius = 7.f);
	// A key with what it does beside it, its middle there; how wide it was.
	float KeyLine(const FWowPen& Pen, const FKey& Key, const FWowLabel& Does, FVector2f Middle, float Height, float Alpha, const FLinearColor& C = WowUi::Colour::Sand) const;
	FKey KeyFor(FName Action) const;
	FKey KeyFor(uint32 Button) const;

	// ---- UI/WowHudSights.cpp ----
	void StepSights(float Dt);
	void DrawSights(const FWowPen& Pen) const;
	void DrawHits(const FWowPen& Pen) const;
	void DrawHurts(const FWowPen& Pen) const;
	void DrawGrenades(const FWowPen& Pen) const;
	// A stealth step: how much of him a sentry has made out, and on which side that sentry stands.
	void DrawNotice(const FWowPen& Pen) const;
	void DrawScope(const FWowPen& Pen) const;
	float Opening = 20.f;
	float SightSeen = 0.f;
	float HurtEdge = 0.f;
	float HotEdge = 0.f;      // (his own clothes on fire)
	struct FNear
	{
		FVector At;
		int32 Kind = 0;
	};
	TArray<FNear> NearGrenades;
	double ScopeAt = 0.0;
	FText ScopeWords;

	// ---- UI/WowHudBody.cpp ----
	void StepBody(float Dt);
	void DrawBody(const FWowPen& Pen) const;
	void DrawGun(const FWowPen& Pen) const;
	void DrawNeeds(const FWowPen& Pen) const;
	Wow::Hud::Trail LostHealth;
	float ShownHealth = 100.f;
	float ShownVest = 0.f;
	float ShownStamina = 1.f;
	float StaminaSeen = 0.f;
	int32 WasAmmo = -1;
	float AmmoLit = 0.f;
	FName WasGun;
	float GunIn = 1.f;

	// ---- UI/WowHudMap.cpp ----
	struct FMark
	{
		FVector At;
		FName Icon;              // a picture, or
		FString Letter;          // a letter in the diamond
		FLinearColor Colour;
		float Fill = 0.f;        // 0 .. 1: how far it is taken
		bool bHeld = false;      // kept at the screen's edge when it is out of sight
		bool bMetres = true;
	};
	TArray<FMark> Marks;
	void StepMap(float Dt);
	void FindTarget();
	void DrawCompass(const FWowPen& Pen) const;
	void DrawSmallMap(const FWowPen& Pen) const;
	void DrawWholeMap(const FWowPen& Pen) const;
	void DrawMarks(const FWowPen& Pen) const;
	// The map's things on a map: `Place` turns a world place into the drawing, `Clip` its radius or half side.
	void DrawOnMap(const FWowPen& Pen, FVector2f Middle, float Half, double Range, double Heading, const FVector2D& About, bool bRound, float Size) const;
	void Diamond(const FWowPen& Pen, FVector2f Middle, float Side, const FMark& M, float Alpha) const;
	FName MapName;
	float MapHalf = 0.f;
	double TargetAt = -1.0;
	TOptional<FVector> Target;
	float MapIn = 0.f;
	mutable TMap<int32, FWowLabel> CompassWords;

	// ---- UI/WowHudMatch.cpp ----
	void StepMatch(float Dt);
	void StepLines();
	void StepCalls(float Dt);
	void DrawScore(const FWowPen& Pen) const;
	void DrawLines(const FWowPen& Pen) const;
	void DrawFallen(const FWowPen& Pen) const;
	void DrawCall(const FWowPen& Pen) const;
	void DrawPrompts(const FWowPen& Pen) const;
	void DrawDeath(const FWowPen& Pen) const;
	void DrawBoard(const FWowPen& Pen) const;
	void DrawResults(const FWowPen& Pen) const;
	void DrawTeam(const FWowPen& Pen, int32 Team, FVector2f At, float W, float Alpha, int32 First) const;
	// (Lower where the sides are big, so that at the end the last of them stands over what is told below.)
	float RowTall() const;

	struct FLine
	{
		FText Text;
		FName Icon;
		FLinearColor Colour;
	};
	TArray<FLine> Lines;         // the mission, the air: under the small map
	double LinesAt = -1.0;
	struct FCall
	{
		FText Text;
		Wow::Calls::Tone Tone = Wow::Calls::Tone::Plain;
	};
	Wow::Calls::Caller Caller;
	TArray<FCall> Waiting;
	FCall Called;
	float CalledFor = 100.f;
	int32 ZoneCount = -1;
	FVector ZoneWas = FVector::ZeroVector;
	struct FPlace
	{
		FText Name;
		int32 Team = -1;
		int32 Kills = 0, Deaths = 0, Score = 0, Ping = 0, Id = 0;
		bool bMe = false;
		bool bBot = false;
		bool bAlive = true;
	};
	TArray<FPlace> Table;        // the best first
	double TableAt = -1.0;
	int32 Standing[2] = {0, 0};
	bool bEach = false;          // every man for himself: a side is one man
	int32 MyDown = 0, BestDown = 0;    // what he brought down, and the most any other did
	float BoardIn = 0.f;
	float EndIn = 0.f;
	float DeadFor = 0.f;
	FString PromptWas;
	float PromptIn = 0.f;
	FText ToastWas;
	float ToastIn = 0.f;
	float FadeIn = 0.f;
};
