#include "Combat/WowPickup.h"

#include "Combat/WowLootSubsystem.h"
#include "Components/StaticMeshComponent.h"
#include "Data/WowWeaponRow.h"
#include "Engine/DataTable.h"
#include "Engine/StaticMesh.h"
#include "Internationalization/StringTableRegistry.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookSet.h"
#include "World/WowOpSet.h"

namespace
{
	// Drawn this far (cm), and its ring, which shows it is there before one can tell what it is.
	constexpr float SeenTo = 7000.f;
	constexpr float RingTo = 5500.f;
	const FVector4 GunHue(1.0, 0.70, 0.26, 1.0);
	const FVector4 ThingHue(0.62, 0.72, 0.82, 1.0);
	const FVector4 BestHue(0.62, 0.36, 1.0, 1.0);   // (the strongest armour)

	FText Said(const FString& Key)
	{
		return FText::FromStringTable(TEXT("WowStrings"), Key);
	}

	const TCHAR* KeyOf(Wow::Loot::Kind K)
	{
		switch (K)
		{
		case Wow::Loot::Kind::Ammo: return TEXT("item.ammo");
		case Wow::Loot::Kind::Vest: return TEXT("item.vest");
		case Wow::Loot::Kind::Helmet: return TEXT("item.helmet");
		case Wow::Loot::Kind::Bandage: return TEXT("item.bandages");
		case Wow::Loot::Kind::Kit: return TEXT("item.medkit");
		case Wow::Loot::Kind::Grenade: return TEXT("item.frag");
		case Wow::Loot::Kind::Smoke: return TEXT("item.smoke");
		case Wow::Loot::Kind::Flash: return TEXT("item.flash");
		case Wow::Loot::Kind::Backpack: return TEXT("item.backpack");
		case Wow::Loot::Kind::Syringe: return TEXT("item.syringe");
		case Wow::Loot::Kind::Pills: return TEXT("item.pills");
		default: return TEXT("item.crate");
		}
	}

	bool HasLevels(Wow::Loot::Kind K)
	{
		return K == Wow::Loot::Kind::Vest || K == Wow::Loot::Kind::Helmet || K == Wow::Loot::Kind::Backpack;
	}
}

AWowPickup::AWowPickup()
{
	bReplicates = true;
	// (Hundreds lie about a city, still until somebody takes one: told once to whoever is near enough
	// to see it, and nothing to tick.)
	NetDormancy = DORM_DormantAll;
	PrimaryActorTick.bCanEverTick = false;
	SetNetCullDistanceSquared(FMath::Square(12000.f));
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Place"));
	Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Body"));
	Ring = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Ring"));
	for (UStaticMeshComponent* C : {Body, Ring})
	{
		C->SetupAttachment(RootComponent);
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C->SetCanEverAffectNavigation(false);
		C->SetReceivesDecals(false);
	}
	Body->SetCullDistance(SeenTo);
	Ring->SetCullDistance(RingTo);
	Ring->SetCastShadow(false);
}

void AWowPickup::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPickup, Item);
}

void AWowPickup::BeginPlay()
{
	Super::BeginPlay();
	Show();
}

void AWowPickup::SetItem(const FWowLootItem& In)
{
	Item = In;
	FlushNetDormancy();
	Show();
	OnItemChanged();
}

void AWowPickup::OnRep_Item()
{
	Show();
	OnItemChanged();
}

