#include "WowPackList.h"

#include "WowJson.h"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace Wow::Packs
{

namespace
{
	bool Plain(const std::string& S, const char* Also)
	{
		return !S.empty() && S.size() <= 96 && std::all_of(S.begin(), S.end(), [Also](char C) {
			return (C >= 'a' && C <= 'z') || (C >= 'A' && C <= 'Z') || (C >= '0' && C <= '9') || (C != '\0' && std::strchr(Also, C) != nullptr);
		});
	}

	// 0: .utoc, 1: .ucas, 2: .pak; -1: none of them.
	int Ending(const std::string& Name)
	{
		const char* const Known[] = {".utoc", ".ucas", ".pak"};
		for (int I = 0; I < 3; ++I)
		{
			const std::string E = Known[I];
			if (Name.size() > E.size() && Name.compare(Name.size() - E.size(), E.size(), E) == 0)
			{
				// (One dot in it, and that the ending's.)
				return Name.find('.') == Name.size() - E.size() ? I : -1;
			}
		}
		return -1;
	}

	bool Hex64(const std::string& S)
	{
		return S.size() == 64 && std::all_of(S.begin(), S.end(), [](char C) { return (C >= '0' && C <= '9') || (C >= 'a' && C <= 'f'); });
	}
}

std::int64_t Pack::Bytes() const
{
	std::int64_t Sum = 0;
	for (const File& F : Files)
	{
		Sum += F.Bytes;
	}
	return Sum;
}

const Pack* List::Of(const std::string& City) const
{
	const auto It = std::find_if(All.begin(), All.end(), [&City](const Pack& P) { return P.City == City; });
	return It != All.end() ? &*It : nullptr;
}

bool Read(const std::string& Text, List& Out, std::string* Why)
{
	const auto Bad = [Why](const std::string& What) {
		if (Why)
		{
			*Why = What;
		}
		return false;
	};
	Json::Value Root;
	std::string Error;
	if (!Json::Parse(Text, Root, &Error))
	{
		return Bad("not JSON: " + Error);
	}
	List New;
	New.Build = Root["build"].Str();
	if (!Plain(New.Build, "._-") || New.Build.find("..") != std::string::npos)
	{
		return Bad("no build");
	}
	std::vector<std::string> Names;
	for (const Json::Value& One : Root["packs"].L)
	{
		Pack P;
		P.City = One["city"].Str();
		if (!Plain(P.City, "") || New.Of(P.City))
		{
			return Bad("a city without a name of its own");
		}
		P.Files.resize(3);
		if (One["files"].L.size() != 3)
		{
			return Bad(P.City + ": not three files");
		}
		for (const Json::Value& F : One["files"].L)
		{
			const std::string& Name = F["name"].Str();
			const int Which = Plain(Name, "._-") ? Ending(Name) : -1;
			const double Bytes = F["bytes"].Num(-1.0);
			if (Which < 0 || !P.Files[static_cast<std::size_t>(Which)].Name.empty() || std::find(Names.begin(), Names.end(), Name) != Names.end())
			{
				return Bad(P.City + ": a file's name");
			}
			if (!(Bytes >= 1.0) || Bytes > static_cast<double>(Largest) || std::floor(Bytes) != Bytes)
			{
				return Bad(P.City + ": a file's size");
			}
			if (!Hex64(F["sha256"].Str()))
			{
				return Bad(P.City + ": a file's sum");
			}
			P.Files[static_cast<std::size_t>(Which)] = {Name, static_cast<std::int64_t>(Bytes), F["sha256"].Str()};
			Names.push_back(Name);
		}
		// (The engine looks for the other two by the .pak's name.)
		const auto Stem = [](const std::string& S) { return S.substr(0, S.find('.')); };
		if (Stem(P.Files[0].Name) != Stem(P.Files[2].Name) || Stem(P.Files[1].Name) != Stem(P.Files[2].Name))
		{
			return Bad(P.City + ": files of different packs");
		}
		New.All.push_back(std::move(P));
	}
	Out = std::move(New);
	return true;
}

Span Next(std::int64_t Have, std::int64_t Whole)
{
	// (More on the disk than there should be: not this file. From the start.)
	const std::int64_t From = Have < 0 || Have > Whole ? 0 : Have;
	return {From, std::min(From + Block, Whole) - 1};
}

bool Fits(const Span& Asked, std::int64_t Whole, int Code, const std::string& ContentRange, std::int64_t Came)
{
	if (Code == 200)
	{
		return Asked.From == 0 && Came == Whole;
	}
	return Code == 206 && Came == Asked.Size()
		&& ContentRange == "bytes " + std::to_string(Asked.From) + "-" + std::to_string(Asked.To) + "/" + std::to_string(Whole);
}

double Wait(int Failed)
{
	return Failed <= 0 ? 0.0 : Failed > 6 ? -1.0 : std::min(30.0, std::pow(2.0, Failed - 1));
}

bool HasRoom(std::int64_t Free, std::int64_t StillToCome)
{
	return Free >= StillToCome + Spare;
}

// ---------------------------------------------------------------- SHA-256

namespace
{
	constexpr std::uint32_t K[64] = {
		0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
		0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
		0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
		0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
		0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
		0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};

	std::uint32_t Spin(std::uint32_t V, int By) { return (V >> By) | (V << (32 - By)); }
}

Sha256::Sha256()
	: H{0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19}
{
}

void Sha256::Turn(const std::uint8_t* Piece)
{
	std::uint32_t W[64];
	for (int I = 0; I < 16; ++I)
	{
		W[I] = static_cast<std::uint32_t>(Piece[I * 4]) << 24 | static_cast<std::uint32_t>(Piece[I * 4 + 1]) << 16 | static_cast<std::uint32_t>(Piece[I * 4 + 2]) << 8
			| static_cast<std::uint32_t>(Piece[I * 4 + 3]);
	}
	for (int I = 16; I < 64; ++I)
	{
		const std::uint32_t A = Spin(W[I - 15], 7) ^ Spin(W[I - 15], 18) ^ (W[I - 15] >> 3), B = Spin(W[I - 2], 17) ^ Spin(W[I - 2], 19) ^ (W[I - 2] >> 10);
		W[I] = W[I - 16] + A + W[I - 7] + B;
	}
	std::array<std::uint32_t, 8> V = H;
	for (int I = 0; I < 64; ++I)
	{
		const std::uint32_t S1 = Spin(V[4], 6) ^ Spin(V[4], 11) ^ Spin(V[4], 25), Pick = (V[4] & V[5]) ^ (~V[4] & V[6]);
		const std::uint32_t One = V[7] + S1 + Pick + K[I] + W[I];
		const std::uint32_t S0 = Spin(V[0], 2) ^ Spin(V[0], 13) ^ Spin(V[0], 22), Most = (V[0] & V[1]) ^ (V[0] & V[2]) ^ (V[1] & V[2]);
		V = {One + S0 + Most, V[0], V[1], V[2], V[3] + One, V[4], V[5], V[6]};
	}
	for (std::size_t I = 0; I < 8; ++I)
	{
		H[I] += V[I];
	}
}

void Sha256::Add(const void* Data, std::size_t Size)
{
	const std::uint8_t* At = static_cast<const std::uint8_t*>(Data);
	Total += Size;
	while (Size > 0)
	{
		if (Held == 0 && Size >= 64)
		{
			Turn(At);
			At += 64;
			Size -= 64;
			continue;
		}
		const std::size_t Take = std::min(Size, 64 - Held);
		std::memcpy(Left.data() + Held, At, Take);
		Held += Take;
		At += Take;
		Size -= Take;
		if (Held == 64)
		{
			Turn(Left.data());
			Held = 0;
		}
	}
}

std::string Sha256::Hex()
{
	const std::uint64_t Bits = Total * 8;
	const std::uint8_t One = 0x80, None = 0;
	Add(&One, 1);
	while (Held != 56)
	{
		Add(&None, 1);
	}
	std::uint8_t End[8];
	for (int I = 0; I < 8; ++I)
	{
		End[I] = static_cast<std::uint8_t>(Bits >> (56 - 8 * I));
	}
	Add(End, 8);
	std::string Out;
	for (const std::uint32_t V : H)
	{
		for (int I = 28; I >= 0; I -= 4)
		{
			Out += "0123456789abcdef"[(V >> I) & 15];
		}
	}
	return Out;
}

} // namespace Wow::Packs
