#include "Survival/WowInteractable.h"

#include "Components/PointLightComponent.h"
#include "Components/SceneComponent.h"
#include "Data/WowEscortRow.h"
#include "Data/WowJobRow.h"
#include "Data/WowShopRow.h"
#include "Engine/DataTable.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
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

TArray<TWeakObjectPtr<AWowInteractable>>& AWowInteractable::All()
{
	static TArray<TWeakObjectPtr<AWowInteractable>> List;
	return List;
}

void AWowInteractable::BeginPlay()
{
	Super::BeginPlay();
	All().Add(this);
}

void AWowInteractable::EndPlay(const EEndPlayReason::Type Reason)
{
	All().RemoveAllSwap([this](const TWeakObjectPtr<AWowInteractable>& W) { return !W.IsValid() || W.Get() == this; });
	Super::EndPlay(Reason);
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
	const UWorld* World = Who->GetWorld();
	for (const TWeakObjectPtr<AWowInteractable>& W : All())
	{
		AWowInteractable* It = W.Get();
		if (!It || It->GetWorld() != World || !It->CanInteract())
		{
			continue;
		}
		const double D = FVector::Dist2D(At, It->GetActorLocation());
		if (D <= It->Reach && D < BestD && FMath::Abs(At.Z - It->GetActorLocation().Z) < 250.0)
		{
			Best = It;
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
		Fire.Step(DeltaSeconds, CookRules);
		const FName Now = Fire.Dish().empty() ? NAME_None : FName(UTF8_TO_TCHAR(Fire.Dish().c_str()));
		if (Now != Dish)
		{
			Dish = Now;
		}
		Cooked = static_cast<float>(Fire.Progress(CookRules));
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
	if (!HasAuthority() || !V || V->AreSuppliesLocked())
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
	CookRules = Who->Rules();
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
	const Wow::Life::DrinkResult R = Wow::Life::DrinkAt(V->GetSheet(), static_cast<Wow::Life::Water>(Kind), Who->Rules());
	V->Changed();
	Toast(Who, UTF8_TO_TCHAR(R.Key.c_str()));
	// The sea refuses: F goes on to whatever lies on the beach.
	return R.bOk;
}

FText AWowWaterSource::Prompt(const AWowCharacter* /*Who*/) const
{
	return Kind == EWowWater::Sea ? Str(TEXT("needs.err_sea_water")) : Str(TEXT("prompt.drink_refill"));
}

// ---- A palm or the rations crate ---------------------------------------------------------------

bool AWowGatherSpot::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!HasAuthority() || !V || V->AreSuppliesLocked())
	{
		return false;
	}
	const bool bPalm = Kind == EWowGather::DatePalm;
	const std::map<std::string, int> Before = V->GetSheet().Supplies;
	const int N = Wow::Life::Gather(V->GetSheet(), V->GetDaily(), TCHAR_TO_UTF8(*SourceId().ToString()), bPalm ? "palm" : "rations",
		V->GameDay(), Who->Rules());
	if (N <= 0)
	{
		return false;
	}
	V->NoteTaken(SourceId());
	if (AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		if (!Mode->OnGathered(Who, SourceId(), V->GameDay(), Before, V->GetSheet().Supplies))
		{
			return true;  // taken here already today: nothing given (and nothing told)
		}
	}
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

// ---- A tent ------------------------------------------------------------------------------------

bool AWowTent::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!HasAuthority() || !V || V->IsSleeping() || !V->bNeedsEnabled)
	{
		return false;
	}
	const Wow::Life::SleepPlan Plan = Wow::Life::PlanSleep(V->GetSheet(), V->GameHour(), Who->Rules());
	if (!Plan.bOk)
	{
		Toast(Who, UTF8_TO_TCHAR(Plan.Key.c_str()));
		return true;
	}
	// Once a night (the night is named by the day it ends on): lying down again does not make
	// another night.
	const int32 WakeDay = V->GameDay() + (V->GameHour() + Plan.Hours >= 24.0 ? 1 : 0);
	if (!V->GetDaily().Take("tent", WakeDay))
	{
		Toast(Who, TEXT("toast.not_tired"));
		return true;
	}
	V->StartSleep(Plan);
	return true;
}

FText AWowTent::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	return V && !V->IsSleeping() && V->bNeedsEnabled ? Str(TEXT("prompt.sleep")) : FText::GetEmpty();
}