UStaticMesh* AWowPickup::Model(bool& bGun) const
{
	const Wow::Loot::Kind K = static_cast<Wow::Loot::Kind>(Item.Kind);
	bGun = K == Wow::Loot::Kind::Gun;
	if (bGun)
	{
		const UWowLookSet* Look = GetDefault<UWowLookSettings>()->LookSet.LoadSynchronous();
		static const TSoftObjectPtr<UDataTable> Table(FSoftObjectPath(TEXT("/Game/Data/DT_Weapons.DT_Weapons")));
		const UDataTable* Rows = Table.LoadSynchronous();
		const FWowWeaponRow* Row = Rows ? Rows->FindRow<FWowWeaponRow>(Item.Weapon, TEXT("WowPickup"), false) : nullptr;
		// (As the hands hold it: UWowWeaponComponent::HeldHold.)
		const FString Kind = Row ? Row->Category : Item.Weapon.ToString();
		const FName Hold = Kind == TEXT("pistol") ? FName("pistol") : Kind == TEXT("shotgun") ? FName("shotgun")
			: Kind == TEXT("dmr") || Kind == TEXT("sniper") ? FName("marksman") : FName("rifle");
		UStaticMesh* const* M = Look ? Look->Guns.Find(Hold) : nullptr;
		return M ? *M : nullptr;
	}
	const UWowOpSet* Set = UWowOpSet::Get();
	if (!Set)
	{
		return nullptr;
	}
	const int32 Level = FMath::Clamp(Item.Level, 1, 3);
	switch (K)
	{
	case Wow::Loot::Kind::Ammo: return Set->Mesh(TEXT("loot_ammo"));
	case Wow::Loot::Kind::Vest: return Set->Mesh(*FString::Printf(TEXT("loot_vest_%d"), Level));
	case Wow::Loot::Kind::Helmet: return Set->Mesh(*FString::Printf(TEXT("loot_helmet_%d"), Level));
	case Wow::Loot::Kind::Backpack: return Set->Mesh(*FString::Printf(TEXT("loot_backpack_%d"), Level));
	case Wow::Loot::Kind::Bandage: return Set->Mesh(TEXT("loot_bandage"));
	case Wow::Loot::Kind::Kit: return Set->Mesh(TEXT("loot_kit"));
	case Wow::Loot::Kind::Grenade: return Set->Mesh(TEXT("loot_grenade"));
	case Wow::Loot::Kind::Smoke: return Set->Mesh(TEXT("loot_smoke"));
	case Wow::Loot::Kind::Flash: return Set->Mesh(TEXT("loot_flash"));
	case Wow::Loot::Kind::Syringe: return Set->Mesh(TEXT("loot_syringe"));
	case Wow::Loot::Kind::Pills: return Set->Mesh(TEXT("loot_pills"));
	default: return nullptr;
	}
}

void AWowPickup::Show()
{
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	bool bGun = false;
	UStaticMesh* M = Model(bGun);
	Body->SetStaticMesh(M);
	if (M)
	{
		// A gun on its side, its middle over the place; the rest as they stand.
		const FBoxSphereBounds B = M->GetBounds();
		const FQuat Lies = bGun ? FQuat(FRotator(90.0, 0.0, 0.0)) : FQuat::Identity;
		const FVector Middle = Lies.RotateVector(B.Origin);
		Body->SetRelativeLocationAndRotation(bGun ? FVector(-Middle.X, -Middle.Y, B.BoxExtent.X - Middle.Z + 0.5) : FVector::ZeroVector, Lies);
	}
	const UWowOpSet* Set = UWowOpSet::Get();
	Ring->SetStaticMesh(Set ? Set->Mesh(TEXT("ring")) : nullptr);
	Ring->SetRelativeLocation(FVector(0.0, 0.0, 1.5));
	const bool bBest = HasLevels(static_cast<Wow::Loot::Kind>(Item.Kind)) && Item.Level >= 3;
	Ring->SetCustomPrimitiveDataVector4(0, bGun ? GunHue : (bBest ? BestHue : ThingHue));
	Ring->SetRelativeScale3D(FVector(bGun ? 0.95 : 0.7));
}

FText AWowPickup::Label() const
{
	const Wow::Loot::Kind K = static_cast<Wow::Loot::Kind>(Item.Kind);
	if (K == Wow::Loot::Kind::Gun)
	{
		return Said(TEXT("weapon.") + Item.Weapon.ToString());
	}
	const FText Name = Said(KeyOf(K));
	if (!HasLevels(K))
	{
		return Name;
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("n"), FText::AsNumber(FMath::Clamp(Item.Level, 1, 3)));
	return FText::Format(INVTEXT("{0} ({1})"), Name, FText::Format(Said(TEXT("item.level")), Args));
}

FText AWowPickup::PromptFor(const AWowCharacter* Soldier)
{
	if (!Soldier || !Soldier->IsAlive() || Wow::Drop::InAir(Soldier->DropPhase()))
	{
		return FText::GetEmpty();
	}
	const AWowPickup* P = UWowLootSubsystem::AtFeet(Soldier->GetWorld(), Soldier->GetActorLocation() - FVector(0.0, 0.0, Soldier->GetSimpleCollisionHalfHeight()));
	if (!P)
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("key"), FText::GetEmpty());  // (the HUD draws the key beside it)
	Args.Add(TEXT("w"), P->Label());
	return FText::TrimPrecedingAndTrailing(FText::Format(Said(TEXT("range.pickup")), Args));
}
