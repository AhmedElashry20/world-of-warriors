// The Living World's spoken lines: the backend's IMA ADPCM (data/voice_fixture.wva, made by
// backend/app/adpcm.py and kept equal to it by backend/tests/test_voice.py) decoded here, and the
// relay's parts put back together.
#include "../Source/WorldOfWarriors/Rules/WowVoice.h"
#include "harness.h"

#include <cmath>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

using namespace Wow;

namespace
{
std::vector<std::uint8_t> Fixture()
{
	std::string Dir = __FILE__;
	Dir = Dir.substr(0, Dir.find_last_of("/\\") + 1);
	std::ifstream F(Dir + "data/voice_fixture.wva", std::ios::binary);
	return std::vector<std::uint8_t>((std::istreambuf_iterator<char>(F)), std::istreambuf_iterator<char>());
}

// The backend test's signal (test_voice.py tone()).
double Tone(int I, int N)
{
	const double Pi = 3.14159265358979323846;
	return std::trunc(9000.0 * std::sin(2.0 * Pi * 440.0 * I / 16000.0) * (1.0 - static_cast<double>(I) / N)
		+ 4000.0 * std::sin(2.0 * Pi * 1250.0 * I / 16000.0));
}
} // namespace

TEST(voice_decodes_the_backends_lines)
{
	const std::vector<std::uint8_t> Data = Fixture();
	Check(Data.size() > 12, "the fixture is there");
	if (Data.size() <= 40)
	{
		return;  // (Nothing to decode: the checks below would index an empty stream.)
	}
	int Rate = 0;
	std::vector<std::int16_t> S;
	Check(Voice::Decode(Data.data(), Data.size(), Rate, S), "decodes");
	Check(Rate == 16000 && S.size() == 1200, "16 kHz, 1200 samples");
	if (S.size() < 1200)
	{
		return;
	}
	double Sig = 0.0;
	double Err = 0.0;
	for (int I = 0; I < 1200; ++I)
	{
		const double T = Tone(I, 1200);
		Sig += T * T;
		Err += (T - S[static_cast<size_t>(I)]) * (T - S[static_cast<size_t>(I)]);
	}
	Check(10.0 * std::log10(Sig / std::max(Err, 1.0)) > 20.0, "the signal back, speech-quality");
	Check(S[0] == static_cast<std::int16_t>(Tone(0, 1200)), "a block starts with its own sample");

	Check(!Voice::Decode(Data.data(), Data.size() - 40, Rate, S) && S.empty(), "cut short: refused");
	std::vector<std::uint8_t> Bad = Data;
	Bad[0] = 'X';
	Check(!Voice::Decode(Bad.data(), Bad.size(), Rate, S), "not a WVA1 stream");
	Bad = Data;
	Bad[14] = 200;
	Check(!Voice::Decode(Bad.data(), Bad.size(), Rate, S), "a step index out of range");
	Bad = Data;
	Bad[11] = 0x7F;
	Check(!Voice::Decode(Bad.data(), Bad.size(), Rate, S), "an absurd length");
	Check(!Voice::Decode(nullptr, 0, Rate, S), "nothing");
}

TEST(voice_gathers_the_relay)
{
	Voice::Gather G;
	const std::uint8_t A[3] = {1, 2, 3};
	const std::uint8_t B[2] = {4, 5};
	Check(!G.Add(7, 0, 2, A, 3), "the first of two");
	Check(G.Add(7, 1, 2, B, 2) && G.Bytes().size() == 5 && G.Bytes()[4] == 5, "whole, in order");
	Check(G.Add(8, 0, 1, A, 3) && G.Bytes().size() == 3, "a line in one part");
	Check(!G.Add(9, 0, 3, A, 3) && !G.Add(9, 2, 3, A, 3), "a part skipped: dropped");
	Check(!G.Add(9, 1, 3, A, 3), "and nothing goes on from it");
	Check(!G.Add(10, 0, 2, A, 3) && !G.Add(11, 1, 2, B, 2), "another line's part: dropped");
	Check(!G.Add(1, 3, 2, A, 3) && !G.Add(1, 0, 0, A, 3), "nonsense counts");
}
