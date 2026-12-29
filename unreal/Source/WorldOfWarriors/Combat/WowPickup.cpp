#include "Combat/WowPickup.h"

#include "Combat/WowWeaponComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowGunSet.h"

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
	ShowModel();
	OnItemChanged();
}

void AWowPickup::OnRep_Item()
{
	ShowModel();
	OnItemChanged();
}

void AWowPickup::ShowModel()
{
	const UWowGunSet* Set = GetNetMode() == NM_DedicatedServer || Body->GetStaticMesh() ? nullptr : UWowArmsComponent::GunSet();
	if (!Set)
	{
		return;
	}
	FName Key;
	const Wow::Loot::Kind Kind = static_cast<Wow::Loot::Kind>(Item.Kind);
	if (Kind == Wow::Loot::Kind::Gun)
	{
		Key = UWowWeaponComponent::ModelOf(Item.Weapon);
	}
	else
	{
		Key = Kind == Wow::Loot::Kind::Grenade ? FName("frag") : Kind == Wow::Loot::Kind::Smoke ? FName("smoke") : Kind == Wow::Loot::Kind::Flash ? FName("flash")
			: Kind == Wow::Loot::Kind::Bandage ? FName("bandage") : Kind == Wow::Loot::Kind::Syringe ? FName("injector") : Kind == Wow::Loot::Kind::Pills ? FName("bottle") : NAME_None;
	}
	const FWowGunLook* Look = Set->Guns.Find(Key);
	if (Look && Look->Whole)
	{
		Body->SetStaticMesh(Look->Whole);
		if (Kind == Wow::Loot::Kind::Gun)
		{
			// (It lies on its side.)
			SetActorRotation(FRotator(0.0, GetActorRotation().Yaw, 0.0).Quaternion() * FRotator(88.0, 0.0, 0.0).Quaternion());
		}
	}
}
