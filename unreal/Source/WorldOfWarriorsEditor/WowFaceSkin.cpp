// The men's skin (UWowFaceLibrary::BakeSkin): a photograph of a head laid on the archetype's texture.
#include "WowFaceLibrary.h"

#include "Async/ParallelFor.h"
#include "DNAReader.h"
#include "Engine/SkeletalMesh.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "WowFaceMath.h"

using namespace WowFace;

namespace
{
	// A picture as linear colour, read between its points.
	struct FPicture
	{
		TArray<FLinearColor> Of;
		int32 W = 0;
		int32 H = 0;

		bool Read(const FString& File, bool bColour)
		{
			FImage I;
			if (!FImageUtils::LoadImage(*File, I))
			{
				return false;
			}
			I.ChangeFormat(ERawImageFormat::BGRA8, EGammaSpace::sRGB);
			W = I.SizeX;
			H = I.SizeY;
			for (const FColor& C : I.AsBGRA8())
			{
				Of.Add(bColour ? FLinearColor(C) : C.ReinterpretAsLinear());
			}
			return true;
		}

		FLinearColor At(FVector2f UV) const
		{
			const float X = FMath::Clamp(UV.X * W - 0.5f, 0.f, W - 1.001f), Y = FMath::Clamp(UV.Y * H - 0.5f, 0.f, H - 1.001f);
			const int32 I = FMath::FloorToInt32(X), J = FMath::FloorToInt32(Y);
			const FLinearColor A = FMath::Lerp(Of[J * W + I], Of[J * W + I + 1], X - I);
			const FLinearColor B = FMath::Lerp(Of[(J + 1) * W + I], Of[(J + 1) * W + I + 1], X - I);
			return FMath::Lerp(A, B, Y - J);
		}
	};

	bool Write(const TArray<FColor>& Of, int32 Size, const FString& File)
	{
		return FImageUtils::SaveImageByExtension(*File, FImageView(Of.GetData(), Size, Size, EGammaSpace::sRGB));
	}

	// Blurs values where `Share` says there are any (three box blurs make a round one).
	template <typename T>
	void Blur(TArray<T>& Of, TArray<float>& Share, int32 Size, int32 Wide)
	{
		for (int32 K = 0; K < Of.Num(); ++K)
		{
			Of[K] = Of[K] * Share[K];
		}
		TArray<T> Next;
		TArray<float> NextShare;
		Next.SetNumUninitialized(Of.Num());
		NextShare.SetNumUninitialized(Of.Num());
		for (int32 Pass = 0; Pass < 6; ++Pass)
		{
			const int32 Along = Pass % 2 ? Size : 1, Across = Pass % 2 ? 1 : Size;
			ParallelFor(Size, [&](int32 Row)
			{
				T Sum = Of[Row * Across] * 0.f;
				float All = 0.f;
				for (int32 K = -Wide; K < Size; ++K)
				{
					if (K + Wide < Size)
					{
						Sum += Of[Row * Across + (K + Wide) * Along];
						All += Share[Row * Across + (K + Wide) * Along];
					}
					if (K - Wide - 1 >= 0)
					{
						Sum += Of[Row * Across + (K - Wide - 1) * Along] * -1.f;
						All -= Share[Row * Across + (K - Wide - 1) * Along];
					}
					if (K >= 0)
					{
						Next[Row * Across + K * Along] = Sum * (1.f / (2 * Wide + 1));
						NextShare[Row * Across + K * Along] = FMath::Max(0.f, All / (2 * Wide + 1));
					}
				}
			});
			Swap(Of, Next);
			Swap(Share, NextShare);
		}
		for (int32 K = 0; K < Of.Num(); ++K)
		{
			Of[K] = Of[K] * (1.f / FMath::Max(Share[K], 1e-5f));
		}
	}

	float Bright(const FLinearColor& C)
	{
		return C.R * 0.3f + C.G * 0.59f + C.B * 0.11f;
	}
}

