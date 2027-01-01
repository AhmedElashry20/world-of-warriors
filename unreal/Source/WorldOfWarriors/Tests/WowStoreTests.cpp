// The store in the main menu: what a match gives, a look tried on, bought for stars, worn and kept; what costs
// elite is not sold; each of its sides pictured. Tools/store_test.sh runs it, with a store's file of its own
// (-WowStore=Test), so that what the player has is never touched.
//   WorldOfWarriors.Store.Page   the pictures are Saved/Screenshots/*/Store_<side>.png
//   WorldOfWarriors.Store.Cards  every look photographed on the soldier for its card: Saved/Cards/*.png, then
//                                Tools/wardrobe_cards.py photos and Tools/import_wardrobe.py.
//   WorldOfWarriors.Store.Match  a match played in what he wears: his own sleeves and weapon, his body as the
//                                others see it, and the bots' clothes: Store_own.png, Store_seen*.png

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Components/SceneCaptureComponent2D.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/SpotLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/SceneCapture2D.h"
#include "Engine/StaticMesh.h"
#include "Engine/TextureRenderTarget2D.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "ImageUtils.h"
#include "Kismet/KismetRenderingLibrary.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Online/WowStore.h"
#include "Player/WowCharacter.h"
#include "Player/WowFaceComponent.h"
#include "Player/WowLookComponent.h"
#include "Player/WowOutfit.h"
#include "Player/WowPlayerController.h"
#include "ShaderCompiler.h"
#include "UI/WowShell.h"
#include "UI/WowUiSubsystem.h"
#include "UnrealClient.h"
#include "UObject/StrongObjectPtr.h"
#include "World/WowOpSet.h"

namespace
{
	void Hit(const FKey& K)
	{
		const uint32* Code = nullptr;
		const uint32* Letter = nullptr;
		FInputKeyManager::Get().GetCodesFromKey(K, Code, Letter);
		const FKeyEvent E(K, FModifierKeysState(), FSlateApplication::Get().GetUserIndexForKeyboard(), false, Letter ? *Letter : 0, Code ? *Code : 0);
		FSlateApplication::Get().ProcessKeyDownEvent(E);
		FSlateApplication::Get().ProcessKeyUpEvent(E);
	}

	AWowMenuController* MenuOf(UWorld*& World)
	{
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		return World ? Cast<AWowMenuController>(World->GetFirstPlayerController()) : nullptr;
	}

	FString ShirtOf(const AWowCharacter* Man)
	{
		const USkeletalMeshComponent* Body = Man ? Man->GetMesh() : nullptr;
		const int32 I = Body ? Body->GetMaterialIndex(FName("Mark_Kitel_1")) : INDEX_NONE;
		const UMaterialInstanceDynamic* M = I != INDEX_NONE ? Cast<UMaterialInstanceDynamic>(Body->GetMaterial(I)) : nullptr;
		UTexture* Print = nullptr;
		float Kind = 0.f;
		return M && M->GetScalarParameterValue(TEXT("WearKind"), Kind) && Kind > 0.5f && M->GetTextureParameterValue(TEXT("WearPrint"), Print) && Print ? Print->GetName() : FString();
	}
}

class FWowStoreCommand : public IAutomationLatentCommand
{
public:
	FWowStoreCommand(FAutomationTestBase* InTest, bool bInCards) : Test(InTest), bCards(bInCards) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > (bCards ? 3000.0 : 900.0))
		{
			Test->AddError(TEXT("Timed out"));
			return true;
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		UWorld* World = nullptr;
		AWowMenuController* PC = MenuOf(World);
		const TSharedPtr<SWowShell> Shell = PC ? PC->GetShell() : nullptr;
		UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World);
		UWowStore* Store = UWowStore::Of(World);
		AWowCharacter* Man = PC && PC->GetStage() ? PC->GetStage()->Soldier() : nullptr;
		if (!Shell || !Ui || !Store || !Man || Ui->IsTravelling() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			ReadyAt = Now;
			return false;
		}
		if (Now - ReadyAt < (Step == 0 ? 6.0 : 0.0) || Now < NotBefore)
		{
			return false;
		}
		return bCards ? Photograph(World, *Shell, *Man, *Store, Now) : Walk(*Shell, *Man, *Store, Now);
	}

