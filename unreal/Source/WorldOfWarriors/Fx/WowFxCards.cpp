#include "Fx/WowFxCards.h"

#include "DynamicMeshBuilder.h"
#include "Engine/World.h"
#include "MaterialDomain.h"
#include "Materials/Material.h"
#include "Materials/MaterialRenderProxy.h"
#include "PrimitiveSceneProxy.h"
#include "SceneInterface.h"
#include "SceneManagement.h"
#include "SceneView.h"

namespace
{
	// One card as the render thread draws it, from a place all of them are counted from.
	struct FCardShown
	{
		FVector3f At;
		FVector3f Axis;
		float HalfWide;
		float HalfTall;
		float Roll;
		FColor Colour;
		FVector2f UvA, UvB;   // the cells' corners
		FVector2f Cell;       // a cell's size
		float Blend;
		float Gain;
		float Soft;
		float Seed;
		uint8 Kind;
		EWowFacing Facing;
		bool bMirror;
	};

	struct FCardsShown
	{
		FVector Origin = FVector::ZeroVector;
		TArray<FCardShown> Cards;
	};

	FVector2f SheetOf(EWowCard Kind)
	{
		switch (Kind)
		{
		case EWowCard::Struck:
		case EWowCard::Puff:
		case EWowCard::Wisp:
		case EWowCard::Blast:
		case EWowCard::Gush:
		case EWowCard::Fire:
			return FVector2f(8.f, 8.f);
		case EWowCard::Flash:
			return FVector2f(4.f, 2.f);
		case EWowCard::Bits:
			return FVector2f(4.f, 4.f);
		default:
			return FVector2f(1.f, 1.f);
		}
	}

	bool IsFilm(EWowCard Kind)
	{
		return Kind == EWowCard::Struck || Kind == EWowCard::Puff || Kind == EWowCard::Wisp || Kind == EWowCard::Blast || Kind == EWowCard::Gush || Kind == EWowCard::Fire;
	}

	class FWowCardsProxy final : public FPrimitiveSceneProxy
	{
	public:
		explicit FWowCardsProxy(const UWowFxCards* C) : FPrimitiveSceneProxy(C)
		{
			const EShaderPlatform Platform = GetScene().GetShaderPlatform();
			for (int32 I = 0; I < static_cast<int32>(EWowCard::Count); ++I)
			{
				const UMaterialInterface* M = C->GetMaterial(I);
				Looks[I] = M ? M->GetRenderProxy() : nullptr;
				if (M)
				{
					Relevance |= M->GetRelevance(Platform);
				}
			}
			bWillEverBeLit = true;
		}

		virtual SIZE_T GetTypeHash() const override
		{
			static size_t Unique;
			return reinterpret_cast<size_t>(&Unique);
		}
		virtual uint32 GetMemoryFootprint() const override { return static_cast<uint32>(sizeof(*this) + Shown.Cards.GetAllocatedSize()); }

		void Show(FCardsShown&& New) { Shown = MoveTemp(New); }

		virtual FPrimitiveViewRelevance GetViewRelevance(const FSceneView* View) const override
		{
			FPrimitiveViewRelevance R;
			R.bDrawRelevance = IsShown(View) && Shown.Cards.Num() > 0;
			R.bDynamicRelevance = true;
			R.bRenderInMainPass = ShouldRenderInMainPass();
			R.bUsesLightingChannels = GetLightingChannelMask() != GetDefaultLightingChannelMask();
			Relevance.SetPrimitiveViewRelevance(R);
			return R;
		}

