#include "World/WowCrowd.h"

#include "Camera/PlayerCameraManager.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "World/WowPeopleSet.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowCrowd, Log, All);

namespace
{
	TAutoConsoleVariable<int32> CVarPeople(TEXT("wow.People"), 1, TEXT("Draw the people of the streets (0: to measure what they cost)."));

	const TCHAR* const SetPath = TEXT("/Game/People/WowPeopleSet.WowPeopleSet");
	constexpr float FadeTime = 0.35f;
	constexpr float CullFrom = 11000.f, CullTo = 12000.f;      // cm
	const FTransform Nowhere(FQuat::Identity, FVector(0.0, 0.0, -10000.0), FVector(0.001));

	FLinearColor Light(const Wow::People::Colour& C)
	{
		return FLinearColor(static_cast<float>(C.R), static_cast<float>(C.G), static_cast<float>(C.B));
	}
}

UWowCrowd::UWowCrowd()
{
	PrimaryComponentTick.bCanEverTick = true;
	PrimaryComponentTick.bStartWithTickEnabled = false;
	PrimaryComponentTick.TickGroup = TG_PostUpdateWork;     // (after whoever places them, and the camera)
}

UWowCrowd::FPart UWowCrowd::AddPart(FName Name, const FLinearColor& Main, const FLinearColor& Second, const FLinearColor& Skin, float Beard)
{
	const TObjectPtr<UStaticMesh>* Mesh = People->Pieces.Find(Name);
	if (!Mesh || !*Mesh)
	{
		UE_LOG(LogWowCrowd, Warning, TEXT("nobody can wear %s: it was not made"), *Name.ToString());
		return FPart();
	}
	int32* Known = MeshOf.Find(Name);
	const int32 At = Known ? *Known : Meshes.AddDefaulted();
	FMesh& M = Meshes[At];
	if (!Known)
	{
		MeshOf.Add(Name, At);
		UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(GetOwner(), NAME_None, RF_Transient);
		C->SetStaticMesh(*Mesh);
		C->SetMobility(EComponentMobility::Movable);
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);      // (they stop neither a soldier nor a bullet)
		C->SetGenerateOverlapEvents(false);
		C->SetCanEverAffectNavigation(false);
		C->bAffectDistanceFieldLighting = false;
		C->bAffectDynamicIndirectLighting = false;
		C->SetReceivesDecals(false);
		C->SetCullDistances(static_cast<int32>(CullFrom), static_cast<int32>(CullTo));
		C->SetNumCustomDataFloats(Floats);
		C->SetHasPerInstancePrevTransforms(true);
		C->SetupAttachment(GetOwner()->GetRootComponent());
		C->SetUsingAbsoluteLocation(true);
		C->SetUsingAbsoluteRotation(true);
		C->SetUsingAbsoluteScale(true);
		Components.Add(C);
		M.Component = C;
	}
	FPart P;
	P.Mesh = At;
	P.Instance = M.Now.Add(Nowhere);
	M.Before.Add(Nowhere);
	const float Own[] = {0.f, 0.f, 0.f, 0.f, 0.f, Main.R, Main.G, Main.B, Second.R, Second.G, Second.B, Skin.R, Skin.G, Skin.B, Beard};
	static_assert(UE_ARRAY_COUNT(Own) == Floats);
	M.Numbers.Append(Own, Floats);
	return P;
}

