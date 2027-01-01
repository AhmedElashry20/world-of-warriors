#include "Player/WowOutfit.h"

#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/Texture2D.h"
#include "Game/WowGameState.h"
#include "Materials/Material.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Online/WowStore.h"
#include "UObject/GCObject.h"
#include "UObject/Package.h"
#include "WorldOfWarriors.h"

using Choice = Wow::Store::Wardrobe::Choice;

namespace
{
	// A garment: the body's material slot, the wardrobe's, how bright its own map is by half (the maps' median)
	// and how many times a print, a city's print, goes over it.
	struct FGarment
	{
		FName Slot;
		const char* Of;
		float Middle;
		float Print;
		float CityPrint;
	};
	const TArray<FGarment>& Garments()
	{
		static const TArray<FGarment> All = {{FName("Mark_Kitel_1"), "top", 0.196f, 2.f, 5.f}, {FName("Mark_Pants_1"), "pants", 0.205f, 2.f, 5.f}, {FName("Mark_Boots_2"), "shoes", 0.24f, 2.f, 2.f},
			{FName("Mark_Helmet1"), "head", 0.191f, 6.f, 6.f}, {FName("Mark_HeadMasked"), "face", 0.294f, 5.f, 5.f}};
		return All;
	}
	constexpr float GunLift = 2.6f;   // (a paint over the weapons' dark maps: outfits.gd's GUN_LIFT)

	// The materials made, by what they were made of and the choice; kept as long as the game runs.
	struct FMade : public FGCObject
	{
		TMap<FString, TObjectPtr<UMaterialInstanceDynamic>> All;
		TMap<FString, TObjectPtr<UTexture2D>> Prints;
		virtual void AddReferencedObjects(FReferenceCollector& Collector) override
		{
			Collector.AddReferencedObjects(All);
			Collector.AddReferencedObjects(Prints);
		}
		virtual FString GetReferencerName() const override { return TEXT("WowOutfit"); }
	};
	FMade& Made()
	{
		static FMade* Kept = new FMade();   // (never torn down: the engine's own lists are gone by then)
		return *Kept;
	}

	UTexture2D* Print(const FString& Name)
	{
		TObjectPtr<UTexture2D>& P = Made().Prints.FindOrAdd(Name);
		if (!P)
		{
			P = LoadObject<UTexture2D>(nullptr, *FString::Printf(TEXT("/Game/Wardrobe/T_%s.T_%s"), *Name, *Name), nullptr, LOAD_NoWarn | LOAD_Quiet);
			UE_CLOG(!P, LogWow, Warning, TEXT("The wardrobe has no print %s (Tools/import_wardrobe.py)"), *Name);
		}
		return P;
	}

	UMaterialInstanceDynamic* Make(UMaterialInterface* Was, const FString& Key, TFunctionRef<void(UMaterialInstanceDynamic&)> Set)
	{
		TObjectPtr<UMaterialInstanceDynamic>& M = Made().All.FindOrAdd(Was->GetPathName() + TEXT("|") + Key);
		if (!M)
		{
			M = UMaterialInstanceDynamic::Create(Was, GetTransientPackage());
			Set(*M);
		}
		return M;
	}

	FString CityOf(const Choice& C)
	{
		return UTF8_TO_TCHAR(C.City.c_str());
	}

	// The four as they are written (the shader takes them so).
	void Stops(UMaterialInstanceDynamic& M, const Choice& C)
	{
		static const FName Names[] = {FName("Wear0"), FName("Wear1"), FName("Wear2"), FName("Wear3")};
		for (int32 I = 0; I < 4; ++I)
		{
			const FColor S(static_cast<uint8>(C.Stops[I] >> 16), static_cast<uint8>(C.Stops[I] >> 8), static_cast<uint8>(C.Stops[I]));
			M.SetVectorParameterValue(Names[I], FLinearColor(S.R / 255.f, S.G / 255.f, S.B / 255.f));
		}
	}