		virtual void GetDynamicMeshElements(const TArray<const FSceneView*>& Views, const FSceneViewFamily& Family, uint32 Mask, FMeshElementCollector& Collector) const override
		{
			for (int32 V = 0; V < Views.Num(); ++V)
			{
				if (!(Mask & (1u << V)) || Shown.Cards.IsEmpty())
				{
					continue;
				}
				const FSceneView& View = *Views[V];
				const FVector3f Eye(View.ViewMatrices.GetViewOrigin() - Shown.Origin);
				const FVector3f EyeUp(View.GetViewUp());
				const FVector3f Fore(View.GetViewDirection());
				TArray<TPair<float, int32>, TInlineAllocator<512>> Order;
				Order.Reserve(Shown.Cards.Num());
				for (int32 I = 0; I < Shown.Cards.Num(); ++I)
				{
					const FCardShown& C = Shown.Cards[I];
					if (Looks[C.Kind])
					{
						Order.Emplace(FVector3f::DotProduct(C.At - Eye, Fore), I);
					}
				}
				if (Order.IsEmpty())
				{
					continue;
				}
				Order.Sort([](const TPair<float, int32>& A, const TPair<float, int32>& B) { return A.Key > B.Key; });

				FDynamicMeshBuilder Mesh(View.GetFeatureLevel(), 4);
				Mesh.ReserveVertices(Order.Num() * 4);
				Mesh.ReserveTriangles(Order.Num() * 2);
				struct FRun
				{
					uint8 Kind;
					int32 First, Num;
				};
				TArray<FRun, TInlineAllocator<64>> Runs;
				int32 Quads = 0;
				for (const TPair<float, int32>& O : Order)
				{
					const FCardShown& C = Shown.Cards[O.Value];
					FVector3f Back = Eye - C.At;
					const float Far = Back.Size();
					if (Far < 1.f)
					{
						continue;
					}
					Back /= Far;
					FVector3f Right, Up, Mid = C.At;
					if (C.Facing == EWowFacing::Eye)
					{
						Right = FVector3f::CrossProduct(EyeUp, Back).GetSafeNormal(1e-6f, FVector3f::RightVector);
						Up = FVector3f::CrossProduct(Back, Right);
						const float S = FMath::Sin(C.Roll), K = FMath::Cos(C.Roll);
						const FVector3f R = Right * K + Up * S;
						Up = Up * K - Right * S;
						Right = R;
					}
					else
					{
						Up = C.Axis;
						Right = FVector3f::CrossProduct(Up, Back).GetSafeNormal(1e-6f, FVector3f::RightVector);
						if (C.Facing == EWowFacing::Stand)
						{
							Mid += Up * C.HalfTall;
						}
						Back = FVector3f::CrossProduct(Right, Up);
					}
					Right = C.bMirror ? -Right : Right;
					// (A chip that flies past the very eye would hide all there is: within an arm's length it is drawn smaller.)
					const float Kept = static_cast<EWowCard>(C.Kind) == EWowCard::Bits ? FMath::Square(FMath::Clamp(Far / 90.f, 0.f, 1.f)) : 1.f;
					const FVector3f X = Right * C.HalfWide * Kept, Y = Up * C.HalfTall * Kept;
					// (Up the card is up the picture. The binormal is given as up: the sheets' green is so.)
					const FVector3f P[4] = {Mid - X + Y, Mid + X + Y, Mid + X - Y, Mid - X - Y};
					const FVector2f Q[4] = {FVector2f(0.f, 0.f), FVector2f(1.f, 0.f), FVector2f(1.f, 1.f), FVector2f(0.f, 1.f)};
					int32 At[4];
					for (int32 K = 0; K < 4; ++K)
					{
						FDynamicMeshVertex W;
						W.Position = P[K];
						W.Color = C.Colour;
						// (A flame from the side leaves from its picture's left: that is the card's foot.)
						const FVector2f In = C.Kind == static_cast<uint8>(EWowCard::Flash) && C.Facing != EWowFacing::Eye ? FVector2f(1.f - Q[K].Y, Q[K].X) : Q[K];
						W.TextureCoordinate[0] = C.UvA + In * C.Cell;
						W.TextureCoordinate[1] = C.UvB + In * C.Cell;
						W.TextureCoordinate[2] = FVector2f(C.Blend, C.Gain);
						W.TextureCoordinate[3] = FVector2f(C.Soft, C.Seed);
						W.SetTangents(Right, Up, Back);
						At[K] = Mesh.AddVertex(W);
					}
					Mesh.AddTriangle(At[0], At[1], At[2]);
					Mesh.AddTriangle(At[0], At[2], At[3]);
					if (Runs.IsEmpty() || Runs.Last().Kind != C.Kind)
					{
						Runs.Add({C.Kind, Quads, 0});
					}
					++Runs.Last().Num;
					++Quads;
				}
				if (Quads == 0)
				{
					continue;
				}
				FDynamicMeshBuilderSettings Settings;
				Settings.CastShadow = false;
				Settings.bDisableBackfaceCulling = true;
				Settings.bReceivesDecals = false;
				Settings.bUseSelectionOutline = false;
				const FMatrix Place = FTranslationMatrix(Shown.Origin);
				for (const FRun& R : Runs)
				{
					FDynamicMeshDrawOffset Part;
					Part.FirstIndex = static_cast<uint32>(R.First * 6);
					Part.NumPrimitives = static_cast<uint32>(R.Num * 2);
					Part.MinVertexIndex = static_cast<uint32>(R.First * 4);
					Part.MaxVertexIndex = static_cast<uint32>((R.First + R.Num) * 4 - 1);
					Mesh.GetMesh(Place, Place, Looks[R.Kind], SDPG_World, Settings, &Part, V, Collector, FHitProxyId());
				}
			}
		}

