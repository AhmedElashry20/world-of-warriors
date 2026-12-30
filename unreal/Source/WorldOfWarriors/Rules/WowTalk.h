// World of Warriors: talking to each other, standard C++ (the Godot game's core/net/voice_codec.gd,
// with its numbers). Speech is brought down to 8 kHz, a telephone's, and coded a byte a sample (G.711
// mu-law): 8 kB a second a speaker while the key is held, no library to license, the same on every
// device. The server decides who hears a packet, whatever its sender says.
#pragma once

#include <cstddef>
#include <cstdint>
#include <deque>
#include <vector>

namespace Wow::Talk
{

constexpr int Rate = 8000;
constexpr int Frame = 320;  // samples in a packet: 40 ms

enum class Channel : std::uint8_t
{
	Team,
	All,
	Squad,
};

std::uint8_t EncodeSample(int S);
int DecodeSample(std::uint8_t B);
std::vector<std::uint8_t> Encode(const std::vector<float>& Samples);
std::vector<float> Decode(const std::uint8_t* Data, std::size_t Size);

// A microphone's sound (any rate, its channels interleaved) as mono at Rate, across calls.
class Down
{
public:
	void Add(const float* Samples, std::size_t Frames, int Channels, double From, std::vector<float>& Out);

private:
	double Pos = 0.0;
	double Sum = 0.0;
	int N = 0;
};

// Rate up to the speaker's own, in between by straight lines, across calls.
class Up
{
public:
	// `Next` gives one more sample at Rate (silence when there is none).
	template <typename F>
	void Fill(float* Out, std::size_t Frames, double To, F&& Next)
	{
		const double Step = static_cast<double>(Rate) / To;
		for (std::size_t I = 0; I < Frames; ++I)
		{
			while (At >= 1.0)
			{
				A = B;
				B = Next();
				At -= 1.0;
			}
			Out[I] = A + (B - A) * static_cast<float>(At);
			At += Step;
		}
	}

private:
	double At = 1.0;
	float A = 0.f;
	float B = 0.f;
};

// One speaker's packets on their way to the ear: put in order, a moment kept in hand so that a late one
// does not break the word, a lost one faded over, a long silence not waited through.
class Ahead
{
public:
	static constexpr int Hold = 2;   // packets in hand before it starts (80 ms)
	static constexpr int Most = 12;  // more than this waiting: the oldest go (it had fallen behind)

	void Add(std::uint8_t Number, const std::uint8_t* Data, std::size_t Size);
	float Next();  // one sample at Rate
	bool IsSpeaking() const { return bRunning; }
	float Loudness() const { return Loud; }

private:
	struct Packet
	{
		int Number = 0;
		std::vector<float> Sound;
	};
	std::deque<Packet> Waiting;
	std::vector<float> Playing;
	std::size_t At = 0;
	int Expect = -1;      // the number to play next, unwrapped
	int Newest = -1;
	bool bRunning = false;
	int Missed = 0;
	float Fade = 0.f;
	float Loud = 0.f;
};

// Whoever might hear, and the one who speaks: a side (-1: none, everybody for himself), a squad (0:
// none), and whether this ear has muted the speaker.
struct Ear
{
	int Id = 0;
	int Team = -1;
	int Squad = 0;
	bool bMutedSpeaker = false;
};
// Squad reaches the speaker's squad on his own side (with no squad: his side); Team his side; nobody
// hears himself, or one he muted.
bool Hears(const Ear& Speaker, Channel C, const Ear& Listener);

} // namespace Wow::Talk
