#include "WowNet.h"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace Wow::Net
{
namespace
{
void PutLe(std::vector<std::uint8_t>& Out, std::uint64_t V, int Bytes)
{
	for (int i = 0; i < Bytes; ++i)
	{
		Out.push_back(static_cast<std::uint8_t>((V >> (8 * i)) & 0xFFu));
	}
}

void Write(std::vector<std::uint8_t>& Out, const Value& V)
{
	switch (V.K)
	{
	case Value::Kind::Nil:
		Out.push_back(Tag::Nil);
		break;
	case Value::Kind::Bool:
		Out.push_back(V.B ? Tag::True : Tag::False);
		break;
	case Value::Kind::Int:
		if (V.I >= 0 && V.I <= Tag::SmallMax - Tag::Small)
		{
			Out.push_back(static_cast<std::uint8_t>(Tag::Small + V.I));
		}
		else if (V.I >= -128 && V.I <= 127)
		{
			Out.push_back(Tag::I8);
			PutLe(Out, static_cast<std::uint64_t>(V.I), 1);
		}
		else if (V.I >= -32768 && V.I <= 32767)
		{
			Out.push_back(Tag::I16);
			PutLe(Out, static_cast<std::uint64_t>(V.I), 2);
		}
		else if (V.I >= INT32_MIN && V.I <= INT32_MAX)
		{
			Out.push_back(Tag::I32);
			PutLe(Out, static_cast<std::uint64_t>(V.I), 4);
		}
		else
		{
			Out.push_back(Tag::I64);
			PutLe(Out, static_cast<std::uint64_t>(V.I), 8);
		}
		break;
	case Value::Kind::Float:
		if (V.F == 0.0)
		{
			Out.push_back(Tag::F0);
		}
		else
		{
			const float F = static_cast<float>(V.F);
			std::uint32_t Bits = 0;
			std::memcpy(&Bits, &F, sizeof(Bits));
			Out.push_back(Tag::F32);
			PutLe(Out, Bits, 4);
		}
		break;
	case Value::Kind::List:
		Out.push_back(Tag::List);
		PutLe(Out, V.L.size(), 2);
		for (const Value& X : V.L)
		{
			Write(Out, X);
		}
		break;
	case Value::Kind::Text:
	case Value::Kind::Bytes:
	case Value::Kind::Other:
	{
		const bool bText = V.K == Value::Kind::Text;
		Out.push_back(bText ? Tag::Text : (V.K == Value::Kind::Bytes ? Tag::Bytes : Tag::Other));
		const std::size_t N = bText ? V.S.size() : V.Raw.size();
		PutLe(Out, N, 2);
		if (bText)
		{
			Out.insert(Out.end(), V.S.begin(), V.S.end());
		}
		else
		{
			Out.insert(Out.end(), V.Raw.begin(), V.Raw.end());
		}
		break;
	}
	}
}

struct Reader
{
	const std::vector<std::uint8_t>& D;
	std::size_t At = 0;
	bool Ok = true;

	bool Has(std::size_t N) const { return D.size() - At >= N; }
	std::uint64_t Le(int Bytes)
	{
		std::uint64_t V = 0;
		for (int i = 0; i < Bytes; ++i)
		{
			V |= static_cast<std::uint64_t>(D[At + static_cast<std::size_t>(i)]) << (8 * i);
		}
		At += static_cast<std::size_t>(Bytes);
		return V;
	}
	std::int64_t Signed(int Bytes)
	{
		const std::uint64_t U = Le(Bytes);
		const int Shift = 64 - 8 * Bytes;
		return Shift == 0 ? static_cast<std::int64_t>(U) : static_cast<std::int64_t>(U << Shift) >> Shift;
	}

	Value Read(int Depth)
	{
		Value V;
		if (!Has(1) || Depth > 32)
		{
			Ok = false;
			return V;
		}
		const std::uint8_t T = D[At++];
		if (T >= Tag::Small && T <= Tag::SmallMax)
		{
			return Value::Of(static_cast<int>(T - Tag::Small));
		}
		const int Need = T == Tag::I8 ? 1 : T == Tag::I16 ? 2 : (T == Tag::I32 || T == Tag::F32) ? 4 : T == Tag::I64 ? 8
			: (T == Tag::List || T == Tag::Text || T == Tag::Bytes || T == Tag::Other) ? 2 : 0;
		if (!Has(static_cast<std::size_t>(Need)))
		{
			Ok = false;
			return V;
		}
		switch (T)
		{
		case Tag::Nil:
			return V;
		case Tag::False:
			return Value::Of(false);
		case Tag::True:
			return Value::Of(true);
		case Tag::I8:
			return Value::Of(Signed(1));
		case Tag::I16:
			return Value::Of(Signed(2));
		case Tag::I32:
			return Value::Of(Signed(4));
		case Tag::I64:
			return Value::Of(Signed(8));
		case Tag::F32:
		{
			const std::uint32_t Bits = static_cast<std::uint32_t>(Le(4));
			float F = 0.0f;
			std::memcpy(&F, &Bits, sizeof(F));
			return Value::Of(static_cast<double>(F));
		}
		case Tag::F0:
			return Value::Of(0.0);
		case Tag::List:
		{
			const std::size_t N = static_cast<std::size_t>(Le(2));
			std::vector<Value> L;
			for (std::size_t i = 0; i < N && Ok; ++i)
			{
				L.push_back(Read(Depth + 1));
			}
			return Ok ? Value::Of(std::move(L)) : Value();
		}
		case Tag::Text:
		case Tag::Bytes:
		case Tag::Other:
		{
			const std::size_t N = static_cast<std::size_t>(Le(2));
			if (!Has(N))
			{
				Ok = false;
				return V;
			}
			const auto From = D.begin() + static_cast<std::ptrdiff_t>(At);
			const auto To = From + static_cast<std::ptrdiff_t>(N);
			At += N;
			if (T == Tag::Text)
			{
				return Value::Of(std::string(From, To));
			}
			Value X = Value::OfBytes(std::vector<std::uint8_t>(From, To));
			if (T == Tag::Other)
			{
				X.K = Value::Kind::Other;
			}
			return X;
		}
		default:
			Ok = false;
			return V;
		}
	}
};
} // namespace

std::vector<std::uint8_t> Pack(const Value& V)
{
	std::vector<std::uint8_t> Out;
	Write(Out, V);
	return Out;
}

bool Unpack(const std::vector<std::uint8_t>& Data, Value& Out)
{
	Reader R{Data, 0, true};
	Value V = R.Read(0);
	if (!R.Ok || R.At != Data.size())
	{
		Out = Value();
		return false;
	}
	Out = std::move(V);
	return true;
}

bool SameState(const Value& Guess, const Value& Server, double Tol)
{
	if (Guess.K != Value::Kind::List || Server.K != Value::Kind::List || Server.L.size() < Guess.L.size())
	{
		return false;
	}
	for (std::size_t i = 0; i < Guess.L.size(); ++i)
	{
		const Value& A = Guess.L[i];
		const Value& B = Server.L[i];
		if (A.K == Value::Kind::List)
		{
			if (B.K != Value::Kind::List || B.L.size() != A.L.size() || !SameState(A, B, Tol))
			{
				return false;
			}
		}
		else if (A.IsNumber() && B.IsNumber())
		{
			if (std::fabs(A.Number() - B.Number()) > Tol)
			{
				return false;
			}
		}
		else if (A.K != B.K || A.B != B.B || A.S != B.S || A.Raw != B.Raw)
		{
			return false;
		}
	}
	return true;
}

std::vector<std::int32_t> PackBoard(const std::map<std::int32_t, Row>& Board)
{
	std::vector<std::int32_t> Out;
	for (const auto& [Id, R] : Board)
	{
		Out.insert(Out.end(), {Id, R.Team, R.Kills, R.Deaths, R.Points});
	}
	return Out;
}

std::map<std::int32_t, Row> UnpackBoard(const std::vector<std::int32_t>& Packed)
{
	std::map<std::int32_t, Row> Out;
	for (std::size_t i = 0; i + 4 < Packed.size(); i += 5)
	{
		Out[Packed[i]] = Row{Packed[i + 1], Packed[i + 2], Packed[i + 3], Packed[i + 4]};
	}
	return Out;
}

int FarTurns(int Players)
{
	return std::max(FarEvery, (Players + FarTurnMost - 1) / FarTurnMost);
}

std::vector<std::int32_t> Nearest(std::vector<std::pair<double, std::int32_t>> Near, int Most)
{
	if (Most >= 0 && Near.size() > static_cast<std::size_t>(Most))
	{
		std::stable_sort(Near.begin(), Near.end(), [](const auto& A, const auto& B) { return A.first < B.first; });
		Near.resize(static_cast<std::size_t>(Most));
	}
	std::vector<std::int32_t> Ids;
	for (const auto& N : Near)
	{
		Ids.push_back(N.second);
	}
	return Ids;
}

} // namespace Wow::Net