bool UWowFaceLibrary::BakeSkin(USkeletalMesh* Man, FName Slot, FVector4 Within, const TArray<FVector2D>& ManAt, const TArray<int32>& HeadVertices,
	const FString& File, const FString& Folder, const FWowSkinWish& Wish, const FString& Out)
{
	const TSharedPtr<IDNAReader> Dna = Archetype();
	FFitted Face;
	FPicture Photo, Bump, Rough;
	if (!Man || !Dna || !Face.Read(*Dna, File) || !Photo.Read(Folder / TEXT("head_albedo.jpg"), true) || !Bump.Read(Folder / TEXT("head_normal.png"), false)
		|| !Rough.Read(Folder / TEXT("head_rough.jpg"), false))
	{
		return false;
	}
	const FSkin Head = ReadDna(*Dna, 0);
	FSkin His = ReadSlot(*Man, Slot, Within);
	const TArrayView<const FVector3f> At = Face.Of(0);
	TArray<FVector3f> From, To;
	for (int32 K = 0; K < ManAt.Num(); ++K)
	{
		From.Add(AtUV(His, FVector2f(ManAt[K])));
		To.Add(Head.At[HeadVertices[K]]);
	}
	const FTransform3f Move = Laid(From, To);
	for (FVector3f& V : His.At)
	{
		V = Move.TransformPosition(V);
	}
	// Which point of his photograph each vertex shows, and how sure that is.
	const FNearest Near(His.At, His.Faces);
	TArray<FVector3f> Shows;
	Shows.SetNumZeroed(At.Num());
	ParallelFor(At.Num(), [&](int32 K)
	{
		int32 F;
		FVector3f Share;
		if (Near.Find(At[K], 2.5f, F, Share))
		{
			const FVector2f UV = His.UV[F * 3] * Share.X + His.UV[F * 3 + 1] * Share.Y + His.UV[F * 3 + 2] * Share.Z;
			const FVector3f Q = Blend<FVector3f>(His.At, His.Faces[F], Share);
			const float Front = FMath::SmoothStep(-3.5f, 0.5f, At[K].Y);
			Shows[K] = FVector3f(UV.X, UV.Y, 1.f) * FMath::Max(1e-4f, Front * (1.f - FMath::SmoothStep(0.5f, 1.6f, FVector3f::Dist(Q, At[K]))));
		}
	});
	const TArray<TArray<int32>> Round = Neighbours(At.Num(), Head.Faces);
	Smooth(Shows, Round, 3);
	TArray<FVector2f> UV;
	TArray<float> Sure;
	for (FVector3f& V : Shows)
	{
		UV.Add(V.Z > 0.f ? FVector2f(V.X, V.Y) / V.Z : FVector2f(0.5f, 0.3f));
		Sure.Add(V.Z);
	}
	// (The landmarks are known: what is off at them is put right round them.)
	TArray<FVector2f> Off;
	for (int32 K = 0; K < ManAt.Num(); ++K)
	{
		Off.Add(FVector2f(ManAt[K]) - UV[HeadVertices[K]]);
	}
	TArray<FVector2f> Right = UV;
	ParallelFor(At.Num(), [&](int32 K)
	{
		FVector2f All = FVector2f::ZeroVector;
		float Sum = 0.6f;
		for (int32 L = 0; L < Off.Num(); ++L)
		{
			const float W = FMath::Exp(-FVector3f::DistSquared(Head.At[K], Head.At[HeadVertices[L]]) / (2.f * 0.5f * 0.5f));
			All += Off[L] * W;
			Sum += W;
		}
		Right[K] += All / Sum;
	});
	// The photograph on the archetype's map.
	const int32 Size = Wish.Size;
	TArray<FLinearColor> Skin, Bumps;
	TArray<float> Share, Used;
	Skin.Init(FLinearColor::Black, Size * Size);
	Bumps.Init(FLinearColor(0.5f, 0.5f, 1.f, 0.6f), Size * Size);
	Share.SetNumZeroed(Size * Size);
	Used.SetNumZeroed(Size * Size);
	ParallelFor(Head.Faces.Num(), [&](int32 F)
	{
		const FIntVector3& T = Head.Faces[F];
		const FVector2f A = Head.UV[F * 3] * Size, B = Head.UV[F * 3 + 1] * Size, C = Head.UV[F * 3 + 2] * Size;
		const float Area = FVector2f::CrossProduct(B - A, C - A);
		if (FMath::Abs(Area) < 1e-6f)
		{
			return;
		}
		// (A little over each edge, for the seams.)
		const FIntPoint Lo(FMath::FloorToInt32(FMath::Min3(A.X, B.X, C.X)) - 2, FMath::FloorToInt32(FMath::Min3(A.Y, B.Y, C.Y)) - 2);
		const FIntPoint Hi(FMath::CeilToInt32(FMath::Max3(A.X, B.X, C.X)) + 2, FMath::CeilToInt32(FMath::Max3(A.Y, B.Y, C.Y)) + 2);
		for (int32 Y = FMath::Max(0, Lo.Y); Y < FMath::Min(Size, Hi.Y); ++Y)
		{
			for (int32 X = FMath::Max(0, Lo.X); X < FMath::Min(Size, Hi.X); ++X)
			{
				const FVector2f P(X + 0.5f, Y + 0.5f);
				const FVector3f W(FVector2f::CrossProduct(B - P, C - P) / Area, FVector2f::CrossProduct(C - P, A - P) / Area, FVector2f::CrossProduct(A - P, B - P) / Area);
				const float In = FMath::Min3(W.X, W.Y, W.Z);
				const float Edge = 2.f * FMath::Sqrt(1.f / FMath::Abs(Area)) + 0.01f;
				const int32 K = Y * Size + X;
				const float Good = In >= 0.f ? 1.f : 0.5f;
				if (In < -Edge || Used[K] >= Good)
				{
					continue;
				}
				Used[K] = Good;
				const FVector2f Q = Right[T.X] * W.X + Right[T.Y] * W.Y + Right[T.Z] * W.Z;
				Skin[K] = Photo.At(Q);
				Bumps[K] = Bump.At(Q);
				Bumps[K].A = Rough.At(Q).R;
				Share[K] = FMath::Clamp(Sure[T.X] * W.X + Sure[T.Y] * W.Y + Sure[T.Z] * W.Z, 0.f, 1.f);
			}
		}
	});
	// What his skin is on the whole: by the cheeks and the nose.
	FLinearColor Mean = FLinearColor::Black;
	float Count = 0.f;
	for (int32 Y = 0; Y < Size; ++Y)
	{
		for (int32 X = 0; X < Size; ++X)
		{
			const FVector2f P((X + 0.5f) / Size, (Y + 0.5f) / Size);
			if (P.Y > 0.4f && P.Y < 0.48f && FMath::Abs(P.X - 0.5f) < 0.16f && Share[Y * Size + X] > 0.9f)
			{
				Mean += Skin[Y * Size + X];
				Count += 1.f;
			}
		}
	}
	Mean = Mean / FMath::Max(Count, 1.f);
	// The hair of the photograph on the brow, the temples and over the ears is flat paint: taken off, his tone there.
	ParallelFor(Size, [&](int32 Y)
	{
		for (int32 X = 0; X < Size; ++X)
		{
			const FVector2f P((X + 0.5f) / Size, (Y + 0.5f) / Size);
			const float Off_ = FMath::Abs(P.X - 0.5f), L = Bright(Skin[Y * Size + X]) / FMath::Max(Bright(Mean), 1e-4f);
			const float Brow = (1.f - FMath::SmoothStep(0.265f, 0.295f, P.Y)) * (1.f - FMath::SmoothStep(0.55f, 0.8f, L));
			const float Ear = FMath::SmoothStep(0.355f, 0.375f, Off_) * FMath::SmoothStep(0.30f, 0.33f, P.Y) * (1.f - FMath::SmoothStep(0.55f, 0.58f, P.Y));
			const float Temple = FMath::SmoothStep(0.27f, 0.30f, Off_) * (1.f - FMath::SmoothStep(0.40f, 0.44f, P.Y));
			Share[Y * Size + X] *= 1.f - FMath::Max3(Brow, Ear, Temple);
		}
	});
	// The wide light and shade of the photograph's day, to be taken out.
	TArray<float> Wide, WideShare;
	for (int32 K = 0; K < Skin.Num(); ++K)
	{
		const float L = Bright(Skin[K]);
		// (Not by his beard, brows and nostrils: those are his, not the light.)
		WideShare.Add(Share[K] * FMath::SmoothStep(0.45f, 0.75f, L / Bright(Mean)));
		Wide.Add(L);
	}
	Blur(Wide, WideShare, Size, Size / 24);
	// The finest of it, for the relief of pores and lines.
	TArray<float> Fine, FineShare, Mid, MidShare;
	for (int32 K = 0; K < Skin.Num(); ++K)
	{
		Fine.Add(FMath::Loge(FMath::Max(0.003f, Bright(Skin[K]))));
		FineShare.Add(Share[K] > 0.02f ? 1.f : 1e-3f);
	}
	Mid = Fine;
	MidShare = FineShare;
	Blur(Fine, FineShare, Size, 1);
	Blur(Mid, MidShare, Size, Size / 256);
	const FLinearColor Tone(Wish.Tone);
	const FLinearColor Hair(Wish.Hair);
	const FLinearColor Gain(Tone.R / Mean.R, Tone.G / Mean.G, Tone.B / Mean.B);
	// What his skin is where no photograph shows it: as the whole of what is shown, not only the redder nose and cheeks.
	FLinearColor Whole = FLinearColor::Black;
	float Seen = 0.f;
	for (int32 K = 0; K < Skin.Num(); K += 7)
	{
		const FVector2f P((K % Size + 0.5f) / Size, (K / Size + 0.5f) / Size);
		const float L = Bright(Skin[K]) / Bright(Mean);
		if (Share[K] > 0.95f && L > 0.7f && L < 1.6f && BeardAt(P) <= 0.f && LipsAt(P) <= 0.f)
		{
			Whole += Skin[K] * FMath::Pow(FMath::Clamp(Bright(Mean) / FMath::Max(Wide[K], 1e-3f), 0.5f, 2.f), Wish.Even) * Gain;
			Seen += 1.f;
		}
	}
	const FLinearColor Even = Seen > 100.f ? Whole / Seen : Tone;
	TArray<FColor> D, N, M;
	D.SetNumUninitialized(Size * Size);
	N.SetNumUninitialized(Size * Size);
	M.SetNumUninitialized(Size * Size);
	ParallelFor(Size, [&](int32 Y)
	{
		for (int32 X = 0; X < Size; ++X)
		{
			const int32 K = Y * Size + X;
			const FVector2f P((X + 0.5f) / Size, (Y + 0.5f) / Size);
			const float Known = FMath::SmoothStep(0.f, 1.f, Share[K]);
			const float Light = FMath::Pow(FMath::Clamp(Bright(Mean) / FMath::Max(Wide[K], 1e-3f), 0.5f, 2.f), Wish.Even * FMath::SmoothStep(0.f, 0.2f, WideShare[K]));
			FLinearColor C = Skin[K] * Light * Gain;
			// Where there is no photograph: his tone, blotched as skin is.
			const float Blotch = Noise(P * 26.f, Wish.Seed) * 0.5f + Noise(P * 61.f, Wish.Seed + 1) * 0.3f + Noise(P * 170.f, Wish.Seed + 2) * 0.2f;
			const FLinearColor Plain(Even.R * (1.f + 0.08f * Blotch), Even.G * (0.98f + 0.11f * Blotch), Even.B * (0.97f + 0.13f * Blotch));
			// (The mouth's and the lids' insides have their own place in the corners.)
			const float Lips = LipsAt(P);
			const float Inner = P.Y < 0.15f && FMath::Abs(P.X - 0.5f) > 0.4f && Share[K] > 0.f && ScalpAt(P) > 0.f && (P.Y < 0.06f || FMath::Abs(P.X - 0.5f) > 0.455f) ? 1.f : 0.f;
			C = FMath::Lerp(FMath::Lerp(Plain, FLinearColor(Tone.R * 0.72f, Tone.G * 0.48f, Tone.B * 0.5f), Lips), C, Known);
			// (A dark man's lips, dry in his photograph, came out grey: his own colour back into them.)
			C = FMath::Lerp(C, FLinearColor(Tone.R * 0.78f, Tone.G * 0.52f, Tone.B * 0.5f), 0.7f * Lips * (1.f - FMath::SmoothStep(0.1f, 0.3f, Bright(Tone))));
			C = FMath::Lerp(C, FLinearColor(0.09f, 0.02f, 0.018f), Inner);
			const float Grain = Noise(P * 700.f, Wish.Seed + 5) * 0.5f + Noise(P * 1500.f, Wish.Seed + 6) * 0.5f;
			C *= 1.f + 0.07f * Grain;
			// Hair under the skin.
			const float Dots = FMath::Clamp(0.5f + 1.2f * Noise(P * 900.f, Wish.Seed + 7), 0.f, 1.f);
			const float Grown = FMath::Clamp(BeardAt(P) * Wish.Beard + MoustacheAt(P) * (Wish.Beard > 0.2f ? 1.f : 1.f - FMath::SmoothStep(0.575f, 0.602f, P.Y)) * Wish.Moustache, 0.f, 1.f);
			const float Brow = BrowAt(P) * Wish.Brows;
			const float Crop = ScalpAt(P) * Wish.Scalp * (1.f - Inner);
			C = FMath::Lerp(C, FMath::Lerp(Hair, C, 0.12f), FMath::Clamp(Grown * (0.45f + 0.55f * Dots) + Brow * (0.6f + 0.4f * Dots) + Crop * (0.82f + 0.3f * Dots), 0.f, 0.96f));
			// (Cropped close: the skin hardly shows between the hairs, and what light gets in stays in.)
			C = FMath::Lerp(C, Hair * (0.42f + 0.3f * Dots), 0.85f * Crop);
			C.A = 1.f;
			D[K] = C.GetClamped().ToFColorSRGB();
			// The relief: his own, and what the fine of the photograph tells.
			const auto Height = [&](int32 I, int32 J)
			{
				const int32 L = FMath::Clamp(J, 0, Size - 1) * Size + FMath::Clamp(I, 0, Size - 1);
				return (Fine[L] - Mid[L]) * Share[L];
			};
			const FVector2f Slope((Height(X + 1, Y) - Height(X - 1, Y)), (Height(X, Y + 1) - Height(X, Y - 1)));
			const float Bare = 1.f - 0.7f * FMath::Clamp(Grown + Brow + Crop, 0.f, 1.f);
			FVector3f Way((Bumps[K].R * 2.f - 1.f) * Known * 0.8f - Slope.X * 1.6f * Bare, (Bumps[K].G * 2.f - 1.f) * Known * 0.8f - Slope.Y * 1.6f * Bare, 1.f);
			Way.Normalize();
			N[K] = FColor(static_cast<uint8>((Way.X * 0.5f + 0.5f) * 255.f), static_cast<uint8>((Way.Y * 0.5f + 0.5f) * 255.f), static_cast<uint8>((Way.Z * 0.5f + 0.5f) * 255.f));
			const float Dull = FMath::Clamp(0.5f + (Bumps[K].A - 0.5f) * 0.5f * Known + 0.05f * Blotch, 0.f, 1.f);
			M[K] = FColor(static_cast<uint8>(Dull * 255.f), static_cast<uint8>(FMath::Clamp(Grown + Brow + Crop, 0.f, 1.f) * 255.f), static_cast<uint8>(Lips * 255.f));
		}
	});
	return Write(D, Size, Out + TEXT("_D.png")) && Write(N, Size, Out + TEXT("_N.png")) && Write(M, Size, Out + TEXT("_M.png"));
}
