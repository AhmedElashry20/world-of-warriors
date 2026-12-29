#include "Fx/WowFxSurfaces.h"

#include "Algo/BinarySearch.h"
#include "Misc/FileHelper.h"

Wow::Fx::Surface UWowFxSurfaces::At(const FVector& Where, const FVector& Normal, float& Light) const
{
	const FVector A = Normal.GetAbs();
	const int32 Side = A.Z >= A.X && A.Z >= A.Y ? 0 : A.X >= A.Y ? 1 : 2;
	const FIntVector Mid(FMath::FloorToInt32(Where.X / Cell), FMath::FloorToInt32(Where.Y / Cell), FMath::FloorToInt32(Where.Z / Cell));
	// The nearest square that holds a face looking the same way, then one looking any way.
	for (int32 Pass = 0; Pass < 2; ++Pass)
	{
		double Best = 1e18;
		uint8 Found = 0;
		for (int32 X = -1; X <= 1; ++X)
		{
			for (int32 Y = -1; Y <= 1; ++Y)
			{
				for (int32 Z = -1; Z <= 1; ++Z)
				{
					const FIntVector C = Mid + FIntVector(X, Y, Z);
					const double D = FVector::DistSquared((FVector(C) + FVector(0.5)) * Cell, Where);
					if (D >= Best)
					{
						continue;
					}
					for (int32 S = 0; S < 3; ++S)
					{
						if (Pass == 0 && S != Side)
						{
							continue;
						}
						const int32 I = Algo::BinarySearch(Keys, KeyOf(C, S));
						if (I != INDEX_NONE && Kinds.IsValidIndex(I))
						{
							Best = D;
							Found = Kinds[I];
						}
					}
				}
			}
		}
		if (Best < 1e17)
		{
			Light = static_cast<float>(Found >> 4) / 15.f;
			return static_cast<Wow::Fx::Surface>(Found & 15);
		}
	}
	return Wow::Fx::Surface::None;
}

bool UWowFxSurfaces::Read(const FString& File)
{
	TArray<uint8> All;
	if (!FFileHelper::LoadFileToArray(All, *File) || All.Num() < 4)
	{
		return false;
	}
	int32 N = 0;
	FMemory::Memcpy(&N, All.GetData(), 4);
	if (N < 0 || All.Num() != 4 + N * 9)
	{
		return false;
	}
	Keys.SetNumUninitialized(N);
	Kinds.SetNumUninitialized(N);
	FMemory::Memcpy(Keys.GetData(), All.GetData() + 4, static_cast<SIZE_T>(N) * 8);
	FMemory::Memcpy(Kinds.GetData(), All.GetData() + 4 + static_cast<SIZE_T>(N) * 8, N);
	return true;
}
