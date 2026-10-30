#include "Combat/WowPickup.h"

#include "Components/StaticMeshComponent.h"
#include "Net/UnrealNetwork.h"

AWowPickup::AWowPickup()
{
	bReplicates = true;
	Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Body"));
	Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	RootComponent = Body;
}

void AWowPickup::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPickup, Item);
}

void AWowPickup::SetItem(const FWowLootItem& In)
{
	Item = In;
	OnItemChanged();
}

void AWowPickup::OnRep_Item()
{
	OnItemChanged();
}
