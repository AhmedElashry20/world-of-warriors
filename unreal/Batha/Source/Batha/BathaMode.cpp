#include "BathaMode.h"
#include "Camera/CameraComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "Engine/World.h"
#include "Engine/StaticMesh.h"
#include "Engine/DirectionalLight.h"
#include "Engine/SkyLight.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Components/LightComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "UObject/ConstructorHelpers.h"
#include "ProceduralMeshComponent.h"
#include "Serialization/JsonSerializer.h"
#include "Dom/JsonObject.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "InputCoreTypes.h"
IMPLEMENT_PRIMARY_GAME_MODULE(FDefaultGameModuleImpl,Batha,"Batha");

ABathaWalker::ABathaWalker()
{
    PrimaryActorTick.bCanEverTick=true;
    GetCharacterMovement()->bRunPhysicsWithNoController=true;
    GetCharacterMovement()->MaxWalkSpeed=570;
    static ConstructorHelpers::FObjectFinder<UStaticMesh> MeshAsset(TEXT("/Engine/BasicShapes/Cube.Cube"));
    auto Part=[this](const TCHAR* Name,FVector At,FVector Size){
        auto* P=CreateDefaultSubobject<UStaticMeshComponent>(FName(Name));
        P->SetupAttachment(GetRootComponent());
        P->SetStaticMesh(MeshAsset.Object);
        P->SetRelativeLocation(At);
        P->SetRelativeScale3D(Size/100.);
        P->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        return P;
    };
    Part(TEXT("Vest"),{0,0,24},{34,48,66});
    Part(TEXT("Pack"),{-22,0,26},{14,38,45});
    Part(TEXT("Helmet"),{0,0,72},{31,32,29});
    for(int S : {-1,1}) Part(S<0?TEXT("ArmL"):TEXT("ArmR"),{2,30.*S,20},{15,13,60});
    LeftLeg=Part(TEXT("LegL"),{0,-12,-47},{21,19,78});
    RightLeg=Part(TEXT("LegR"),{0,12,-47},{21,19,78});
    auto* Boom=CreateDefaultSubobject<USpringArmComponent>(TEXT("Follow"));
    Boom->SetupAttachment(GetRootComponent());
    Boom->TargetArmLength=340;
    Boom->SetRelativeLocation({0,0,85});
    Boom->SetRelativeRotation(FRotator(-12,0,0));
    auto* View=CreateDefaultSubobject<UCameraComponent>(TEXT("View"));
    View->SetupAttachment(Boom,USpringArmComponent::SocketName);
    bUseControllerRotationYaw=false;
}
void ABathaWalker::Tick(float Delta)
{
    Super::Tick(Delta);
    if(auto* PC=Cast<APlayerController>(GetController())){
        auto Axis=[PC](FKey K){return PC->GetInputAnalogKeyState(K);};
        float F=Axis(EKeys::Gamepad_LeftY)+PC->IsInputKeyDown(EKeys::W)-PC->IsInputKeyDown(EKeys::S);
        float R=Axis(EKeys::Gamepad_LeftX)+PC->IsInputKeyDown(EKeys::D)-PC->IsInputKeyDown(EKeys::A);
        AddActorLocalRotation(FRotator(0,Delta*115*(Axis(EKeys::Gamepad_RightX)+PC->IsInputKeyDown(EKeys::Right)-PC->IsInputKeyDown(EKeys::Left)),0));
        float Rate=(PC->IsInputKeyDown(EKeys::LeftShift)||FMath::Abs(Axis(EKeys::Gamepad_LeftY))>.85f)?1.f:.52f;
        FVector Input=(GetActorForwardVector()*F+GetActorRightVector()*R).GetClampedToMaxSize(1);
        AddMovementInput(Input.GetSafeNormal(),Input.Size()*Rate);
    } else if(Route.IsValidIndex(Goal)){
        FVector D=Route[Goal]-GetActorLocation(); D.Z=0;
        if(D.Size()<120){
            Goal=(Goal+1)%Route.Num();
        }else{
            SetActorRotation(D.Rotation());
            AddMovementInput(D.GetSafeNormal(),.52f,true);
        }
    }
    float Speed=GetVelocity().Size2D();
    Phase+=Delta*Speed*.033f;
    float Swing=FMath::Sin(Phase)*FMath::Min(Speed*.06f,29.f);
    LeftLeg->SetRelativeRotation(FRotator(Swing,0,0));
    RightLeg->SetRelativeRotation(FRotator(-Swing,0,0));
}
ABathaMode::ABathaMode()
{
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.bStartWithTickEnabled=false;
    DefaultPawnClass=nullptr;
    static ConstructorHelpers::FObjectFinder<UStaticMesh> C(TEXT("/Engine/BasicShapes/Cube.Cube"));
    static ConstructorHelpers::FObjectFinder<UMaterialInterface> M(TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
    Cube=C.Object; Paint=M.Object;
}
void ABathaMode::BeginPlay()
{
    Super::BeginPlay();
    SetActorHiddenInGame(false);
    const double Start=FPlatformTime::Seconds();
    FString Raw;
    TSharedPtr<FJsonObject> Data;
    if(!FFileHelper::LoadFileToString(Raw,*(FPaths::ProjectContentDir()/TEXT("Trial/batha.json"))) ||
       !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Raw),Data) || !Data.IsValid()){
        UE_LOG(LogTemp,Error,TEXT("Batha district missing or invalid")); return;
    }
    UWorld* W=GetWorld();
    auto* Sun=W->SpawnActor<ADirectionalLight>(FVector(0,0,5000),FRotator(-49,-40,0));
    Sun->GetLightComponent()->SetMobility(EComponentMobility::Movable);
    Sun->GetLightComponent()->SetIntensity(4.f);
    NewObject<USkyAtmosphereComponent>(this)->RegisterComponent();
    W->SpawnActor<ASkyLight>();
    const FColor Colors[]={FColor(189,165,129),FColor(199,165,125),FColor(240,219,177),
        FColor(45,57,64),FColor(82,82,81),FColor(210,219,213),FColor(80,117,134),
        FColor(123,89,64),FColor(79,111,55)};
    TArray<UInstancedStaticMeshComponent*> Groups;
    auto Material=[this](FColor Tint){
        auto* M=UMaterialInstanceDynamic::Create(Paint,this);
        M->SetVectorParameterValue(TEXT("Color"),FLinearColor::FromSRGBColor(Tint));
        return M;
    };
    for(int32 K=0;K<9;K++){
        auto* G=NewObject<UInstancedStaticMeshComponent>(this);
        G->SetStaticMesh(Cube);
        G->SetMaterial(0,Material(Colors[K]));
        G->SetCollisionProfileName(TEXT("BlockAll"));
        if(K==2||K==3||K==4||K==8) G->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        G->RegisterComponent();
        Groups.Add(G);
    }
    Groups[0]->AddInstance(FTransform(FQuat::Identity,FVector(0,0,-50),FVector(500,500,1)));
    for(int Side : {-1,1}){
        Groups[1]->AddInstance(FTransform(FQuat::Identity,{25000.*Side,0,100},{.5,500,2}));
        Groups[1]->AddInstance(FTransform(FQuat::Identity,{0,25000.*Side,100},{500,.5,2}));
    }
    for(const auto& Row:Data->GetArrayField(TEXT("boxes"))){
        const auto& A=Row->AsArray();
        auto N=[&](int I){return A[I]->AsNumber();};
        Groups[int(N(0))]->AddInstance(FTransform(FRotator(0,N(7),0),FVector(N(1),N(2),N(3))*100.,FVector(N(4),N(5),N(6))));
    }
    auto* Roof=NewObject<UProceduralMeshComponent>(this);
    Roof->RegisterComponent();
    TArray<FVector> V;
    TArray<int32> T;
    for(const auto& Row:Data->GetArrayField(TEXT("roofs"))){
        const auto& A=Row->AsArray();
        int32 I=V.Num();
        for(int J=0;J<9;J+=3) V.Add(FVector(A[J]->AsNumber(),A[J+1]->AsNumber(),A[J+2]->AsNumber())*100.);
        T.Append({I,I+1,I+2,I+2,I+1,I});
    }
    TArray<FVector> Normals;
    Normals.Init(FVector::UpVector,V.Num());
    Roof->CreateMeshSection(0,V,T,Normals,TArray<FVector2D>(),TArray<FColor>(),TArray<FProcMeshTangent>(),false);
    Roof->SetMaterial(0,Material(Colors[2]));
    TArray<FVector> Path;
    for(const auto& Row:Data->GetArrayField(TEXT("patrol"))){
        const auto& A=Row->AsArray();
        Path.Add(FVector(A[0]->AsNumber()*100,A[1]->AsNumber()*100,100));
    }
    const auto& Starts=Data->GetArrayField(TEXT("starts"));
    if(Path.Num()<2 || Starts.Num()!=21) return;
    int32 Spawned=0;
    for(int32 I=0;I<Starts.Num();I++){
        const auto& Entry=Starts[I]->AsArray();
        if(Entry.Num()!=3) continue;
        const int32 Next=static_cast<int32>(Entry[2]->AsNumber());
        if(!Path.IsValidIndex(Next)) continue;
        const FVector Pos(Entry[0]->AsNumber()*100,Entry[1]->AsNumber()*100,100);
        const FVector Forward=I==0 ? Path[1]-Path[0] : Path[Next]-Pos;
        FActorSpawnParameters Params;
        Params.SpawnCollisionHandlingOverride=ESpawnActorCollisionHandlingMethod::AdjustIfPossibleButDontSpawnIfColliding;
        auto* Walker=W->SpawnActor<ABathaWalker>(Pos,Forward.Rotation(),Params);
        if(!Walker) continue;
        auto* Shirt=Material(I==0?FColor(76,86,56):FColor(116,102,72));
        TArray<UStaticMeshComponent*> Parts;
        Walker->GetComponents(Parts);
        for(auto* P:Parts) P->SetMaterial(0,Shirt);
        if(I==0){
            if(auto* PC=W->GetFirstPlayerController()){
                PC->Possess(Walker);
                Pilot=Walker;
                Station=Pos;
                Heading=Forward.Rotation().Yaw;
            }
        }else{
            Walker->Route=Path;
            Walker->Goal=Next;
            Walkers.Add(TWeakObjectPtr<ABathaWalker>(Walker));
            Spawned++;
        }
    }
    const double Now=FPlatformTime::Seconds();
    SetupMs=(Now-Start)*1000;
    UE_LOG(LogTemp,Display,TEXT("Batha bots=%d setup_ms=%.2f"),Spawned,SetupMs);
    if (Data->TryGetStringField(TEXT("trial_profile"),Profile)
        && Data->TryGetStringField(TEXT("trial_build"),BuildId)){
        ReadyAt=Now+5.0;
        SetActorTickEnabled(true);
    }
}