// ---- A job point ------------------------------------------------------------------------------

const std::vector<Wow::Jobs::Def>& AWowJobPoint::Defs() const
{
	if (CachedFrom.Get() != Jobs.Get())
	{
		Cached.clear();
		CachedFrom = Jobs.Get();
		if (Jobs)
		{
			Jobs->ForeachRow<FWowJobRow>(TEXT("WowJobs"), [this](const FName& Id, const FWowJobRow& Row) {
				const Wow::Jobs::Def D = Row.ToRules(Id);
				if (Wow::Jobs::Valid(D))
				{
					Cached.push_back(D);
				}
			});
		}
	}
	return Cached;
}

bool AWowJobPoint::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	if (!HasAuthority() || !V || !Mode || !V->bNeedsEnabled || Point.IsNone())
	{
		return false;
	}
	if (Mode->OnJobPointUsed(Who, Point))
	{
		return true;
	}
	const std::string Here = TCHAR_TO_UTF8(*Point.ToString());
	Wow::Jobs::Run& Run = V->GetJob();
	const double Now = V->ClockHours();
	const int32 Day = V->GameDay();
	if (Run.Active())
	{
		if (Run.To() != Here)
		{
			return false;  // carrying one for somewhere else: F goes on to whatever else is here
		}
		const Wow::Jobs::Outcome Out = Run.Deliver(V->GetSheet(), Here, Now, Day);
		if (Out.R == Wow::Jobs::Result::Delivered)
		{
			Mode->OnJobDelivered(Who, Out);
		}
		V->ToastJob(Out);
		V->JobChanged();
		return Out.R != Wow::Jobs::Result::None;
	}
	const Wow::Jobs::Def* Job = Wow::Jobs::Offer(Defs(), Here, Day, Run.DoneOn(Day));
	if (!Job)
	{
		return false;
	}
	// The run's own id: its pay is sent under it (never paid twice).
	const FString Instance = TEXT("job:") + FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower();
	const Wow::Jobs::Outcome Out = Run.Take(V->GetSheet(), *Job, Now, Day, TCHAR_TO_UTF8(*Instance), Who->Rules());
	V->ToastJob(Out);
	V->JobChanged();
	return Out.R != Wow::Jobs::Result::None;
}

FText AWowJobPoint::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!V || !V->bNeedsEnabled || Point.IsNone())
	{
		return FText::GetEmpty();
	}
	// A Living World delivery takes its parcel here, or hands it over (the server decides which).
	if (V->GetLivingKind() == TEXT("delivery") && V->GetLivingTarget() == Point)
	{
		return Str(V->GetLivingGot() > 0 ? TEXT("prompt.living_deliver") : TEXT("prompt.living_pick"));
	}
	if (V->GetLivingKind() == TEXT("goto") && V->GetLivingTarget() == Point)
	{
		return Str(TEXT("prompt.living_arrive"));
	}
	if (!V->GetJobTo().IsNone())
	{
		return V->GetJobTo() == Point ? Str(TEXT("prompt.job_deliver")) : FText::GetEmpty();
	}
	const int32 Day = V->GameDay();
	if (V->JobsDoneOn(Day) >= static_cast<int32>(Who->Rules().JobsPerDay))
	{
		return FText::GetEmpty();  // the day's jobs are done
	}
	const Wow::Jobs::Def* Job = Wow::Jobs::Offer(Defs(), TCHAR_TO_UTF8(*Point.ToString()), Day, V->JobsDoneOn(Day));
	if (!Job)
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("item"), Str(*(TEXT("place.") + FString(UTF8_TO_TCHAR(Job->To.c_str())))));
	Args.Add(TEXT("n"), FText::AsNumber(static_cast<int64>(Job->Pay)));
	return FText::Format(Str(TEXT("prompt.job_take")), Args);
}

// ---- A stall ----------------------------------------------------------------------------------

bool AWowShopStall::Find(Wow::Shop::Offer& Out) const
{
	const FWowShopRow* Row = Offers && !Offer.IsNone() ? Offers->FindRow<FWowShopRow>(Offer, TEXT("WowShop"), false) : nullptr;
	if (!Row)
	{
		return false;
	}
	Out = Row->ToRules(Offer);
	return Wow::Shop::Valid(Out);
}

