// One Life mode job as a Data Table row (Content/Data/Jobs.csv, made by unreal/Tools/make_data.py
// from data/life/jobs.json). The row name is the job's id; the places are job points' names.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "Rules/WowJobs.h"

#include "WowJobRow.generated.h"

USTRUCT(BlueprintType)
struct WORLDOFWARRIORS_API FWowJobRow : public FTableRowBase
{
	GENERATED_BODY()

	// Where it is taken and where it is handed over (AWowJobPoint::Point).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Job")
	FName From;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Job")
	FName To;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Job")
	int32 Pay = 0;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Job")
	float Xp = 0.f;

	// In-game hours allowed.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Job")
	float Hours = 1.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Job")
	float WeightKg = 0.f;

	Wow::Jobs::Def ToRules(FName Id) const
	{
		Wow::Jobs::Def D;
		D.Id = TCHAR_TO_UTF8(*Id.ToString());
		D.From = TCHAR_TO_UTF8(*From.ToString());
		D.To = TCHAR_TO_UTF8(*To.ToString());
		D.Pay = Pay;
		D.Xp = Xp;
		D.Hours = Hours;
		D.WeightKg = WeightKg;
		return D;
	}
};
