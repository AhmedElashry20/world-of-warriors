#include "Game/WowMenuMode.h"

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/SpotLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Data/WowWeaponRow.h"
#include "Engine/DataTable.h"
#include "Engine/GameViewportClient.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerStart.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/PackageName.h"
#include "Online/WowStore.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookComponent.h"
#include "Player/WowOutfit.h"
#include "Rules/WowWeather.h"
#include "UI/WowShell.h"
#include "UI/WowUiSubsystem.h"
#include "World/WowOpSet.h"

AWowMenuGameMode::AWowMenuGameMode()
{
	DefaultPawnClass = nullptr;
	PlayerControllerClass = AWowMenuController::StaticClass();
	HUDClass = nullptr;
	bBots = false;
	Warmup = 1.e9f;  // nothing here ever starts
}

FName AWowMenuGameMode::StageMap()
{
	static const FName City("Riyadh"), Range("Test");
	return FPackageName::DoesPackageExist(TEXT("/Game/Maps/Riyadh")) ? City : Range;
}

void AWowMenuGameMode::InitGameState()
{
	Super::InitGameState();
	// The evening, unless the map was asked for at another hour.
	AWowGameState* GS = GetGameState<AWowGameState>();
	Wow::Weather::TimeOfDay Evening;
	if (GS && GS->MatchHour < 0.f && Wow::Weather::TimeNamed("night", Wow::Balance(), Evening))
	{
		GS->MatchHour = static_cast<float>(Evening.Hour);
	}
}

// ---------------------------------------------------------------- The stage

AWowMenuStage::AWowMenuStage()
{
	PrimaryActorTick.bCanEverTick = true;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	const auto Lamp = [this](const TCHAR* Name) {
		USpotLightComponent* L = CreateDefaultSubobject<USpotLightComponent>(Name);
		L->SetupAttachment(RootComponent);
		L->SetMobility(EComponentMobility::Movable);
		L->SetIntensityUnits(ELightUnits::Candelas);
		L->SetUseTemperature(true);
		L->SetInnerConeAngle(16.f);
		L->SetOuterConeAngle(34.f);
		L->SetAttenuationRadius(700.f);
		L->SetVolumetricScatteringIntensity(0.f);
		return L;
	};
	Key = Lamp(TEXT("Key"));
	Rim = Lamp(TEXT("Rim"));
	Rim->SetCastShadows(false);
}

AWowMenuStage::FShot AWowMenuStage::ShotOf(EWowPage Page)
{
	switch (Page)
	{
	case EWowPage::Play:
		return {560.f, 120.f, 150.f, 0.1f, 44.f, 1.2f};
	case EWowPage::Weapons:
		return {300.f, 122.f, 106.f, 0.f, 38.f, 2.f};
	case EWowPage::Store:
		// (His weapon near; else all of him, beside the shelf.)
		return WowPages::bGunLook ? FShot{330.f, 112.f, 104.f, 0.46f, 38.f, 2.f} : WowPages::bWingLook ? FShot{1280.f, 150.f, 150.f, 0.46f, 42.f, 8.f} : FShot{640.f, 104.f, 100.f, 0.42f, 40.f, 2.8f};
	case EWowPage::Soldier:
		return {520.f, 93.f, 92.f, 0.3f, 40.f, 2.8f};
	case EWowPage::Settings:
	case EWowPage::Together:
	case EWowPage::Credits:
		return {560.f, 110.f, 140.f, 0.72f, 44.f, 1.4f};
	default:
		return {390.f, 116.f, 92.f, 0.36f, 38.f, 2.8f};
	}
}