private:
	void Wait(double Seconds) { NotBefore = FPlatformTime::Seconds() + Seconds; }
	void Picture(const TCHAR* Name) { FScreenshotRequest::RequestScreenshot(FString(TEXT("Store_")) + Name, true, false); }

	bool Walk(SWowShell& Shell, AWowCharacter& Man, UWowStore& Store, double Now)
	{
		static const TCHAR* const Sides[] = {TEXT("mine"), TEXT("cities"), TEXT("civilian"), TEXT("military"), TEXT("weapons"), TEXT("chutes"), TEXT("pass")};
		const Wow::Store::Catalog& Goods = UWowStore::Goods();
		switch (Step++)
		{
		case 0:
		{
			Test->TestTrue(TEXT("The store has its goods"), Goods.Items.size() > 100 && Goods.Now.Tiers > 0);
			Test->TestTrue(TEXT("A file of the test's own"), FString(FCommandLine::Get()).Contains(TEXT("-WowStore=Test")));
			Test->TestTrue(TEXT("Nothing is his at first"), Store.Mine().Owned.empty() && Store.Mine().Stars == 0 && Store.Level() == 1);
			Store.MatchOver(TEXT("test:1"), 6000);
			const int64 Stars = Store.Mine().Stars;
			Test->TestTrue(TEXT("A match gives stars and levels"), Stars > 300 && Store.Level() > 5);
			Store.MatchOver(TEXT("test:1"), 6000);
			Test->TestTrue(TEXT("... once"), Store.Mine().Stars == Stars);
			WowPages::StoreSide = 1;
			Shell.Go(EWowPage::Store);
			Wait(2.5);
			return false;
		}
		case 1:
			Test->TestTrue(TEXT("The soldier tries on what the hand is on"), WowPages::Trying.IsSet());
			Picture(Sides[1]);
			Wait(0.5);
			return false;
		case 2:
			// The shirt of Cairo, looked for with the keys as a player would.
			if (const Wow::Store::Item* I = Goods.Find("city_top_cairo"); I && WowPages::Trying.IsSet() && Looked < 90)
			{
				const auto Top = WowPages::Trying->find("top");
				const bool bIt = Top != WowPages::Trying->end() && Top->second == "k_cairo" && WowPages::Trying->size() == 1;
				if (!bIt)
				{
					++Looked;
					--Step;
					Hit(Looked % 4 == 0 ? EKeys::Down : (Looked / 4) % 2 == 0 ? EKeys::Left : EKeys::Right);
					Wait(0.06);
					return false;
				}
			}
			Wait(1.5);
			return false;
		case 3:
			Test->TestEqual(TEXT("He has Cairo's shirt on"), ShirtOf(&Man), FString(TEXT("T_Cloth_cairo")));
			Before = Store.Mine().Stars;
			Hit(EKeys::Enter);
			Test->TestTrue(TEXT("Buying asks first"), Shell.IsAsking());
			Test->TestTrue(TEXT("... and takes nothing yet"), Store.Mine().Stars == Before);
			Wait(0.8);
			return false;
		case 4:
			Picture(TEXT("question"));
			Wait(0.3);
			return false;
		case 5:
			if (Shell.IsAsking())
			{
				Shell.Answer(true);
			}
			Test->TestTrue(TEXT("Bought for its price"), Store.Mine().Stars == Before - Goods.Find("city_top_cairo")->Stars && Store.Mine().Owns("top:k_cairo"));
			Test->TestTrue(TEXT("... and worn"), Store.IsWorn("top:k_cairo"));
			{
				FString Kept;
				FFileHelper::LoadFileToString(Kept, *(FPaths::ProjectSavedDir() / TEXT("Store/Test.json")));
				Test->TestTrue(TEXT("... and kept on the disk"), Wow::Store::Load(TCHAR_TO_UTF8(*Kept), Goods).Owns("top:k_cairo"));
			}
			Wait(0.5);
			return false;
		default:
			break;
		}
		// Each side pictured, something down the shelf under the hand.
		const int32 At = (Step - 7) / 3, Part = (Step - 7) % 3;
		if (At < UE_ARRAY_COUNT(Sides))
		{
			if (Part == 0)
			{
				Shell.Go(EWowPage::Home);
				WowPages::StoreSide = At;
				Shell.Go(EWowPage::Store);
				Wait(0.5);
			}
			else if (Part == 1)
			{
				for (int32 I = 0; I < (At == 1 ? 3 : At == 0 ? 0 : 1); ++I)
				{
					Hit(EKeys::Down);
				}
				Wait(2.0);
			}
			else
			{
				if (At == 3)
				{
					// (Military costs elite, and elite is not sold here yet.)
					const int64 Had = Store.Mine().Stars;
					const size_t Owned = Store.Mine().Owned.size();
					Hit(EKeys::Enter);
					Test->TestTrue(TEXT("What costs elite cannot be bought without it"), !Shell.IsAsking() && Store.Mine().Stars == Had && Store.Mine().Owned.size() == Owned);
				}
				Picture(Sides[At]);
				Wait(0.3);
			}
			return false;
		}
		Hit(EKeys::Escape);
		Test->TestTrue(TEXT("Escape goes back"), Shell.Where() == EWowPage::Home);
		Test->TestFalse(TEXT("Nothing is tried on any more"), WowPages::Trying.IsSet());
		return true;
	}

	// ---- The cards ----
	struct FShot
	{
		FVector At;      // what is looked at: across (his left), ahead of him, up from his feet (cm)
		float Wide;      // how much of it is seen (cm)
		float Yaw;       // from where: degrees round him from straight ahead
		float Pitch;
	};
	static FShot ShotOf(const std::string& Slot)
	{
		return Slot == "set" ? FShot{{0, 0, 118}, 142.f, 22.f, -4.f} : Slot == "top" ? FShot{{0, 0, 128}, 96.f, 24.f, -4.f} : Slot == "pants" ? FShot{{0, 0, 58}, 118.f, 22.f, -4.f}
			: Slot == "shoes" ? FShot{{0, 4, 13}, 58.f, 42.f, -14.f} : Slot == "head" ? FShot{{0, 2, 174}, 50.f, 34.f, -4.f} : Slot == "face" ? FShot{{0, 4, 164}, 52.f, 26.f, -2.f}
			: Slot == "gun" ? FShot{{0, 0, 0}, 100.f, 90.f, -4.f} : FShot{{0, 0, 0}, 860.f, 24.f, -20.f};
	}

	bool Photograph(UWorld* World, SWowShell& Shell, AWowCharacter& Man, UWowStore& Store, double Now)
	{
		if (Step == 0)
		{
			Step = 1;
			Shell.Go(EWowPage::Store);   // (the stage dresses him in what is tried on there only)
			std::set<std::string> Every;
			for (const Wow::Store::Item& I : UWowStore::Goods().Items)
			{
				Every.insert(I.Grant);
			}
			for (const bool bPaid : {false, true})
			{
				for (const auto& [Tier, R] : UWowStore::Goods().Now.Track(bPaid))
				{
					Every.insert(R.Grant);
				}
			}
			for (const auto& [Level, Grant] : UWowStore::Goods().LevelGrants)
			{
				Every.insert(Grant);
			}
			FString Only;
			FParse::Value(FCommandLine::Get(), TEXT("WowCards="), Only);
			for (const std::string& G : Every)
			{
				if (!G.empty() && UWowStore::Goods().IsDrawn(G) && (Only.IsEmpty() || FString(UTF8_TO_TCHAR(G.c_str())).Contains(Only)))
				{
					Grants.Add(G);
				}
			}
			Eye = World->SpawnActor<ASceneCapture2D>();
			USceneCaptureComponent2D* C = Eye->GetCaptureComponent2D();
			C->bCaptureEveryFrame = false;
			C->bCaptureOnMovement = false;
			C->bAlwaysPersistRenderingState = true;
			C->PrimitiveRenderMode = ESceneCapturePrimitiveRenderMode::PRM_UseShowOnlyList;
			C->FOVAngle = 20.f;
			C->PostProcessBlendWeight = 1.f;
			FPostProcessSettings& P = C->PostProcessSettings;
			P.bOverride_AutoExposureMethod = true;
			P.AutoExposureMethod = AEM_Manual;
			P.bOverride_AutoExposureApplyPhysicalCameraExposure = true;
			P.AutoExposureApplyPhysicalCameraExposure = false;
			P.bOverride_AutoExposureBias = true;
			float Ev = 0.f;
			FParse::Value(FCommandLine::Get(), TEXT("WowCardEv="), Ev);
			P.AutoExposureBias = Ev;
			P.bOverride_VignetteIntensity = true;
			P.VignetteIntensity = 0.f;
			Colour.Reset(UKismetRenderingLibrary::CreateRenderTarget2D(World, 832, 544, RTF_RGBA8_SRGB));
			Deep.Reset(UKismetRenderingLibrary::CreateRenderTarget2D(World, 832, 544, RTF_R32f));
			// (A studio's lamps: a soft large one from his right, a weaker one opposite, an edge from behind.)
			for (int32 I = 0; I < 3; ++I)
			{
				AActor* A = World->SpawnActor<AActor>();
				USpotLightComponent* L = NewObject<USpotLightComponent>(A);
				A->SetRootComponent(L);
				L->SetMobility(EComponentMobility::Movable);
				L->SetIntensityUnits(ELightUnits::Candelas);
				L->SetAttenuationRadius(4000.f);
				L->SetOuterConeAngle(60.f);
				L->SetInnerConeAngle(40.f);
				L->SetSourceRadius(40.f);
				L->RegisterComponent();
				Lamps.Add(L);
			}
			UStaticMesh* Wing = UWowOpSet::Get() ? UWowOpSet::Get()->Mesh(TEXT("canopy")) : nullptr;
			AActor* A = World->SpawnActor<AActor>();
			Canopy = NewObject<UStaticMeshComponent>(A);
			A->SetRootComponent(Canopy);
			Canopy->SetMobility(EComponentMobility::Movable);
			Canopy->SetStaticMesh(Wing);
			Canopy->RegisterComponent();
			Canopy->SetWorldLocation(Man.GetActorLocation() + FVector(0.0, 0.0, 5000.0));
			Cloth = Canopy->CreateDynamicMaterialInstance(0);
			if (Cloth)
			{
				Cloth->SetScalarParameterValue(TEXT("Seen"), 1.f);
				Cloth->SetScalarParameterValue(TEXT("Flutter"), 0.1f);
			}
			return false;
		}
		const int32 N = (Step - 1) / 2;
		if (N >= Grants.Num())
		{
			UE_LOG(LogTemp, Display, TEXT("%d cards photographed"), Grants.Num());
			Test->TestTrue(TEXT("There were cards to make"), Grants.Num() > 0);
			return true;
		}
		const std::string G = Grants[N];
		const std::string Slot = G.substr(0, G.find(':')), Name = G.substr(G.find(':') + 1);
		USceneCaptureComponent2D* C = Eye->GetCaptureComponent2D();
		if ((Step++ - 1) % 2 == 0)
		{
			Wow::Store::Outfit O;
			for (const std::string& P : UWowStore::Goods().Pieces(G))
			{
				if (P.compare(0, 4, "set:") != 0)
				{
					O[P.substr(0, P.find(':'))] = P.substr(P.find(':') + 1);
				}
			}
			WowPages::Trying = O;
			Man.GetLook()->TryOn(O);
			WowOutfit::Chute(Cloth, WowOutfit::ChoiceOf(O, "chute"));
			// (His pictures come in by then.)
			Wait(Slot == "set" ? 0.8 : 0.4);
			return false;
		}
		const FShot S = ShotOf(Slot);
		const bool bGun = Slot == "gun", bWing = Slot == "chute";
		const FRotator Faces = bWing ? FRotator::ZeroRotator : Man.GetActorRotation();
		FVector Look = Man.GetActorLocation() - FVector(0.0, 0.0, Man.GetDefaultHalfHeight()) + Faces.RotateVector(FVector(S.At.Y, S.At.X, S.At.Z));
		FRotator From(0.f, Faces.Yaw + S.Yaw, 0.f);
		C->ShowOnlyComponents.Reset();
		C->ShowOnlyActors.Reset();
		if (bGun)
		{
			UStaticMeshComponent* Held = Man.GetLook()->GetBodyGun();
			Look = Held->Bounds.Origin;
			// (Square to its side: the barrel lies along its own Y.)
			From = (Held->GetComponentQuat().RotateVector(FVector(-1.0, 0.0, 0.0))).Rotation();
			C->ShowOnlyComponents.Add(Held);
			C->ShowOnlyComponents.Add(Man.GetLook()->GetBodyMag());
		}
		else if (bWing)
		{
			Look = Canopy->Bounds.Origin;
			C->ShowOnlyComponents.Add(Canopy);
		}
		else
		{
			TInlineComponentArray<UPrimitiveComponent*> All(&Man);
			for (UPrimitiveComponent* P : All)
			{
				// (Of his kit what is for sale, and what it hangs on.)
				if (P != Man.GetLook()->GetBodyGun() && P != Man.GetLook()->GetBodyMag())
				{
					C->ShowOnlyComponents.Add(P);
				}
			}
		}
		const FVector Way = FRotator(S.Pitch, From.Yaw, 0.f).Vector();
		const FVector Out = FVector(Way.X, Way.Y, -Way.Z);
		const double Far = S.Wide * 0.5 / FMath::Tan(FMath::DegreesToRadians(10.0)) * (bGun || bWing ? 1.0 : 832.0 / 544.0);
		const FVector Place = Look + Out.GetSafeNormal() * Far;
		FRotator Turn = (Look - Place).Rotation();
		if (bGun)
		{
			// (The barrel level across the picture.)
			const FVector Along = Man.GetLook()->GetBodyGun()->GetComponentQuat().RotateVector(FVector(0.0, -1.0, 0.0));
			Turn = FRotationMatrix::MakeFromXY(Look - Place, Along).Rotator();
			if (Turn.RotateVector(FVector::UpVector).Z < 0.0)
			{
				Turn = FRotationMatrix::MakeFromXY(Look - Place, -Along).Rotator();
			}
		}
		Eye->SetActorLocationAndRotation(Place, Turn);
		const FVector Right = Turn.RotateVector(FVector::RightVector), Up = FVector::UpVector, Toward = (Place - Look).GetSafeNormal();
		const double Near = FMath::Max<double>(S.Wide, 90.0) * 1.9;
		const FVector Places[3] = {Look + (Toward * 0.9 - Right * 0.8 + Up * 0.75) * Near, Look + (Toward * 0.8 + Right * 1.1 + Up * 0.1) * Near, Look + (-Toward * 0.9 + Right * 0.7 + Up * 0.9) * Near};
		const float Strong[3] = {1.f, 0.30f, 1.1f};
		for (int32 I = 0; I < 3; ++I)
		{
			Lamps[I]->SetWorldLocationAndRotation(Places[I], (Look - Places[I]).Rotation());
			Lamps[I]->SetCastShadows(!bWing);
			Lamps[I]->SetIntensity(Strong[I] * (bGun ? 1.5f : 3.6f) * FMath::Square(Near / 100.0));
		}
		for (int32 I = 0; I < 6; ++I)   // (its own light settles)
		{
			C->TextureTarget = Colour.Get();
			C->CaptureSource = ESceneCaptureSource::SCS_FinalColorLDR;
			C->CaptureScene();
		}
		const FString File = FPaths::ProjectSavedDir() / TEXT("Cards") / FString(UTF8_TO_TCHAR((Slot + "_" + Name).c_str()));
		TArray<FColor> Seen;
		Colour->GameThread_GetRenderTargetResource()->ReadPixels(Seen);
		C->TextureTarget = Deep.Get();
		C->CaptureSource = ESceneCaptureSource::SCS_SceneDepth;
		C->CaptureScene();
		TArray<FLinearColor> Depth;
		Deep->GameThread_GetRenderTargetResource()->ReadLinearColorPixels(Depth, FReadSurfaceDataFlags(RCM_MinMax));
		int32 Filled = 0;
		for (int32 I = 0; I < Seen.Num() && I < Depth.Num(); ++I)
		{
			const bool bThere = Depth[I].R > 1.f && Depth[I].R < Far + 1000.0;
			Seen[I].A = bThere ? 255 : 0;
			Filled += bThere ? 1 : 0;
		}
		TArray64<uint8> Png;
		FImageUtils::PNGCompressImageArray(832, 544, Seen, Png);
		FFileHelper::SaveArrayToFile(Png, *(File + TEXT(".png")));
		Test->TestTrue(FString::Printf(TEXT("%s is in its picture (%d)"), *FPaths::GetCleanFilename(File), Filled), Filled > 8000);
		return false;
	}

	FAutomationTestBase* Test;
	bool bCards;
	int32 Step = 0;
	int32 Looked = 0;
	double Began = -1.0;
	double ReadyAt = 0.0;
	double NotBefore = 0.0;
	int64 Before = 0;
	TArray<std::string> Grants;
	ASceneCapture2D* Eye = nullptr;
	TStrongObjectPtr<UTextureRenderTarget2D> Colour, Deep;
	TArray<USpotLightComponent*> Lamps;
	UStaticMeshComponent* Canopy = nullptr;
	UMaterialInstanceDynamic* Cloth = nullptr;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowStorePageTest, "WorldOfWarriors.Store.Page", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EditorContext | EAutomationTestFlags::ProductFilter)
