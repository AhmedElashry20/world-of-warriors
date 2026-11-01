// One stall offer as a Data Table row (Content/Data/Shops.csv, made by unreal/Tools/make_data.py
// from data/life/shops.json). The row name is the offer's id.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "Rules/WowShop.h"

#include "WowShopRow.generated.h"

USTRUCT(BlueprintType)
struct WORLDOFWARRIORS_API FWowShopRow : public FTableRowBase
{
	GENERATED_BODY()

	// The shop's account name ("shop:<Shop>": backend migration 005).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Shop")
	FName Shop;

	// An item of the catalog ("item.bread" ...), also its display string's key.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Shop")
	FName Item;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Shop")
	int32 Count = 1;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Shop")
	int32 Price = 1;

	// The stall buys this from players (pays Price for Count) instead of selling it.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Shop")
	bool bBuys = false;

	Wow::Shop::Offer ToRules(FName Id) const
	{
		Wow::Shop::Offer O;
		O.Id = TCHAR_TO_UTF8(*Id.ToString());
		O.Shop = TCHAR_TO_UTF8(*Shop.ToString());
		O.Item = TCHAR_TO_UTF8(*Item.ToString());
		O.Count = Count;
		O.Price = Price;
		O.bBuys = bBuys;
		return O;
	}
};