	private:
		const FMaterialRenderProxy* Looks[static_cast<int32>(EWowCard::Count)] = {};
		FMaterialRelevance Relevance;
		FCardsShown Shown;
	};

	uint8 AsByte(float V)
	{
		return static_cast<uint8>(FMath::Clamp(FMath::RoundToInt32(V * 255.f), 0, 255));
	}
}

UWowFxCards::UWowFxCards()
{
	PrimaryComponentTick.bCanEverTick = false;
	SetCollisionEnabled(ECollisionEnabled::NoCollision);
	CastShadow = false;
	bReceivesDecals = false;
	SetGenerateOverlapEvents(false);
	bAffectDynamicIndirectLighting = false;
	bAffectDistanceFieldLighting = false;
	bVisibleInReflectionCaptures = false;
	bVisibleInRealTimeSkyCaptures = false;
	Mobility = EComponentMobility::Movable;
}

void UWowFxCards::SetLooks(const TArray<UMaterialInterface*>& InLooks)
{
	Looks = InLooks;
	MarkRenderStateDirty();
}

void UWowFxCards::Add(const FWowCard& Card)
{
	// (The oldest go when there are too many: a match's worth of guns at once.)
	if (Cards.Num() >= Most)
	{
		Cards.RemoveAt(0, 60, EAllowShrinking::No);
	}
	FWowCard& New = Cards.Add_GetRef(Card);
	New.bMirror = IsFilm(Card.Kind) && (++Added * 0x9e3779b9u) >> 31;
}

void UWowFxCards::Step(float DeltaTime, const FVector& Wind)
{
	UWorld* World = GetWorld();
	const float Dt = FMath::Min(DeltaTime, 0.1f);
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowFxDrop), false);
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	for (int32 I = Cards.Num() - 1; I >= 0; --I)
	{
		FWowCard& C = Cards[I];
		if (C.Delay > 0.f)
		{
			C.Delay -= DeltaTime;
			continue;
		}
		C.Age += DeltaTime;
		if (C.Age >= C.Life)
		{
			Cards.RemoveAt(I, 1, EAllowShrinking::No);
			continue;
		}
		if (C.Drag > 0.f)
		{
			// (Toward the wind's own pace, as much of it as takes it.)
			C.Velocity = Wind * C.Wind + (C.Velocity - Wind * C.Wind) * FMath::Exp(-C.Drag * Dt);
		}
		C.Velocity.Z -= C.Gravity * Dt;
		const FVector Move = C.Velocity * Dt;
		C.Roll += C.Spin * Dt;
		if (C.Land == EWowLand::Stain && World && !Move.IsNearlyZero())
		{
			FHitResult Hit;
			if (World->LineTraceSingleByObjectType(Hit, C.At, C.At + Move, Statics, Params))
			{
				if (OnStain)
				{
					OnStain(Hit.ImpactPoint, Hit.ImpactNormal, C.Velocity, C.Wide);
				}
				Cards.RemoveAt(I, 1, EAllowShrinking::No);
				continue;
			}
		}
		C.At += Move;
		if (C.Land == EWowLand::Bounce && C.At.Z < C.Floor && C.Velocity.Z < 0.0)
		{
			C.At.Z = C.Floor;
			C.Velocity = C.Velocity.Z > -60.0 ? FVector::ZeroVector : FVector(C.Velocity.X * 0.45, C.Velocity.Y * 0.45, -C.Velocity.Z * 0.28);
			C.Spin = C.Velocity.IsZero() ? 0.f : C.Spin * 0.5f;
			C.Gravity = C.Velocity.IsZero() ? 0.f : C.Gravity;
		}
	}
	// Drawn again while there is anything, and once more when the last has gone.
	const bool bNow = Cards.Num() > 0 || Passing.Num() > 0;
	if (bNow || bAny)
	{
		MarkRenderDynamicDataDirty();
	}
	bAny = bNow;
}