bool FWowStorePageTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowStoreCommand(this, false));
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowStoreCardsTest, "WorldOfWarriors.Store.Cards", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EditorContext | EAutomationTestFlags::ProductFilter)
bool FWowStoreCardsTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowStoreCommand(this, true));
	return true;
}

class FWowStoreMatchCommand : public IAutomationLatentCommand
{
public:
	explicit FWowStoreMatchCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 240.0)
		{
			Test->AddError(FString::Printf(TEXT("The match in his clothes did not finish (step %d)"), Step));
			return true;
		}
		UWorld* World = nullptr;
		MenuOf(World);
		AWowPlayerController* PC = World ? Cast<AWowPlayerController>(World->GetFirstPlayerController()) : nullptr;
		AWowCharacter* Me = PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
		UWowStore* Store = PC ? UWowStore::Of(PC) : nullptr;
		if (!Me || !Me->IsAlive() || !Store || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			ReadyAt = Now + 4.0;   // (also after he falls: he is pictured alive)
			return false;
		}
		if (Now < ReadyAt || FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		const AWowPlayerState* PS = Me->GetPlayerState<AWowPlayerState>();
		switch (Step)
		{
		case 0:
		{
			Test->TestTrue(TEXT("The server knows what he wears"), PS && PS->Outfit == Store->Wire() && PS->Outfit.Num() > 0);
			Test->TestEqual(TEXT("His body wears his own shirt"), ShirtOf(Me), FString(TEXT("T_Cloth_cairo")));
			TSet<FString> Theirs;
			int32 Bots = 0;
			for (TActorIterator<AWowCharacter> It(World); It; ++It)
			{
				const AWowPlayerState* Of = It->GetPlayerState<AWowPlayerState>();
				if (*It != Me && Of)
				{
					++Bots;
					Theirs.Add(FString::FromHexBlob(Of->Outfit.GetData(), Of->Outfit.Num()));
				}
			}
			Test->TestTrue(FString::Printf(TEXT("The %d bots are not all dressed alike (%d outfits)"), Bots, Theirs.Num()), Bots == 0 || Theirs.Num() > FMath::Min(3, Bots - 1));
			FScreenshotRequest::RequestScreenshot(TEXT("Store_own"), true, false);
			Next(Now, 0.5);
			return false;
		}
		case 1: case 2: case 3:
		{
			if (!Watcher.IsValid())
			{
				PC->SetThirdPerson(true);
				Watcher = World->SpawnActor<ACameraActor>();
				Watcher->GetCameraComponent()->SetFieldOfView(50.f);
			}
			const FVector At = Me->GetActorLocation();
			const float Round = Step == 1 ? 28.f : Step == 2 ? 150.f : 265.f;
			Watcher->SetActorLocation(At + Me->GetActorRotation().RotateVector(FRotator(0.f, Round, 0.f).RotateVector(FVector(270.0, 0.0, 30.0))));
			Watcher->SetActorRotation((At + FVector(0.0, 0.0, 5.0) - Watcher->GetActorLocation()).Rotation());
			PC->SetViewTarget(Watcher.Get());
			if (!bSet)
			{
				bSet = true;
				ReadyAt = Now + 1.5;
				return false;
			}
			bSet = false;
			FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Store_seen%d"), Step), false, false);
			Next(Now, 0.3);
			return false;
		}
		default:
			return true;
		}
	}

private:
	void Next(double Now, double After)
	{
		++Step;
		ReadyAt = Now + After;
	}

	FAutomationTestBase* Test;
	TWeakObjectPtr<ACameraActor> Watcher;
	int32 Step = 0;
	bool bSet = false;
	double Began = -1.0;
	double ReadyAt = 0.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowStoreMatchTest, "WorldOfWarriors.Store.Match", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EditorContext | EAutomationTestFlags::ProductFilter)
bool FWowStoreMatchTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowStoreMatchCommand(this));
	return true;
}

#endif
