// One kind of game animal as a Data Table row (Content/Data/Animals.csv, made by
// unreal/Tools/make_data.py from data/life/animals.json). The row name is its id.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "Rules/WowHunt.h"

#include "WowAnimalRow.generated.h"

USTRUCT(BlueprintType)
struct WORLDOFWARRIORS_API FWowAnimalRow : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Animal") float Health = 60.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Animal") float WalkSpeed = 1.2f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Animal") float RunSpeed = 11.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Senses") float SenseRange = 45.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Senses") float CrouchSense = 0.55f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Senses") float ProneSense = 0.3f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Senses") float HearShot = 150.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Senses") float FleeSeconds = 8.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Animal") float Roam = 40.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Body") float BodyHeight = 0.8f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Body") float BodyLength = 1.1f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Body") float BodyRadius = 0.28f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Body") float HeadForward = 0.7f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Body") float HeadHeight = 1.1f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Body") float HeadRadius = 0.13f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Carcass") FName MeatItem = FName(TEXT("item.meat_raw"));
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Carcass") int32 Meat = 3;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Animal") float RespawnSeconds = 600.f;

	Wow::Hunt::AnimalDef ToRules(FName Id) const
	{
		Wow::Hunt::AnimalDef D;
		D.Id = TCHAR_TO_UTF8(*Id.ToString());
		D.Health = Health;
		D.WalkSpeed = WalkSpeed;
		D.RunSpeed = RunSpeed;
		D.SenseRange = SenseRange;
		D.CrouchSense = CrouchSense;
		D.ProneSense = ProneSense;
		D.HearShot = HearShot;
		D.FleeSeconds = FleeSeconds;
		D.Roam = Roam;
		D.BodyHeight = BodyHeight;
		D.BodyLength = BodyLength;
		D.BodyRadius = BodyRadius;
		D.HeadForward = HeadForward;
		D.HeadHeight = HeadHeight;
		D.HeadRadius = HeadRadius;
		D.MeatItem = TCHAR_TO_UTF8(*MeatItem.ToString());
		D.Meat = Meat;
		D.RespawnSeconds = RespawnSeconds;
		return D;
	}
};