	// A cloth in a choice's colours and print. `Middle`: how bright its own map is by half; `Times`, `CityTimes`:
	// how many of a print's squares lie across its picture.
	void Dye(UMaterialInstanceDynamic& M, const Choice& C, float Middle, float Times, float CityTimes)
	{
		const bool bCity = C.Print == "city", bWoven = C.Print == "woven";
		M.SetScalarParameterValue(TEXT("WearKind"), bWoven ? 3.f : C.Print == "plain" ? 1.f : 2.f);
		M.SetScalarParameterValue(TEXT("WearMiddle"), Middle);
		M.SetScalarParameterValue(TEXT("WearTimes"), bCity ? CityTimes : Times);
		Stops(M, C);
		if (UTexture2D* P = Print(bCity ? TEXT("Cloth_") + CityOf(C) : bWoven ? TEXT("Cloth_woven") : TEXT("Blobs")))
		{
			M.SetTextureParameterValue(TEXT("WearPrint"), P);
		}
	}
}

FLinearColor WowOutfit::Colour(unsigned Hex)
{
	return FLinearColor::FromSRGBColor(FColor(static_cast<uint8>(Hex >> 16), static_cast<uint8>(Hex >> 8), static_cast<uint8>(Hex)));
}

Wow::Store::Outfit WowOutfit::Of(const AWowPlayerState* PS)
{
	return PS ? UWowStore::Wardrobe().Unpack(std::vector<unsigned char>(PS->Outfit.GetData(), PS->Outfit.GetData() + PS->Outfit.Num())) : Wow::Store::Outfit();
}

TArray<uint8> WowOutfit::ToWire(const Wow::Store::Outfit& O)
{
	if (O.empty())
	{
		return {};
	}
	const std::vector<unsigned char> All = UWowStore::Wardrobe().Pack(O);
	return TArray<uint8>(All.data(), static_cast<int32>(All.size()));
}

TArray<uint8> WowOutfit::Clean(const TArray<uint8>& Wire)
{
	const int32 N = FMath::Min(Wire.Num(), 16);
	return ToWire(UWowStore::Wardrobe().Unpack(std::vector<unsigned char>(Wire.GetData(), Wire.GetData() + N)));
}

const Choice* WowOutfit::ChoiceOf(const Wow::Store::Outfit& O, const char* Slot)
{
	const auto Has = O.find(Slot);
	const Choice* C = Has != O.end() ? UWowStore::Wardrobe().Find(Slot, Has->second) : nullptr;
	return C && C->Stops.size() == 4 && !C->bBody ? C : nullptr;
}

void WowOutfit::Dress(USkeletalMeshComponent* Body, const Wow::Store::Outfit& O, TFunctionRef<UMaterialInterface*(FName)> AsIssued)
{
	const USkeletalMesh* Mesh = Body ? Body->GetSkeletalMeshAsset() : nullptr;
	if (!Mesh)
	{
		return;
	}
	for (const FGarment& G : Garments())
	{
		const int32 I = Body->GetMaterialIndex(G.Slot);
		if (I == INDEX_NONE)
		{
			continue;
		}
		const Choice* C = ChoiceOf(O, G.Of);
		UMaterialInterface* Own = Mesh->GetMaterials().IsValidIndex(I) ? Mesh->GetMaterials()[I].MaterialInterface : nullptr;
		if (!C || !Own)
		{
			Body->SetMaterial(I, AsIssued(G.Slot));
			continue;
		}
		Body->SetMaterial(I, Make(Own, FString::Printf(TEXT("%s/%s"), UTF8_TO_TCHAR(G.Of), UTF8_TO_TCHAR(C->Name.c_str())), [&](UMaterialInstanceDynamic& M) {
			Dye(M, *C, G.Middle, G.Print, G.CityPrint);
			M.SetScalarParameterValue(TEXT("WearSkin"), G.Slot == FName("Mark_HeadMasked") ? 1.f : 0.f);
		}));
	}
}

