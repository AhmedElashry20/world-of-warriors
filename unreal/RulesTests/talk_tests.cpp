// Talking (Rules/WowTalk.h): the Godot game's codec's numbers, who hears whom, speech through a line
// that loses, turns round and bunches packets.
#include "harness.h"

#include "../Source/WorldOfWarriors/Rules/WowTalk.h"

#include <vector>

using namespace Wow::Talk;

TEST(talk_codec)
{
	Check(EncodeSample(0) == 0xFF && EncodeSample(32767) == 0x80 && EncodeSample(-32768) == 0x00, "G.711's ends and middle");
	Check(DecodeSample(0xFF) == 0 && DecodeSample(0x80) == 32124 && DecodeSample(0x00) == -32124, "and back");
	for (int B = 0; B < 256; ++B)
	{
		const int S = DecodeSample(static_cast<std::uint8_t>(B));
		Check(DecodeSample(EncodeSample(S)) == S, "every value stays itself");
	}
	double Signal = 0.0;
	double Noise = 0.0;
	for (int I = 0; I < 4000; ++I)
	{
		const int S = static_cast<int>(9000.0 * std::sin(I * 0.31));
		const double E = S - DecodeSample(EncodeSample(S));
		Signal += static_cast<double>(S) * S;
		Noise += E * E;
	}
	Check(10.0 * std::log10(Signal / Noise) > 35.0, "a telephone's clearness");
}

TEST(talk_down_and_up)
{
	// 48 kHz, two channels, in uneven pieces: a 440 Hz tone comes out at 8 kHz with its length and height.
	Down D;
	std::vector<float> Low;
	std::vector<float> In;
	for (int I = 0; I < 48000; ++I)
	{
		const float S = 0.5f * static_cast<float>(std::sin(2.0 * Wow::Math::Pi * 440.0 * I / 48000.0));
		In.push_back(S);
		In.push_back(S);
	}
	for (std::size_t At = 0; At < 48000;)
	{
		const std::size_t N = std::min<std::size_t>(48000 - At, 137 + At % 512);
		D.Add(In.data() + At * 2, N, 2, 48000.0, Low);
		At += N;
	}
	Check(Low.size() == 8000, "a second of sound (" + std::to_string(Low.size()) + ")");
	int Crossings = 0;
	for (std::size_t I = 1; I < Low.size(); ++I)
	{
		Crossings += (Low[I - 1] < 0.f) != (Low[I] < 0.f) ? 1 : 0;
	}
	Check(Crossings > 870 && Crossings < 890, "of the same tone");
	Up U;
	std::vector<float> High(48000);
	std::size_t Used = 0;
	U.Fill(High.data(), High.size(), 48000.0, [&]() { return Used < Low.size() ? Low[Used++] : 0.f; });
	Check(Used >= 7998 && Used <= 8002, "and up again at the same pace");
	std::vector<float> Bad;
	D.Add(In.data(), 100, 0, 48000.0, Bad);
	D.Add(In.data(), 100, 1, 0.0, Bad);
	Check(Bad.empty(), "a microphone with no channels or no rate says nothing");
}

TEST(talk_on_a_bad_line)
{
	const auto Say = [](float V) { return Encode(std::vector<float>(static_cast<std::size_t>(Frame), V)); };
	Ahead A;
	auto P = Say(0.5f);
	A.Add(250, P.data(), P.size());
	Check(!A.IsSpeaking() && A.Next() == 0.f, "one packet in hand is not enough to start");
	A.Add(252, P.data(), P.size());
	A.Add(251, P.data(), P.size());  // (turned round on the way)
	for (int I = 0; I < 3 * Frame; ++I)
	{
		Near(A.Next(), 0.5, "whole and in order", 0.02);
	}
	// Two lost, then on, over the end of the counter: a dying tone between, then as before.
	A.Add(255, P.data(), P.size());
	A.Add(0, P.data(), P.size());
	A.Add(1, P.data(), P.size());
	float Least = 1.f;
	for (int I = 0; I < 2 * Frame; ++I)
	{
		Least = std::min(Least, A.Next());
	}
	Check(Least < 0.05f && A.IsSpeaking(), "the gap fades");
	for (int I = 0; I < 3 * Frame; ++I)
	{
		Near(A.Next(), 0.5, "then on", 0.02);
	}
	for (int I = 0; I < 10 * Frame; ++I)
	{
		A.Next();
	}
	Check(!A.IsSpeaking(), "silence: nobody speaking");
	for (int I = 2; I < 60; ++I)
	{
		A.Add(static_cast<std::uint8_t>(I), P.data(), P.size());
	}
	int Left = 0;
	while (A.IsSpeaking() && Left < 100 * Frame)
	{
		A.Next();
		++Left;
	}
	Check(Left <= (Ahead::Most + 5) * Frame, "a stall's worth is not played late");
	A.Add(7, nullptr, 0);
	const std::vector<std::uint8_t> Long(static_cast<std::size_t>(Frame) + 1, 0);
	A.Add(8, Long.data(), Long.size());
	Check(!A.IsSpeaking(), "empty and overlong ones are dropped");
}

TEST(talk_who_hears)
{
	const Ear Me{1, 0, 3, false};
	const Ear Mate{2, 0, 3, false};
	const Ear Side{3, 0, 0, false};
	const Ear Foe{4, 1, 3, false};
	const Ear Deaf{5, 0, 3, true};
	Check(Hears(Me, Channel::Squad, Mate) && !Hears(Me, Channel::Squad, Side) && !Hears(Me, Channel::Squad, Foe), "the squad on one's own side");
	Check(Hears(Me, Channel::Team, Side) && !Hears(Me, Channel::Team, Foe), "the side");
	Check(Hears(Me, Channel::All, Foe) && !Hears(Me, Channel::All, Me), "everybody but oneself");
	Check(!Hears(Me, Channel::All, Deaf), "nobody who muted them");
	const Ear Alone{6, 0, 0, false};
	Check(Hears(Alone, Channel::Squad, Side), "no squad: the side");
	const Ear Free{7, -1, 0, false};
	Check(!Hears(Free, Channel::Team, Ear{8, -1, 0, false}) && Hears(Free, Channel::All, Ear{8, -1, 0, false}), "no sides: only to all");
}
