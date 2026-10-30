// One caravan escort as a Data Table row (Content/Data/Escorts.csv, made by
// unreal/Tools/make_data.py from data/life/escorts.json). The row name is its id.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "Rules/WowEscort.h"

#include "WowEscortRow.generated.h"

USTRUCT(BlueprintType)
struct WORLDOFWARRIORS_API FWowEscortRow : public FTableRowBase
{
	GENERATED_BODY()

	// The AWowCaravanRoute it follows (its Route name).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Escort") FName Route;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Escort") int32 Pay = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Escort") float Xp = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Caravan") float Speed = 1.6f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Caravan") float Health = 400.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Raid") int32 Waves = 2;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Raid") int32 RaidersPerWave = 3;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Raid") float RaidRange = 6.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Raid") float RaidDamagePerSec = 4.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Escort") float Leash = 35.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Escort") float LeashSeconds = 45.f;

	Wow::Escort::Def ToRules(FName Id) const
	{
		Wow::Escort::Def D;
		D.Id = TCHAR_TO_UTF8(*Id.ToString());
		D.Route = TCHAR_TO_UTF8(*Route.ToString());
		D.Pay = Pay;
		D.Xp = Xp;
		D.Speed = Speed;
		D.Health = Health;
		D.Waves = Waves;
		D.RaidersPerWave = RaidersPerWave;
		D.RaidRange = RaidRange;
		D.RaidDamagePerSec = RaidDamagePerSec;
		D.Leash = Leash;
		D.LeashSeconds = LeashSeconds;
		return D;
	}
};
