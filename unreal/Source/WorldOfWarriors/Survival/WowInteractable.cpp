#include "Survival/WowInteractable.h"

#include "Components/PointLightComponent.h"
#include "Components/SceneComponent.h"
#include "Data/WowBalanceAsset.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Survival/WowVitalsComponent.h"

// ---- Any interactable ------------------------------------------------------------------------

AWowInteractable::AWowInteractable()
{
	bReplicates = true;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

const Wow::Balance& AWowInteractable::Rules() const
{
	if (!Cached.IsSet())
	{
		Cached = Balance ? Balance->ToRules() : Wow::Balance();
	}
	return Cached.GetValue();
}

FText AWowInteractable::Str(const TCHAR* Key)
{
	return FText::FromStringTable(FName(TEXT("WowStrings")), Key);
}

void AWowInteractable::Toast(const AWowCharacter* Who, const FString& Key, FName Item, int32 Number)
{
	if (AWowPlayerController* PC = Who ? Cast<AWowPlayerController>(Who->GetController()) : nullptr)
	{
		PC->ClientToast(Key, Item, Number);
	}
}

AWowInteractable* AWowInteractable::Nearest(const AWowCharacter* Who)
{
	if (!Who || !Who->GetWorld())
	{
		return nullptr;
	}
	const FVector At = Who->GetActorLocation();
	AWowInteractable* Best = nullptr;
	double BestD = TNumericLimits<double>::Max();
	for (TActorIterator<AWowInteractable> It(Who->GetWorld()); It; ++It)
	{
		const double D = FVector::Dist2D(At, It->GetActorLocation());
		if (D <= It->Reach && D < BestD && FMath::Abs(At.Z - It->GetActorLocation().Z) < 250.0)
		{
			Best = *It;
			BestD = D;
		}
	}
	return Best;
}

// ---- Campfire --------------------------------------------------------------------------------

AWowCampfire::AWowCampfire()
{
	PrimaryActorTick.bCanEverTick = true;
	Glow = CreateDefaultSubobject<UPointLightComponent>(TEXT("Glow"));
	Glow->SetupAttachment(GetRootComponent());
	Glow->SetRelativeLocation(FVector(0.0, 0.0, 90.0));
	Glow->SetLightColor(FLinearColor(1.f, 0.6f, 0.29f));
	Glow->SetAttenuationRadius(1000.f);
	Glow->SetCastShadows(false);
	Glow->SetIntensityUnits(ELightUnits::Unitless);
	Glow->SetIntensity(1500.f);
}

void AWowCampfire::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowCampfire, Dish);
	DOREPLIFETIME(AWowCampfire, Cooked);
}

void AWowCampfire::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (HasAuthority())
	{
		Fire.Step(DeltaSeconds, Rules());
		const FName Now = Fire.Dish().empty() ? NAME_None : FName(UTF8_TO_TCHAR(Fire.Dish().c_str()));
		if (Now != Dish)
		{
			Dish = Now;
		}
		Cooked = static_cast<float>(Fire.Progress(Rules()));
	}
	if (GetNetMode() != NM_DedicatedServer && Glow)
	{
		// A fire's light breathes (campfire.gd: two waves on top of each other).
		Flicker += DeltaSeconds;
		Glow->SetIntensity(1500.f * (0.85f + 0.1f * FMath::Sin(Flicker * 13.f) + 0.05f * FMath::Sin(Flicker * 29.f + 1.7f)));
	}
}

bool AWowCampfire::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!HasAuthority() || !V)
	{
		return false;
	}
	if (!Fire.Dish().empty() && !Fire.IsCooking())
	{
		const std::string Took = Fire.TakeOff(V->GetSheet());
		V->Changed();
		Toast(Who, TEXT("toast.took"), FName(UTF8_TO_TCHAR(Took.c_str())));
		return true;
	}
	if (Fire.IsCooking())
	{
		return true;  // still cooking: nothing to do but wait
	}
	const std::string Put = Fire.PutOn(V->GetSheet());
	if (Put.empty())
	{
		return false;
	}
	V->Changed();
	return true;
}

FText AWowCampfire::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!V)
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments Args;
	if (!Dish.IsNone())
	{
		Args.Add(TEXT("item"), Str(*Dish.ToString()));
		const Wow::ItemDef* Def = Wow::FindItem(TCHAR_TO_UTF8(*Dish.ToString()));
		if (Def && Def->bRaw)
		{
			Args.Add(TEXT("pct"), FText::AsNumber(FMath::FloorToInt(Cooked * 100.f)));
			return FText::Format(Str(TEXT("prompt.cooking")), Args);
		}
		return FText::Format(Str(TEXT("prompt.take_from_fire")), Args);
	}
	const std::string Raw = Wow::Life::Cookable(V->KnownSheet());
	if (Raw.empty())
	{
		return FText::GetEmpty();
	}
	Args.Add(TEXT("item"), Str(UTF8_TO_TCHAR(Raw.c_str())));
	return FText::Format(Str(TEXT("prompt.cook")), Args);
}

// ---- Water -------------------------------------------------------------------------------------

bool AWowWaterSource::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!HasAuthority() || !V)
	{
		return false;
	}
	const Wow::Life::DrinkResult R = Wow::Life::DrinkAt(V->GetSheet(), static_cast<Wow::Life::Water>(Kind), Rules());
	V->Changed();
	Toast(Who, UTF8_TO_TCHAR(R.Key.c_str()));
	return true;
}

FText AWowWaterSource::Prompt(const AWowCharacter* /*Who*/) const
{
	return Kind == EWowWater::Sea ? Str(TEXT("needs.err_sea_water")) : Str(TEXT("prompt.drink_refill"));
}

// ---- A palm or the rations crate ---------------------------------------------------------------

bool AWowGatherSpot::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!HasAuthority() || !V)
	{
		return false;
	}
	const bool bPalm = Kind == EWowGather::DatePalm;
	const int N = Wow::Life::Gather(V->GetSheet(), V->GetDaily(), TCHAR_TO_UTF8(*SourceId().ToString()), bPalm ? "palm" : "rations",
		V->GameDay(), Rules());
	if (N <= 0)
	{
		return false;
	}
	V->NoteTaken(SourceId());
	if (bPalm)
	{
		Toast(Who, TEXT("toast.picked"), FName(TEXT("item.dates")), N);
	}
	else
	{
		Toast(Who, TEXT("toast.rations"));
	}
	return true;
}

FText AWowGatherSpot::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!V || V->TookToday(SourceId()))
	{
		return FText::GetEmpty();
	}
	return Str(Kind == EWowGather::DatePalm ? TEXT("prompt.pick_dates") : TEXT("prompt.take_rations"));
}