void ABathaMode::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    const double Now=FPlatformTime::Seconds();
    if(Now<ReadyAt) return;
    if(!Pilot.IsValid() || !Pilot->IsPlayerControlled() || Walkers.Num()!=20 ||
       Walkers.ContainsByPredicate([](const TWeakObjectPtr<ABathaWalker>& Bot){return !Bot.IsValid();}) ||
       FVector::Dist2D(Station,Pilot->GetActorLocation())>5.0 ||
       FMath::Abs(FRotator::NormalizeAxis(Pilot->GetActorRotation().Yaw-Heading))>0.25){
        UE_LOG(LogTemp,Warning,TEXT("BATHA_INVALID scene or viewpoint changed"));
        SetActorTickEnabled(false);
        return;
    }
    if(!bRecording){
        Timing.Reset(Now);
        bRecording=true;
        return;
    }
    const auto State=Timing.Add(Now);
    if(State==FBathaFrameWindow::EResult::Sampling) return;
    SetActorTickEnabled(false);
    if(State==FBathaFrameWindow::EResult::Invalid){
        UE_LOG(LogTemp,Warning,TEXT("BATHA_INVALID timing discontinuity"));
        return;
    }
    UE_LOG(LogTemp,Display,TEXT("BATHA_SAMPLE_V1 %s %s %d %.6f %.4f %.4f %.4f %.3f"),
        *Profile,*BuildId,Timing.Count(),Timing.Seconds(),Timing.Percentile(95),
        Timing.Percentile(99),Timing.Percentile(100),SetupMs);
}