bool AWowShopStall::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	Wow::Shop::Offer O;
	if (!HasAuthority() || !V || !Mode || !V->bNeedsEnabled || !Find(O))
	{
		return false;
	}
	// The mode pays through the backend; the goods come when it has applied it.
	const FString Key = O.bBuys ? Mode->OnSell(Who, O) : Mode->OnBuy(Who, O);
	if (!Key.IsEmpty())
	{
		Toast(Who, Key, FName(UTF8_TO_TCHAR(O.Item.c_str())), O.Count);
	}
	return true;
}

FText AWowShopStall::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	Wow::Shop::Offer O;
	if (!V || !V->bNeedsEnabled || !Find(O))
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("n"), FText::AsNumber(O.Count));
	Args.Add(TEXT("item"), Str(UTF8_TO_TCHAR(O.Item.c_str())));
	Args.Add(TEXT("price"), FText::AsNumber(static_cast<int64>(O.Price)));
	if (O.bBuys)
	{
		// What the owner carries says whether it can sell (the server checks again).
		return FText::Format(Str(Wow::Shop::CanSell(V->KnownSheet(), O) ? TEXT("prompt.sell") : TEXT("prompt.sell_none")), Args);
	}
	// Known to be short of it: said before trying (the backend still decides).
	if (V->GetMoney() >= 0 && V->GetMoney() < O.Price)
	{
		Args.Add(TEXT("money"), FText::AsNumber(V->GetMoney()));
		return FText::Format(Str(TEXT("prompt.buy_poor")), Args);
	}
	return FText::Format(Str(TEXT("prompt.buy")), Args);
}

// ---- A carcass ---------------------------------------------------------------------------------

AWowCarcass::AWowCarcass()
{
	Reach = 200.f;
}

void AWowCarcass::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowCarcass, bButchered);
}

void AWowCarcass::Setup(const Wow::Hunt::AnimalDef& Def)
{
	Left.Emplace(Def);
	SourceId = FName(*(TEXT("carcass:") + FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower()));
	SetLifeSpan(LiesFor);
}

bool AWowCarcass::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	if (!HasAuthority() || !V || !Left.IsSet() || Left->Butchered() || V->AreSuppliesLocked() || !V->bNeedsEnabled)
	{
		return false;
	}
	const std::map<std::string, int> Before = V->GetSheet().Supplies;
	const int N = Left->Butcher(V->GetSheet());
	if (N <= 0)
	{
		return false;
	}
	bButchered = true;
	V->Changed();
	if (AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>())
	{
		if (!Mode->OnGathered(Who, SourceId, V->GameDay(), Before, V->GetSheet().Supplies))
		{
			return true;
		}
	}
	Toast(Who, TEXT("toast.butchered"), FName(UTF8_TO_TCHAR(Left->Def().MeatItem.c_str())), N);
	SetLifeSpan(5.f);
	return true;
}

FText AWowCarcass::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	return V && V->bNeedsEnabled && !bButchered ? Str(TEXT("prompt.butcher")) : FText::GetEmpty();
}

// ---- An escort post ------------------------------------------------------------------------------

bool AWowEscortPost::Find(Wow::Escort::Def& Out) const
{
	const FWowEscortRow* Row = Escorts && !Escort.IsNone() ? Escorts->FindRow<FWowEscortRow>(Escort, TEXT("WowEscorts"), false) : nullptr;
	if (!Row)
	{
		return false;
	}
	Out = Row->ToRules(Escort);
	return Wow::Escort::Valid(Out);
}

bool AWowEscortPost::Interact(AWowCharacter* Who)
{
	UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	Wow::Escort::Def D;
	if (!HasAuthority() || !V || !Mode || !V->bNeedsEnabled || !Find(D))
	{
		return false;
	}
	const FString Key = Mode->OnEscortStart(Who, D);
	if (!Key.IsEmpty())
	{
		Toast(Who, Key);
	}
	return true;
}

FText AWowEscortPost::Prompt(const AWowCharacter* Who) const
{
	const UWowVitalsComponent* V = Who ? Who->GetVitals() : nullptr;
	Wow::Escort::Def D;
	if (!V || !V->bNeedsEnabled || V->GetEscortProgress() >= 0.f || !Find(D))
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("n"), FText::AsNumber(static_cast<int64>(D.Pay)));
	return FText::Format(Str(TEXT("prompt.escort")), Args);
}
