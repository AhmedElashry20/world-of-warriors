#include "WowVoice.h"

namespace Wow::Voice
{

namespace
{
const int Steps[89] = {7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
	130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411,
	1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487,
	12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767};
const int IndexMove[16] = {-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8};
constexpr std::size_t Block = 256;
constexpr std::size_t PerBlock = (Block - 4) * 2 + 1;

int Clamp(int V, int Lo, int Hi)
{
	return V < Lo ? Lo : (V > Hi ? Hi : V);
}

std::uint32_t U32(const std::uint8_t* P)
{
	return static_cast<std::uint32_t>(P[0]) | (static_cast<std::uint32_t>(P[1]) << 8) | (static_cast<std::uint32_t>(P[2]) << 16)
		| (static_cast<std::uint32_t>(P[3]) << 24);
}
} // namespace

bool Decode(const std::uint8_t* Data, std::size_t Size, int& Rate, std::vector<std::int16_t>& Out)
{
	Out.clear();
	if (!Data || Size < 12 || Data[0] != 'W' || Data[1] != 'V' || Data[2] != 'A' || Data[3] != '1')
	{
		return false;
	}
	const std::uint32_t R = U32(Data + 4);
	const std::uint32_t Count = U32(Data + 8);
	if (R < 4000 || R > 48000 || Count > MaxSamples)
	{
		return false;
	}
	Out.reserve(Count);
	std::size_t Pos = 12;
	while (Pos + 4 <= Size && Out.size() < Count)
	{
		int Pred = static_cast<std::int16_t>(static_cast<std::uint16_t>(Data[Pos] | (Data[Pos + 1] << 8)));
		int Index = Data[Pos + 2];
		if (Index > 88)
		{
			Out.clear();
			return false;
		}
		const std::size_t End = Pos + Block < Size ? Pos + Block : Size;
		const std::size_t BlockStart = Out.size();
		Out.push_back(static_cast<std::int16_t>(Pred));
		for (std::size_t I = Pos + 4; I < End; ++I)
		{
			for (int Half = 0; Half < 2; ++Half)
			{
				if (Out.size() >= Count || Out.size() - BlockStart >= PerBlock)
				{
					break;
				}
				const int Code = Half == 0 ? (Data[I] & 0x0F) : (Data[I] >> 4);
				const int Step = Steps[Index];
				int Diff = Step >> 3;
				if (Code & 4)
				{
					Diff += Step;
				}
				if (Code & 2)
				{
					Diff += Step >> 1;
				}
				if (Code & 1)
				{
					Diff += Step >> 2;
				}
				Pred = Clamp((Code & 8) ? Pred - Diff : Pred + Diff, -32768, 32767);
				Index = Clamp(Index + IndexMove[Code], 0, 88);
				Out.push_back(static_cast<std::int16_t>(Pred));
			}
		}
		Pos = End;
	}
	if (Out.size() != Count)
	{
		Out.clear();
		return false;
	}
	Rate = static_cast<int>(R);
	return true;
}

bool Gather::Add(int Line, int Part, int Parts, const std::uint8_t* Data, std::size_t Size)
{
	if (Parts < 1 || Part < 0 || Part >= Parts || (Size > 0 && !Data))
	{
		Reset();
		return false;
	}
	if (Part == 0)
	{
		Reset();
		Current = Line;
	}
	else if (Line != Current || Part != Next)
	{
		Reset();
		return false;
	}
	if (Buf.size() + Size > MaxBytes)
	{
		Reset();
		return false;
	}
	Buf.insert(Buf.end(), Data, Data + Size);
	Next = Part + 1;
	if (Next == Parts)
	{
		Current = -1;
		Next = 0;
		return true;
	}
	return false;
}

void Gather::Reset()
{
	Current = -1;
	Next = 0;
	Buf.clear();
}

} // namespace Wow::Voice