void AWowMenuStage::Raise()
{
	UWorld* World = GetWorld();
	// Where he stands and what is behind him: the street under the old palace's walls; on another map,
	// its first start.
	FVector From, Beyond;
	if (AWowMenuGameMode::StageMap() == FName("Riyadh") && World->GetOutermost()->GetName().EndsWith(TEXT("/Riyadh")))
	{
		From = WowConvert::ToUnreal(Wow::Vec3{74.0, 1.7, 24.0});
		Beyond = WowConvert::ToUnreal(Wow::Vec3{20.0, 3.0, 42.0});
	}
	else
	{
		const TActorIterator<APlayerStart> First(World);
		From = First ? First->GetActorLocation() : FVector::ZeroVector;
		Beyond = From + (First ? First->GetActorForwardVector() : FVector::ForwardVector) * 3000.0;
	}
	Way = static_cast<float>((Beyond - From).Rotation().Yaw);
	Feet = From + FRotator(0.f, Way, 0.f).Vector() * 340.0;
	FHitResult Ground;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowStage), true, this);
	if (World->LineTraceSingleByObjectType(Ground, Feet + FVector(0.0, 0.0, 120.0), Feet - FVector(0.0, 0.0, 800.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
	{
		Feet = Ground.ImpactPoint;
	}
	FActorSpawnParameters Spawn;
	Spawn.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	Man = World->SpawnActor<AWowCharacter>(AWowCharacter::StaticClass(), Feet + FVector(0.0, 0.0, 92.0), FRotator(0.f, Way + 180.f, 0.f), Spawn);
	if (Man)
	{
		Man->GetCharacterMovement()->bRunPhysicsWithNoController = true;
		Man->GetLook()->bAtEase = true;
	}
	Camera = World->SpawnActor<ACameraActor>(Feet, FRotator::ZeroRotator, Spawn);
	UCameraComponent* C = Camera->GetCameraComponent();
	C->bConstrainAspectRatio = false;
	C->PostProcessBlendWeight = 1.f;
	FPostProcessSettings& P = C->PostProcessSettings;
	P.bOverride_DepthOfFieldFstop = true;
	P.bOverride_DepthOfFieldFocalDistance = true;
	P.bOverride_DepthOfFieldSensorWidth = true;
	P.DepthOfFieldSensorWidth = 36.f;
	P.bOverride_VignetteIntensity = true;
	P.VignetteIntensity = 0.5f;
	Show(EWowPage::Home);
	Tick(0.f);
}

void AWowMenuStage::Show(EWowPage Page)
{
	To = ShotOf(Page);
	PageNow = Page;
	if (Page != EWowPage::Soldier && Page != EWowPage::Store)
	{
		Turned = 0.f;
	}
	if (Page != EWowPage::Weapons)
	{
		WowPages::GunSeen = NAME_None;
	}
}

void AWowMenuStage::Arm()
{
	// What he holds: the weapon looked at, else the one chosen for the next match.
	UWowWeaponComponent* Gun = Man ? Man->GetWeapon() : nullptr;
	Wow::Loadout* L = Gun ? Gun->GetLoadout() : nullptr;
	const FName Want = WowPages::GunSeen.IsNone() ? UWowUserSettings::Get().Primary : WowPages::GunSeen;
	if (!L || Want == Held)
	{
		return;
	}
	Held = Want;
	const int32 I = Gun->IndexOf(Want);
	const FWowWeaponRow* Row = Gun->WeaponTable ? Gun->WeaponTable->FindRow<FWowWeaponRow>(Want, TEXT("WowMenu"), false) : nullptr;
	const bool bPistol = Row && Row->Category == TEXT("pistol");
	if (I >= 0 && !bPistol)
	{
		L->ChoosePrimary(I);
	}
	L->Slot = bPistol ? 1 : 0;
	L->Refill();
	Gun->Changed();
}

void AWowMenuStage::ShowWing()
{
	if (WingIn <= 0.f)
	{
		if (Wing)
		{
			Wing->SetVisibility(false);
		}
		return;
	}
	if (!Wing)
	{
		UStaticMesh* Mesh = UWowOpSet::Get() ? UWowOpSet::Get()->Mesh(TEXT("canopy")) : nullptr;
		if (!Mesh)
		{
			return;
		}
		Wing = NewObject<UStaticMeshComponent>(this);
		Wing->SetupAttachment(RootComponent);
		Wing->SetMobility(EComponentMobility::Movable);
		Wing->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		Wing->SetStaticMesh(Mesh);
		Wing->RegisterComponent();
		WingCloth = Wing->CreateDynamicMaterialInstance(0);
	}
	if (WingCloth)
	{
		const Wow::Store::Outfit& On = WowPages::Trying.IsSet() ? WowPages::Trying.GetValue() : Man->GetLook()->Wears();
		WowOutfit::Chute(WingCloth, WowOutfit::ChoiceOf(On, "chute"));
		WingCloth->SetScalarParameterValue(TEXT("Seen"), 1.f);
		WingCloth->SetScalarParameterValue(TEXT("Flutter"), 0.5f);
	}
	// Over his head and a little behind him, tipped so that its upper side is seen (as from behind it in the
	// air), a breath up and down; it comes in as it fills. Smaller than life: the whole of it stands beside the shelf.
	const float Full = FMath::SmoothStep(0.f, 1.f, WingIn), T = static_cast<float>(Clock);
	const FRotator Faces(-46.f + 2.f * FMath::Sin(T * 0.7f), Way + 180.f + 20.f * Mirror + TurnedNow, 3.f * FMath::Sin(T * 0.5f));
	const FVector Size = FVector(Full, FMath::Max(0.05f, Full), FMath::Max(0.05f, Full)) * 0.58;
	const FVector Middle(-30.0, 0.0, 525.0);   // (of the wing alone, in its shape: Tools/make_chute.py)
	const FVector Over = Man->GetActorLocation() - FVector(0.0, 0.0, Man->GetDefaultHalfHeight()) + FRotator(0.f, Way, 0.f).RotateVector(FVector(200.0, 0.0, 262.0 + 5.0 * FMath::Sin(T * 0.9f)));
	Wing->SetWorldScale3D(Size);
	Wing->SetWorldLocationAndRotation(Over - Faces.RotateVector(Middle * Size), Faces);
	Wing->SetVisibility(true);
}

void AWowMenuStage::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!Camera || !Man)
	{
		return;
	}
	Clock += DeltaSeconds;
	Arm();
	if (const UWowStore* Store = UWowStore::Of(this))
	{
		Man->GetLook()->TryOn(PageNow == EWowPage::Store && WowPages::Trying.IsSet() ? WowPages::Trying.GetValue() : Store->Mine().Worn);
	}
	if (PageNow == EWowPage::Store)
	{
		To = ShotOf(PageNow);   // (the weapon's side of the store looks at it)
	}
	WingIn = FMath::Clamp(WingIn + (PageNow == EWowPage::Store && WowPages::bWingLook ? DeltaSeconds : -DeltaSeconds) * 2.5f, 0.f, 1.f);
	ShowWing();
	const float Side = WowUi::IsRtl() ? -1.f : 1.f;
	if (!bPlaced)
	{
		bPlaced = true;
		Now = To;
		Mirror = Side;
	}
	// Another page: the camera walks there in half a second or so.
	const float K = 1.f - FMath::Exp(-DeltaSeconds * 5.f);
	Now.Far = FMath::Lerp(Now.Far, To.Far, K);
	Now.At = FMath::Lerp(Now.At, To.At, K);
	Now.Up = FMath::Lerp(Now.Up, To.Up, K);
	Now.Side = FMath::Lerp(Now.Side, To.Side, K);
	Now.Fov = FMath::Lerp(Now.Fov, To.Fov, K);
	Now.Stop = FMath::Lerp(Now.Stop, To.Stop, K);
	Mirror = FMath::Lerp(Mirror, Side, K);
	TurnedNow = FMath::Lerp(TurnedNow, Turned, 1.f - FMath::Exp(-DeltaSeconds * 9.f));

	// He faces past the camera, towards the words.
	Man->SetActorRotation(FRotator(0.f, Way + 180.f + 24.f * Mirror + TurnedNow, 0.f));
	// The camera breathes: a hand's width aside and up, slowly.
	const float T = static_cast<float>(Clock);
	const float Drift = 7.f * FMath::Sin(T * 0.19f), Lift = 2.6f * FMath::Sin(T * 0.27f + 1.f), Near = 9.f * FMath::Sin(T * 0.11f);
	const FRotator Base(0.f, Way, 0.f);
	const FVector Ahead = Base.Vector(), Right = FRotationMatrix(Base).GetScaledAxis(EAxis::Y);
	const FVector Foot = Man->GetActorLocation() - FVector(0.0, 0.0, Man->GetDefaultHalfHeight());
	const FVector Place = Foot - Ahead * (Now.Far + Near) + Right * Drift + FVector(0.0, 0.0, Now.Up + Lift);
	const FVector At = Foot + FVector(0.0, 0.0, Now.At);
	FRotator Looks = (At - Place).Rotation();
	// Turned aside so that he stands where the page leaves room.
	Looks.Yaw -= FMath::RadiansToDegrees(FMath::Atan(Now.Side * Mirror * FMath::Tan(FMath::DegreesToRadians(Now.Fov * 0.5f))));
	Camera->SetActorLocationAndRotation(Place, Looks);
	UCameraComponent* C = Camera->GetCameraComponent();
	C->SetFieldOfView(Now.Fov);
	C->PostProcessSettings.DepthOfFieldFocalDistance = static_cast<float>(FVector::DotProduct(At - Place, Looks.Vector())) - 12.f;
	C->PostProcessSettings.DepthOfFieldFstop = Now.Stop;
	// The light: warm from the camera's far side and above, a cooler edge from behind.
	const FVector Chest = Foot + FVector(0.0, 0.0, 128.0);
	const auto Aim = [&Chest](USpotLightComponent* L, const FVector& From, float Candelas, float Kelvin) {
		L->SetWorldLocationAndRotation(From, (Chest - From).Rotation());
		L->SetIntensity(Candelas);
		L->SetTemperature(Kelvin);
	};
	Aim(Key, Foot - Ahead * 210.0 + Right * (150.0 * Mirror) + FVector(0.0, 0.0, 255.0), 9.f, 4300.f);
	Aim(Rim, Foot + Ahead * 190.0 - Right * (170.0 * Mirror) + FVector(0.0, 0.0, 250.0), 18.f, 6800.f);
}

