#include "Combat/WowPickup.h"

#include "Combat/WowKitSet.h"
#include "Combat/WowLootSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Data/WowWeaponRow.h"
#include "Engine/DataTable.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Internationalization/StringTableRegistry.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowLookSet.h"

// The weapons' own models, whole, where the game has them.
#if __has_include("Player/WowGunSet.h")
#include "Player/WowArmsComponent.h"
#include "Player/WowGunSet.h"
#define WOW_GUNS 1
#else
#define WOW_GUNS 0
#endif

using Wow::Loot::Kind;

namespace
{
	// Past this many times its size nobody could tell what it is: not drawn (cm).
	constexpr float SeenPer = 170.f;
	constexpr float SeenLeast = 2500.f;
	constexpr float SeenMost = 9000.f;
	// Which custom number of the kit's material is the sheen (Tools/import_kit.py).
	constexpr int32 NearData = 0;

	FName ModelName(const FWowLootItem& I)
	{
		const int32 Level = FMath::Clamp(I.Level, 1, 3);
		switch (static_cast<Kind>(I.Kind))
		{
		case Kind::Vest: return FName(*FString::Printf(TEXT("loot_vest_%d"), Level));
		case Kind::Helmet: return FName(*FString::Printf(TEXT("loot_helmet_%d"), Level));
		case Kind::Backpack: return FName(*FString::Printf(TEXT("loot_backpack_%d"), Level));
		case Kind::Ammo:
		{
			static const FName Boxes[] = {FName("loot_ammo_rifle"), FName("loot_ammo_marksman"), FName("loot_ammo_shotgun"), FName("loot_ammo_pistol")};
			return Boxes[FMath::Clamp(I.Level, 1, 4) - 1];
		}
		case Kind::Bandage: return FName("loot_bandage");
		case Kind::Kit: return FName("loot_kit");
		case Kind::Syringe: return FName("loot_syringe");
		case Kind::Pills: return FName("loot_pills");
		case Kind::Grenade: return FName("loot_grenade");
		case Kind::Smoke: return FName("loot_smoke");
		case Kind::Flash: return FName("loot_flash");
		default: return NAME_None;
		}
	}

	const FWowWeaponRow* RowOf(FName Weapon)
	{
		const UDataTable* Table = LoadObject<UDataTable>(nullptr, TEXT("/Game/Data/DT_Weapons.DT_Weapons"), nullptr, LOAD_NoWarn | LOAD_Quiet);
		return Table ? Table->FindRow<FWowWeaponRow>(Weapon, TEXT("WowPickup"), false) : nullptr;
	}

	UStaticMesh* GunModel(FName Weapon)
	{
#if WOW_GUNS
		if (const UWowGunSet* Guns = UWowArmsComponent::GunSet())
		{
			const FWowGunLook* Look = Guns->Guns.Find(UWowWeaponComponent::ModelOf(Weapon));
			if (Look && Look->Whole)
			{
				return Look->Whole;
			}
		}
#endif
		const UWowLookSet* Set = GetDefault<UWowLookSettings>()->LookSet.LoadSynchronous();
		if (!Set)
		{
			return nullptr;
		}
		const FWowWeaponRow* Row = RowOf(Weapon);
		const FString Sort = Row ? Row->Category : Weapon.ToString();
		const FName Hold = Sort == TEXT("pistol") ? FName("pistol") : Sort == TEXT("shotgun") ? FName("shotgun") : Sort == TEXT("dmr") || Sort == TEXT("sniper") ? FName("marksman") : FName("rifle");
		UStaticMesh* const* M = Set->Guns.Find(Hold);
		return M ? *M : nullptr;
	}

	const TCHAR* NameKey(Kind K)
	{
		switch (K)
		{
		case Kind::Ammo: return TEXT("item.ammo");
		case Kind::Vest: return TEXT("item.vest");
		case Kind::Helmet: return TEXT("item.helmet");
		case Kind::Bandage: return TEXT("item.bandages");
		case Kind::Kit: return TEXT("item.medkit");
		case Kind::Grenade: return TEXT("item.frag");
		case Kind::Smoke: return TEXT("item.smoke");
		case Kind::Flash: return TEXT("item.flash");
		case Kind::Backpack: return TEXT("item.backpack");
		case Kind::Syringe: return TEXT("item.syringe");
		case Kind::Pills: return TEXT("item.pills");
		default: return nullptr;
		}
	}
}

AWowPickup::AWowPickup()
{
	bReplicates = true;
	// (Hundreds lie about a city, still until somebody takes one: nothing to send, nor to tick.)
	NetDormancy = DORM_DormantAll;
	PrimaryActorTick.bCanEverTick = false;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Place"));
	Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Body"));
	Body->SetupAttachment(RootComponent);
	Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Body->SetGenerateOverlapEvents(false);
	Body->SetCanEverAffectNavigation(false);
	// (It lies still: the shadows and the light keep what they know of it.)
	Body->bUseAttachParentBound = false;
}

void AWowPickup::BeginPlay()
{
	Super::BeginPlay();
	if (UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>())
	{
		Loot->Add(this);
	}
	if (!HasAuthority())
	{
		ShowModel();  // (the server's shows once it is told what it is: SetItem)
	}
}

void AWowPickup::EndPlay(const EEndPlayReason::Type Reason)
{
	if (UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>())
	{
		Loot->Remove(this);
	}
	Super::EndPlay(Reason);
}

void AWowPickup::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPickup, Item);
	DOREPLIFETIME(AWowPickup, bLeans);
}