void WowOutfit::Paint(UPrimitiveComponent* Gun, const Choice* C)
{
	static const FName Master("M_Weapon");
	for (int32 I = 0; Gun && I < Gun->GetNumMaterials(); ++I)
	{
		UMaterialInterface* Now = Gun->GetMaterial(I);
		// (Painted before: what it was made of.)
		const UMaterialInstanceDynamic* Painted = Cast<UMaterialInstanceDynamic>(Now);
		UMaterialInterface* Own = Painted ? Painted->Parent.Get() : Now;
		if (!Own || !Own->GetMaterial() || Own->GetMaterial()->GetFName() != Master)
		{
			continue;   // (glass, a glowing dot)
		}
		UMaterialInterface* New = !C ? Own : Make(Own, UTF8_TO_TCHAR(C->Name.c_str()), [C](UMaterialInstanceDynamic& M) {
			UTexture2D* Pattern = C->City.empty() ? nullptr : Print(TEXT("Gun_") + CityOf(*C));
			M.SetScalarParameterValue(TEXT("PaintKind"), Pattern ? 2.f : 1.f);
			const FLinearColor P = Colour(C->Stops[2]);
			M.SetVectorParameterValue(TEXT("PaintColour"), FLinearColor(FMath::Min(1.f, P.R * GunLift), FMath::Min(1.f, P.G * GunLift), FMath::Min(1.f, P.B * GunLift)));
			if (Pattern)
			{
				M.SetTextureParameterValue(TEXT("PaintMap"), Pattern);
			}
		});
		if (New != Now)
		{
			Gun->SetMaterial(I, New);
		}
	}
}

void WowOutfit::Sleeves(USkeletalMeshComponent* Arms, const Choice* C)
{
	for (int32 I = 0; Arms && I < Arms->GetNumMaterials(); ++I)
	{
		UMaterialInterface* Now = Arms->GetMaterial(I);
		const UMaterialInstanceDynamic* Dyed = Cast<UMaterialInstanceDynamic>(Now);
		UMaterialInterface* Own = Dyed ? Dyed->Parent.Get() : Now;
		if (!Own || !Own->GetMaterial() || Own->GetMaterial()->GetFName() != FName("M_ViewArms"))
		{
			continue;
		}
		Arms->SetMaterial(I, !C ? Own : Make(Own, UTF8_TO_TCHAR(C->Name.c_str()), [C](UMaterialInstanceDynamic& M) {
			// (As large on his sleeve as on the shirt others see: the arms' picture is 0.72 m across, the shirt's 1.68.)
			Dye(M, *C, 0.337f, 0.86f, 2.14f);
		}));
	}
}

void WowOutfit::Chute(UMaterialInstanceDynamic* Cloth, const Choice* C)
{
	if (!Cloth)
	{
		return;
	}
	Cloth->SetScalarParameterValue(TEXT("Own"), C ? 1.f : 0.f);
	if (!C)
	{
		return;
	}
	static const FName Names[] = {FName("Dye0"), FName("Dye1"), FName("Dye2"), FName("Dye3")};
	for (int32 I = 0; I < 4; ++I)
	{
		Cloth->SetVectorParameterValue(Names[I], Colour(C->Stops[I]));
	}
	static const std::string Figures[] = {"", "chevron", "diamond", "check", "arcade"};
	int32 Figure = 0;
	for (int32 I = 1; I < UE_ARRAY_COUNT(Figures); ++I)
	{
		Figure = C->Figure == Figures[I] ? I : Figure;
	}
	const int32 N = FMath::Min(static_cast<int32>(C->Turns.size()), 9);
	float T[9] = {};
	for (int32 I = 0; I < N; ++I)
	{
		T[I] = static_cast<float>(C->Turns[I] - '0');
	}
	Cloth->SetVectorParameterValue(TEXT("Turns0"), FLinearColor(T[0], T[1], T[2]));
	Cloth->SetVectorParameterValue(TEXT("Turns1"), FLinearColor(T[3], T[4], T[5]));
	Cloth->SetVectorParameterValue(TEXT("Turns2"), FLinearColor(T[6], T[7], T[8]));
	Cloth->SetVectorParameterValue(TEXT("Lay"), FLinearColor(static_cast<float>(Figure), static_cast<float>(C->Slope), static_cast<float>(FMath::Max(1, N)), 0.f));
}

UMaterialInterface* WowOutfit::Shemagh(UMaterialInterface* Was, const Choice& C)
{
	return !Was ? nullptr : Make(Was, UTF8_TO_TCHAR(C.Name.c_str()), [&C](UMaterialInstanceDynamic& M) {
		// (A cloth of one colour: its threads nearly as its ground.)
		const bool bWoven = C.Print == "woven";
		M.SetVectorParameterValue(TEXT("Thread"), Colour(C.Stops[bWoven ? 0 : 1]));
		M.SetVectorParameterValue(TEXT("Plain"), Colour(C.Stops[bWoven ? 3 : 2]) * (bWoven ? 0.72f : 1.f));
	});
}
