#include "WowTalk.h"

#include <algorithm>
#include <cmath>

namespace Wow::Talk
{

namespace
{
constexpr int Bias = 0x84;
constexpr int Clip = 32635;
}

std::uint8_t EncodeSample(int S)
{
	int Sign = 0;
	if (S < 0)
	{
		Sign = 0x80;
		S = -S;
	}
	S = std::min(S, Clip) + Bias;
	int Exponent = 7;
	for (int Mask = 0x4000; Exponent > 0 && (S & Mask) == 0; Mask >>= 1)
	{
		--Exponent;
	}
	const int Mantissa = (S >> (Exponent + 3)) & 0x0F;
	return static_cast<std::uint8_t>(~(Sign | (Exponent << 4) | Mantissa) & 0xFF);
}

int DecodeSample(std::uint8_t B)
{
	const int V = ~static_cast<int>(B) & 0xFF;
	const int S = ((((V & 0x0F) << 3) + Bias) << ((V >> 4) & 0x07)) - Bias;
	return (V & 0x80) != 0 ? -S : S;
}

std::vector<std::uint8_t> Encode(const std::vector<float>& Samples)
{
	std::vector<std::uint8_t> Out;
	Out.reserve(Samples.size());
	for (const float S : Samples)
	{
		Out.push_back(EncodeSample(std::isfinite(S) ? static_cast<int>(std::clamp(S, -1.f, 1.f) * 32767.f) : 0));
	}
	return Out;
}

std::vector<float> Decode(const std::uint8_t* Data, std::size_t Size)
{
	std::vector<float> Out;
	Out.reserve(Size);
	for (std::size_t I = 0; I < Size; ++I)
	{
		Out.push_back(static_cast<float>(DecodeSample(Data[I])) / 32768.f);
	}
	return Out;
}

void Down::Add(const float* Samples, std::size_t Frames, int Channels, double From, std::vector<float>& Out)
{
	if (Channels < 1 || !(From >= Rate))
	{
		return;
	}
	const double Step = From / Rate;
	for (std::size_t I = 0; I < Frames; ++I)
	{
		double Mono = 0.0;
		for (int C = 0; C < Channels; ++C)
		{
			Mono += static_cast<double>(Samples[I * static_cast<std::size_t>(Channels) + static_cast<std::size_t>(C)]);
		}
		Sum += Mono / Channels;
		++N;
		Pos += 1.0;
		if (Pos >= Step)
		{
			Pos -= Step;
			Out.push_back(static_cast<float>(Sum / N));
			Sum = 0.0;
			N = 0;
		}
	}
}

void Ahead::Add(std::uint8_t Number, const std::uint8_t* Data, std::size_t Size)
{
	if (Size == 0 || Size > static_cast<std::size_t>(Frame))
	{
		return;
	}
	// The whole number from its low byte: the one nearest the newest.
	const int Whole = Newest < 0 ? static_cast<int>(Number) + 256 : Newest + static_cast<int>(static_cast<std::int8_t>(static_cast<std::uint8_t>(Number - (Newest & 0xFF))));
	if (bRunning && Whole < Expect)
	{
		return;  // (its moment is over)
	}
	Newest = std::max(Newest, Whole);
	auto It = Waiting.begin();
	while (It != Waiting.end() && It->Number < Whole)
	{
		++It;
	}
	if (It != Waiting.end() && It->Number == Whole)
	{
		return;
	}
	Waiting.insert(It, {Whole, Decode(Data, Size)});
	while (static_cast<int>(Waiting.size()) > Most)
	{
		Waiting.pop_front();
		Expect = Waiting.front().Number;
	}
	if (!bRunning && static_cast<int>(Waiting.size()) >= Hold)
	{
		bRunning = true;
		Expect = Waiting.front().Number;
		Missed = 0;
		Playing.clear();
		At = 0;
	}
}

float Ahead::Next()
{
	if (!bRunning)
	{
		Loud *= 0.999f;
		return 0.f;
	}
	if (At >= Playing.size())
	{
		if (!Waiting.empty() && Waiting.front().Number <= Expect)
		{
			Playing = std::move(Waiting.front().Sound);
			Waiting.pop_front();
			Missed = 0;
			Fade = 1.f;
		}
		else
		{
			// Lost, or late: the last one again, dying away; after a few there is nobody speaking.
			++Missed;
			if (Missed > 4 || Playing.empty())
			{
				bRunning = false;
				Playing.clear();
				Loud = 0.f;
				return 0.f;
			}
		}
		++Expect;
		At = 0;
	}
	if (Missed > 0)
	{
		Fade = std::max(0.f, Fade - 1.f / static_cast<float>(Frame * 2));
	}
	const float S = Playing[At++] * Fade;
	Loud = std::max(std::fabs(S), Loud * 0.999f);
	return S;
}

bool Hears(const Ear& Speaker, Channel C, const Ear& Listener)
{
	if (Listener.Id == Speaker.Id || Listener.bMutedSpeaker)
	{
		return false;
	}
	if (C == Channel::All)
	{
		return true;
	}
	if (Speaker.Team < 0 || Listener.Team != Speaker.Team)
	{
		return false;
	}
	return C == Channel::Team || Speaker.Squad == 0 || Listener.Squad == Speaker.Squad;
}

} // namespace Wow::Talk