void AWowPickup::SetItem(const FWowLootItem& In)
{
	Item = In;
	if (static_cast<Kind>(Item.Kind) == Kind::Ammo)
	{
		// (The box is any gun's; most of them are the rifles'.)
		static const int32 Boxes[] = {1, 1, 1, 2, 2, 3, 4};
		Item.Level = Boxes[GetTypeHash(GetActorLocation().GridSnap(10.0)) % UE_ARRAY_COUNT(Boxes)];
	}
	FlushNetDormancy();
	ShowModel();
	OnItemChanged();
}

void AWowPickup::OnRep_Item()
{
	ShowModel();
	OnItemChanged();
}

FVector AWowPickup::SizeOf(const FWowLootItem& Item)
{
	switch (static_cast<Kind>(Item.Kind))
	{
	case Kind::Gun: return FVector(46.0, 12.0, 7.0);
	case Kind::Vest: return FVector(27.0, 24.0, 12.0);
	case Kind::Backpack: return FVector(30.0, 20.0, 22.0);
	case Kind::Helmet: return FVector(15.0, 13.0, 18.0);
	case Kind::Ammo: return FVector(16.0, 13.0, 18.0);
	case Kind::Kit: return FVector(11.0, 8.0, 7.0);
	default: return FVector(8.0, 6.0, 7.0);
	}
}

FText AWowPickup::Name() const
{
	const FName Table(TEXT("WowStrings"));
	const Kind K = static_cast<Kind>(Item.Kind);
	if (K == Kind::Gun)
	{
		const FWowWeaponRow* Row = RowOf(Item.Weapon);
		return Row ? FText::FromStringTable(Table, Row->NameKey) : FText::GetEmpty();
	}
	const TCHAR* Key = NameKey(K);
	if (!Key)
	{
		return FText::GetEmpty();
	}
	const FText What = FText::FromStringTable(Table, Key);
	if (K == Kind::Vest || K == Kind::Helmet || K == Kind::Backpack)
	{
		FFormatNamedArguments Args;
		Args.Add(TEXT("n"), FText::AsNumber(Item.Level));
		return FText::Format(INVTEXT("{0} · {1}"), What, FText::Format(FText::FromStringTable(Table, TEXT("item.level")), Args));
	}
	return Item.Count > 1 ? FText::Format(INVTEXT("{0} × {1}"), What, FText::AsNumber(Item.Count)) : What;
}

void AWowPickup::ShowModel()
{
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	const UWowKitSet* Set = UWowKitSettings::Load();
	const bool bGun = static_cast<Kind>(Item.Kind) == Kind::Gun;
	UStaticMesh* Model = bGun ? GunModel(Item.Weapon) : Set ? Set->Thing(ModelName(Item)) : nullptr;
	if (!Model)
	{
		return;
	}
	Body->SetStaticMesh(Model);
	const FBoxSphereBounds Size = Model->GetBounds();
	// The mesh as it lies, its lowest point on the ground.
	FQuat Lies = FQuat::Identity;
	if (bGun)
	{
		// Which way it is long; its grip's end is nearer to where its model begins, the muzzle is the other.
		const bool bAlongX = Size.BoxExtent.X > Size.BoxExtent.Y;
		const double Sign = (bAlongX ? Size.Origin.X : Size.Origin.Y) < 0.0 ? -1.0 : 1.0;
		const FVector Barrel = (bAlongX ? FVector(1.0, 0.0, 0.0) : FVector(0.0, 1.0, 0.0)) * Sign;
		const FQuat Held = FRotationMatrix::MakeFromXZ(Barrel, FVector::UpVector).ToQuat();
		const bool bOther = (GetTypeHash(GetActorLocation().GridSnap(10.0)) & 1) != 0;
		// Leant: its butt on the ground, its muzzle on the wall ahead. Lying: on one side or the other,
		// the magazine and the grip holding it a little off the flat.
		const FVector To = bLeans ? FVector(0.26, 0.0, 1.0).GetSafeNormal() : FVector(1.0, 0.0, 0.035).GetSafeNormal();
		const FVector Top = bLeans ? FVector(1.0, bOther ? 0.5 : -0.5, 0.0).GetSafeNormal() : FVector(0.0, bOther ? 1.0 : -1.0, 0.10).GetSafeNormal();
		Lies = FRotationMatrix::MakeFromXZ(To, Top).ToQuat() * Held.Inverse();
	}
	double Lowest = TNumericLimits<double>::Max();
	for (int32 I = 0; I < 8; ++I)
	{
		const FVector Corner = Size.Origin + FVector(I & 1 ? 1.0 : -1.0, I & 2 ? 1.0 : -1.0, I & 4 ? 1.0 : -1.0) * Size.BoxExtent;
		Lowest = FMath::Min(Lowest, Lies.RotateVector(Corner).Z);
	}
	// (A gun leant stands on a corner of its butt, not of the box round it.)
	const FVector Middle = Lies.RotateVector(Size.Origin);
	Body->SetRelativeTransform(FTransform(Lies, FVector(-Middle.X, -Middle.Y, -Lowest - (bGun ? (bLeans ? 3.5 : 0.8) : 0.2))));
	const float Reach = FMath::Clamp(static_cast<float>(Size.SphereRadius) * SeenPer, SeenLeast, SeenMost);
	Body->SetCullDistance(Reach);
	// (Small things throw no shadow worth its cost from far off.)
	Body->SetCastShadow(true);
	Body->bAffectDistanceFieldLighting = false;
	Body->bAffectDynamicIndirectLighting = false;
}

void AWowPickup::SetNear(bool bOn)
{
	Body->SetCustomPrimitiveDataFloat(NearData, bOn ? 1.f : 0.f);
	if (static_cast<Kind>(Item.Kind) == Kind::Gun)
	{
		const UWowKitSet* Set = UWowKitSettings::Load();
		Body->SetOverlayMaterial(bOn && Set ? Set->Sheen : nullptr);
	}
}