bool UWowCrowd::Dress(const std::vector<Wow::People::Look>& Looks, const std::vector<Wow::People::Work>& Works)
{
	People = LoadObject<UWowPeopleSet>(nullptr, SetPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (!People || !GetOwner())
	{
		UE_LOG(LogWowCrowd, Display, TEXT("no people to draw with: run Tools/import_people.py"));
		return false;
	}
	using Wow::People::Work;
	for (size_t I = 0; I < Looks.size(); ++I)
	{
		const Wow::People::Look& L = Looks[I];
		FMan& M = Men.AddDefaulted_GetRef();
		const TCHAR* Sex = L.bFemale ? TEXT("f_") : TEXT("m_");
		M.bFemale = L.bFemale;
		M.Scale = FVector(L.Height * L.Width, L.Height * L.Width, L.Height);
		for (const Wow::People::Piece& P : L.Pieces)
		{
			const FPart Part = AddPart(FName(*(Sex + FString(UTF8_TO_TCHAR(P.Name.c_str())))), Light(P.Main), Light(P.Second), Light(L.Skin), static_cast<float>(L.Beard));
			if (Part.Mesh != INDEX_NONE)
			{
				M.Parts.Add(Part);
			}
		}
		// What his work puts in his hand, and the clip that carries it.
		const Work W = I < Works.size() ? Works[I] : Work::Passing;
		const TCHAR* Thing = W == Work::Waiter ? TEXT("tea") : W == Work::Baker ? TEXT("bread") : W == Work::Sweeper ? TEXT("broom") : W == Work::Sitter ? TEXT("glass") : L.Carry == "bag" ? TEXT("bag") : nullptr;
		if (Thing)
		{
			M.Carry = Thing;
			const FString Clip = M.Carry == "tea" ? TEXT("walk_tea") : M.Carry == "bread" ? TEXT("walk_tray") : M.Carry == "broom" ? TEXT("sweep") : M.Carry == "glass" ? TEXT("sit_tea") : TEXT("walk_bag");
			M.ThingClip = People->ClipOf(*Clip, M.bFemale);
			const float Shade = 0.5f + 0.5f * static_cast<float>((I * 37) % 10) / 9.f;
			M.Thing = AddPart(FName(*(Sex + M.Carry.ToString())), FLinearColor(Shade, Shade, Shade), FLinearColor::White, FLinearColor::White, 0.f);
		}
		M.Turn = static_cast<int32>((I * 7) % 13);
	}
	for (FMesh& M : Meshes)
	{
		M.Component->AddInstances(M.Now, false, true, false);
		for (int32 K = 0; K < M.Now.Num(); ++K)
		{
			M.Component->SetCustomData(K, TArrayView<const float>(&M.Numbers[K * Floats], Floats));
		}
		M.Component->RegisterComponent();
	}
	SetComponentTickEnabled(true);
	UE_LOG(LogWowCrowd, Display, TEXT("%d people in %d meshes"), Men.Num(), Meshes.Num());
	return true;
}

void UWowCrowd::Place(int32 Man, const FVector& At, float Yaw, float Speed, Wow::Town::Doing Doing)
{
	if (Men.IsValidIndex(Man))
	{
		FMan& M = Men[Man];
		M.At = At;
		M.Yaw = Yaw;
		M.Speed = Speed;
		M.Doing = Doing;
	}
}

int32 UWowCrowd::ClipFor(FMan& M, int32 Index) const
{
	using Wow::Town::Doing;
	const auto Of = [&](std::initializer_list<const TCHAR*> Ways) {
		// (One of them, by his turn; what a woman's clips lack falls to the first.)
		const int32 At = M.Turn % static_cast<int32>(Ways.size());
		const int32 Clip = People->ClipOf(*(Ways.begin() + At), M.bFemale);
		return Clip != INDEX_NONE ? Clip : People->ClipOf(*Ways.begin(), M.bFemale);
	};
	switch (M.Doing)
	{
	case Doing::Walk:
		if (M.Speed > 205.f)
		{
			return Of({TEXT("run")});
		}
		if (M.Speed < 14.f)
		{
			return Of({TEXT("idle")});
		}
		if (M.ThingClip != INDEX_NONE && (M.Carry == "bag" || M.Carry == "tea" || M.Carry == "bread"))
		{
			return M.ThingClip;
		}
		if (M.Speed < 72.f)
		{
			return Of({TEXT("stroll")});
		}
		// (Each his own gait, whatever else he does.)
		return People->ClipOf(Index % 3 == 0 ? TEXT("slow") : Index % 3 == 1 || M.bFemale ? TEXT("walk") : TEXT("walk_2"), M.bFemale);
	case Doing::Shop:
		return Of({TEXT("think"), TEXT("look"), TEXT("talk"), TEXT("idle_2"), TEXT("arrange")});
	case Doing::Sit:
		return Of({TEXT("sit"), TEXT("sit_look")});
	case Doing::Talk:
		return Of({TEXT("talk"), TEXT("talk_2")});
	case Doing::Listen:
		return Of({TEXT("listen"), TEXT("idle_2")});
	case Doing::Look:
		return Of({TEXT("look")});
	case Doing::Wait:
		return Of({TEXT("wait"), TEXT("idle_2")});
	case Doing::Sell:
		return Of({TEXT("sell"), TEXT("arrange"), TEXT("idle_2"), TEXT("sell"), TEXT("look")});
	case Doing::Arrange:
		return Of({TEXT("arrange"), TEXT("arrange"), TEXT("idle")});
	case Doing::Sweep:
		return Of({TEXT("sweep")});
	case Doing::Tea:
		return Of({TEXT("sit_tea"), TEXT("sit_look"), TEXT("sit_tea"), TEXT("sit_talk")});
	case Doing::Play:
		return Of({TEXT("sit_play"), TEXT("sit_play"), TEXT("sit_look")});
	case Doing::Chat:
		return Of({TEXT("sit_talk"), TEXT("sit"), TEXT("sit_talk"), TEXT("sit_look")});
	case Doing::Inside:
		return Of({TEXT("look"), TEXT("wait"), TEXT("idle_2"), TEXT("look")});
	default:
		return Of({TEXT("idle"), TEXT("idle_2")});
	}
}

void UWowCrowd::Set(const FPart& Part, const FTransform& Now, const FTransform& Before, const float (&Moves)[5])
{
	FMesh& M = Meshes[Part.Mesh];
	M.Now[Part.Instance] = Now;
	M.Before[Part.Instance] = Before;
	FMemory::Memcpy(&M.Numbers[Part.Instance * Floats], Moves, sizeof(Moves));
	M.bChanged = true;
}

void UWowCrowd::Move(FMan& M, int32 Index, float Dt, bool bNear)
{
	const bool bSeen = CVarPeople.GetValueOnGameThread() != 0;
	if (!bSeen)
	{
		if (M.bShown)
		{
			const float None[5] = {0.f, 0.f, 0.f, 0.f, 0.f};
			for (const FPart& P : M.Parts)
			{
				Set(P, Nowhere, Nowhere, None);
			}
			if (M.Thing.Mesh != INDEX_NONE)
			{
				Set(M.Thing, Nowhere, Nowhere, None);
			}
			M.bShown = false;
		}
		return;
	}
	const int32 Want = ClipFor(M, Index);
	if (Want == INDEX_NONE)
	{
		return;
	}
	const TArray<FWowPeopleClip>& Clips = People->Clips;
	if (Want != M.Clip)
	{
		const FWowPeopleClip& C = Clips[Want];
		const bool bStep = M.Clip != INDEX_NONE && Clips[M.Clip].Pace > 0.f && C.Pace > 0.f;
		// (From one gait to another in the middle of a step; into anything else from its beginning, but
		// not everybody at the same moment of it.)
		const float From = bStep ? M.Frame / Clips[M.Clip].Count : M.Clip == INDEX_NONE ? FMath::Frac(Index * 0.618034f) : 0.f;
		M.Last = M.bShown ? M.Clip : INDEX_NONE;
		M.LastFrame = M.Frame;
		M.Fade = M.Last != INDEX_NONE ? 1.f : 0.f;
		M.Clip = Want;
		M.Frame = From * C.Count;
	}
	// Feet go as fast as the ground does.
	const auto Go = [&](int32 Clip, float& Frame) {
		const FWowPeopleClip& C = Clips[Clip];
		const float Rate = C.Pace > 0.f ? FMath::Clamp(M.Speed / (C.Pace * static_cast<float>(M.Scale.Z)), 0.f, 2.f) : 1.f;
		const float Step = Dt * Rate * C.Count / C.Seconds;
		Frame += Step;
		if (Frame >= C.Count)
		{
			Frame = FMath::Fmod(Frame, static_cast<float>(C.Count));
			return 0.f;      // (what it was the frame before is at the clip's other end)
		}
		return bNear ? Step : 0.f;
	};
	const float Before = M.Frame;
	const float StepA = Go(M.Clip, M.Frame);
	if (M.Frame < Before && Clips[M.Clip].Pace <= 0.f)
	{
		++M.Turn;      // (the next way of doing it, now that this one has come round)
	}
	float StepB = 0.f;
	if (M.Last != INDEX_NONE)
	{
		StepB = Go(M.Last, M.LastFrame);
		M.Fade -= Dt / FadeTime;
		if (M.Fade <= 0.f)
		{
			M.Fade = 0.f;
			M.Last = INDEX_NONE;
		}
	}
	const float Moves[5] = {Clips[M.Clip].First + M.Frame, M.Last != INDEX_NONE ? Clips[M.Last].First + M.LastFrame : 0.f, FMath::SmoothStep(0.f, 1.f, M.Fade), StepA, StepB};
	const FTransform Now(FRotator(0.0, M.Yaw, 0.0), M.At, M.Scale);
	const FTransform Was = M.bShown && bNear ? M.Before : Now;
	for (const FPart& P : M.Parts)
	{
		Set(P, Now, Was, Moves);
	}
	if (M.Thing.Mesh != INDEX_NONE)
	{
		const bool bHeld = M.Clip == M.ThingClip;
		Set(M.Thing, bHeld ? Now : Nowhere, bHeld ? Was : Nowhere, Moves);
	}
	M.Before = Now;
	M.bShown = true;
}

void UWowCrowd::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* Function)
{
	Super::TickComponent(DeltaTime, TickType, Function);
	TRACE_CPUPROFILER_EVENT_SCOPE(UWowCrowd_Tick);
	const APlayerController* Player = GetWorld()->GetFirstPlayerController();
	const FVector Eye = Player && Player->PlayerCameraManager ? Player->PlayerCameraManager->GetCameraLocation() : FVector::ZeroVector;
	const FVector Ahead = Player && Player->PlayerCameraManager ? Player->PlayerCameraManager->GetCameraRotation().Vector() : FVector::ForwardVector;
	++Frames;
	for (int32 I = 0; I < Men.Num(); ++I)
	{
		FMan& M = Men[I];
		M.Waited += DeltaTime;
		const FVector To = M.At - Eye;
		const double Far = To.Size();
		// Near ones every frame; further, every second or fourth; those behind one's back now and then
		// (their shadows still come round the corner).
		const uint32 Every = Far < 1500.0 ? 1u : (To | Ahead) < 0.0 ? 6u : Far < 3500.0 ? 1u : Far < 6500.0 ? 2u : Far < CullTo ? 4u : 12u;
		if ((Frames + static_cast<uint32>(I)) % Every == 0 || !M.bShown)
		{
			Move(M, I, M.Waited, Every == 1u);
			M.Waited = 0.f;
		}
	}
	for (FMesh& M : Meshes)
	{
		if (M.bChanged)
		{
			M.bChanged = false;
			M.Component->BatchUpdateInstancesTransforms(0, M.Now, M.Before, true, false, true);
			M.Component->SetCustomData(0, M.Now.Num() - 1, M.Numbers, false);
		}
	}
}