void UWowFxCards::SendRenderDynamicData_Concurrent()
{
	Super::SendRenderDynamicData_Concurrent();
	if (!SceneProxy)
	{
		return;
	}
	FCardsShown New;
	New.Origin = Cards.Num() ? Cards[0].At : (Passing.Num() ? Passing[0].At : FVector::ZeroVector);
	New.Cards.Reserve(Cards.Num() + Passing.Num());
	const auto Show = [&New](const FWowCard& C) {
		if (C.Delay > 0.f)
		{
			return;
		}
		const float T = FMath::Clamp(C.Age / FMath::Max(C.Life, 0.001f), 0.f, 1.f);
		const float Wide = FMath::Lerp(C.Wide, C.WideTo, C.WideTo == C.Wide ? 0.f : FMath::Pow(T, C.Grow));
		FLinearColor Col = FMath::Lerp(C.From, C.To, T);
		float A = Col.A;
		A *= C.FadeIn > 0.f ? FMath::Clamp(T / C.FadeIn, 0.f, 1.f) : 1.f;
		A *= C.FadeOut > 0.f ? FMath::Clamp((1.f - T) / C.FadeOut, 0.f, 1.f) : 1.f;
		if (A <= 0.002f || Wide <= 0.01f)
		{
			return;
		}
		FCardShown S;
		S.At = FVector3f(C.At - New.Origin);
		S.Axis = FVector3f(C.Facing == EWowFacing::Flown ? C.Velocity.GetSafeNormal(1e-6, FVector::UpVector) : C.Axis);
		S.HalfWide = Wide * 0.5f;
		S.HalfTall = Wide * C.Tall * 0.5f;
		S.Roll = C.Roll;
		// (Square roots: Shaders/WowFx.ush squares them.)
		S.Colour = FColor(AsByte(FMath::Sqrt(Col.R)), AsByte(FMath::Sqrt(Col.G)), AsByte(FMath::Sqrt(Col.B)), AsByte(A));
		const FVector2f Sheet = SheetOf(C.Kind);
		S.Cell = FVector2f(1.f / Sheet.X, 1.f / Sheet.Y);
		S.Blend = C.Kind == EWowCard::Splash ? T : 0.f;
		const auto CellAt = [&Sheet](int32 N) {
			return FVector2f(static_cast<float>(N % static_cast<int32>(Sheet.X)) / Sheet.X, static_cast<float>(N / static_cast<int32>(Sheet.X)) / Sheet.Y);
		};
		if (IsFilm(C.Kind))
		{
			const float F = FMath::Clamp(FMath::Lerp(C.FilmFrom, C.FilmTo, C.Pace == 1.f ? T : FMath::Pow(T, C.Pace)), 0.f, 1.f) * 63.f;
			const int32 N = FMath::Min(62, FMath::FloorToInt32(F));
			S.UvA = CellAt(N);
			S.UvB = CellAt(N + 1);
			S.Blend = F - N;
		}
		else
		{
			S.UvA = S.UvB = CellAt(C.Cell);
		}
		S.Gain = FMath::Lerp(C.Gain, C.GainTo, T);
		S.Soft = C.Soft;
		S.Seed = static_cast<float>(FMath::Fmod(C.At.X * 0.37 + C.At.Y * 0.71 + C.Life * 91.0, 61.0));
		S.Kind = static_cast<uint8>(C.Kind);
		S.Facing = C.Facing;
		S.bMirror = C.bMirror;
		New.Cards.Add(S);
	};
	for (const FWowCard& C : Cards)
	{
		Show(C);
	}
	for (const FWowCard& C : Passing)
	{
		Show(C);
	}
	Passing.Reset();
	LastDrawn = New.Cards.Num();
	FWowCardsProxy* Proxy = static_cast<FWowCardsProxy*>(SceneProxy);
	ENQUEUE_RENDER_COMMAND(WowCards)([Proxy, Data = MoveTemp(New)](FRHICommandListImmediate&) mutable { Proxy->Show(MoveTemp(Data)); });
}

void UWowFxCards::CreateRenderState_Concurrent(FRegisterComponentContext* Context)
{
	// (Made anew, the proxy knows of no card until it is told: else all of them blink.)
	Super::CreateRenderState_Concurrent(Context);
	SendRenderDynamicData_Concurrent();
}

FPrimitiveSceneProxy* UWowFxCards::CreateSceneProxy()
{
	return Looks.Num() ? new FWowCardsProxy(this) : nullptr;
}

FBoxSphereBounds UWowFxCards::CalcBounds(const FTransform& LocalToWorld) const
{
	// Everywhere: what is drawn is chosen card by card.
	return FBoxSphereBounds(LocalToWorld.GetLocation(), FVector(500000.0), 866000.0);
}

void UWowFxCards::GetUsedMaterials(TArray<UMaterialInterface*>& OutMaterials, bool bGetDebugMaterials) const
{
	for (UMaterialInterface* M : Looks)
	{
		if (M)
		{
			OutMaterials.AddUnique(M);
		}
	}
}