// ---------------------------------------------------------------- The menu's player

AWowMenuController::AWowMenuController()
{
	bShowMouseCursor = true;
	bAutoManageActiveCameraTarget = false;
}

void AWowMenuController::BeginPlay()
{
	Super::BeginPlay();
	UWowUiSubsystem* Ui = UWowUiSubsystem::Get(this);
	if (!IsLocalController() || !Ui)
	{
		return;
	}
	Ui->PlayMusic(true);
	if (GetWorld()->GetOutermost()->GetName().StartsWith(TEXT("/Engine/")))
	{
		Ui->GoToMenu();  // the game's start: straight on to the city
		return;
	}
	Stage = GetWorld()->SpawnActor<AWowMenuStage>();
	Stage->Raise();
	SetViewTarget(Stage->Eye());
	TWeakObjectPtr<AWowMenuStage> There(Stage);
	Shell = SNew(SWowShell).Owner(this).OnPage([There](EWowPage Page) {
		if (There.IsValid())
		{
			There->Show(Page);
		}
	});
	if (UGameViewportClient* View = GetWorld()->GetGameViewport())
	{
		View->AddViewportWidgetContent(Shell.ToSharedRef(), 10);
	}
	FInputModeUIOnly Mode;
	Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
	SetInputMode(Mode);
}

void AWowMenuController::EndPlay(const EEndPlayReason::Type Reason)
{
	if (Shell)
	{
		if (UGameViewportClient* View = GetWorld() ? GetWorld()->GetGameViewport() : nullptr)
		{
			View->RemoveViewportWidgetContent(Shell.ToSharedRef());
		}
		Shell.Reset();
	}
	Super::EndPlay(Reason);
}

void AWowMenuController::PlayerTick(float DeltaTime)
{
	Super::PlayerTick(DeltaTime);
	if (Stage && Stage->Eye() && GetViewTarget() != Stage->Eye())
	{
		SetViewTarget(Stage->Eye());
	}
}
