#include "WowJson.h"

#include <cstdlib>
#include <fstream>
#include <iterator>
#include <sstream>

namespace Wow::Json
{
namespace
{
const Value& Nothing()
{
	static const Value V;
	return V;
}

void PutUtf8(std::string& Out, unsigned long C)
{
	if (C < 0x80)
	{
		Out += static_cast<char>(C);
	}
	else if (C < 0x800)
	{
		Out += static_cast<char>(0xC0 | (C >> 6));
		Out += static_cast<char>(0x80 | (C & 0x3F));
	}
	else if (C < 0x10000)
	{
		Out += static_cast<char>(0xE0 | (C >> 12));
		Out += static_cast<char>(0x80 | ((C >> 6) & 0x3F));
		Out += static_cast<char>(0x80 | (C & 0x3F));
	}
	else
	{
		Out += static_cast<char>(0xF0 | (C >> 18));
		Out += static_cast<char>(0x80 | ((C >> 12) & 0x3F));
		Out += static_cast<char>(0x80 | ((C >> 6) & 0x3F));
		Out += static_cast<char>(0x80 | (C & 0x3F));
	}
}

struct Parser
{
	const std::string& T;
	std::size_t At = 0;
	std::string Err;

	bool Fail(const char* What)
	{
		if (Err.empty())
		{
			Err = std::string(What) + " at byte " + std::to_string(At);
		}
		return false;
	}
	void Space()
	{
		while (At < T.size() && (T[At] == ' ' || T[At] == '\n' || T[At] == '\r' || T[At] == '\t'))
		{
			++At;
		}
	}
	bool Word(const char* W)
	{
		std::size_t N = 0;
		while (W[N] != '\0')
		{
			++N;
		}
		if (T.compare(At, N, W) != 0)
		{
			return Fail("unknown word");
		}
		At += N;
		return true;
	}
	bool Hex4(unsigned long& Out)
	{
		if (At + 4 > T.size())
		{
			return Fail("cut \\u escape");
		}
		Out = 0;
		for (int i = 0; i < 4; ++i)
		{
			const char C = T[At++];
			Out <<= 4;
			if (C >= '0' && C <= '9')
			{
				Out |= static_cast<unsigned long>(C - '0');
			}
			else if (C >= 'a' && C <= 'f')
			{
				Out |= static_cast<unsigned long>(C - 'a' + 10);
			}
			else if (C >= 'A' && C <= 'F')
			{
				Out |= static_cast<unsigned long>(C - 'A' + 10);
			}
			else
			{
				return Fail("bad \\u escape");
			}
		}
		return true;
	}
	bool Text(std::string& Out)
	{
		++At;  // the opening quote
		while (At < T.size())
		{
			const char C = T[At++];
			if (C == '"')
			{
				return true;
			}
			if (C != '\\')
			{
				Out += C;
				continue;
			}
			if (At >= T.size())
			{
				break;
			}
			const char E = T[At++];
			switch (E)
			{
			case '"': Out += '"'; break;
			case '\\': Out += '\\'; break;
			case '/': Out += '/'; break;
			case 'b': Out += '\b'; break;
			case 'f': Out += '\f'; break;
			case 'n': Out += '\n'; break;
			case 'r': Out += '\r'; break;
			case 't': Out += '\t'; break;
			case 'u':
			{
				unsigned long Cp = 0;
				if (!Hex4(Cp))
				{
					return false;
				}
				if (Cp >= 0xD800 && Cp <= 0xDBFF && At + 6 <= T.size() && T[At] == '\\' && T[At + 1] == 'u')
				{
					At += 2;
					unsigned long Lo = 0;
					if (!Hex4(Lo))
					{
						return false;
					}
					Cp = 0x10000 + ((Cp - 0xD800) << 10) + (Lo - 0xDC00);
				}
				PutUtf8(Out, Cp);
				break;
			}
			default:
				return Fail("bad escape");
			}
		}
		return Fail("cut text");
	}
	bool Number(double& Out)
	{
		const char* Begin = T.c_str() + At;
		char* End = nullptr;
		Out = std::strtod(Begin, &End);
		if (End == Begin)
		{
			return Fail("bad number");
		}
		At += static_cast<std::size_t>(End - Begin);
		return true;
	}
	bool Read(Value& V, int Depth)
	{
		Space();
		if (At >= T.size() || Depth > 256)
		{
			return Fail("no value");
		}
		const char C = T[At];
		if (C == '{')
		{
			V.K = Value::Kind::Object;
			++At;
			Space();
			if (At < T.size() && T[At] == '}')
			{
				++At;
				return true;
			}
			while (true)
			{
				Space();
				if (At >= T.size() || T[At] != '"')
				{
					return Fail("expected a key");
				}
				std::string Key;
				if (!Text(Key))
				{
					return false;
				}
				Space();
				if (At >= T.size() || T[At] != ':')
				{
					return Fail("expected ':'");
				}
				++At;
				V.O.emplace_back(std::move(Key), Value());
				if (!Read(V.O.back().second, Depth + 1))
				{
					return false;
				}
				Space();
				if (At < T.size() && T[At] == ',')
				{
					++At;
					continue;
				}
				if (At < T.size() && T[At] == '}')
				{
					++At;
					return true;
				}
				return Fail("expected ',' or '}'");
			}
		}
		if (C == '[')
		{
			V.K = Value::Kind::List;
			++At;
			Space();
			if (At < T.size() && T[At] == ']')
			{
				++At;
				return true;
			}
			while (true)
			{
				V.L.emplace_back();
				if (!Read(V.L.back(), Depth + 1))
				{
					return false;
				}
				Space();
				if (At < T.size() && T[At] == ',')
				{
					++At;
					continue;
				}
				if (At < T.size() && T[At] == ']')
				{
					++At;
					return true;
				}
				return Fail("expected ',' or ']'");
			}
		}
		if (C == '"')
		{
			V.K = Value::Kind::Text;
			return Text(V.S);
		}
		if (C == 't' || C == 'f')
		{
			V.K = Value::Kind::Bool;
			V.B = C == 't';
			return Word(V.B ? "true" : "false");
		}
		if (C == 'n')
		{
			V.K = Value::Kind::Null;
			return Word("null");
		}
		V.K = Value::Kind::Number;
		return Number(V.N);
	}
};
} // namespace

const Value& Value::operator[](const std::string& Key) const
{
	if (K == Kind::Object)
	{
		for (const auto& [Name, V] : O)
		{
			if (Name == Key)
			{
				return V;
			}
		}
	}
	return Nothing();
}

const Value& Value::At(std::size_t I) const
{
	return K == Kind::List && I < L.size() ? L[I] : Nothing();
}

bool Value::Has(const std::string& Key) const
{
	if (K == Kind::Object)
	{
		for (const auto& Member : O)
		{
			if (Member.first == Key)
			{
				return true;
			}
		}
	}
	return false;
}

bool Parse(const std::string& Text, Value& Out, std::string* Error)
{
	Parser P{Text, 0, std::string()};
	Value V;
	bool bOk = P.Read(V, 0);
	if (bOk)
	{
		P.Space();
		if (P.At != Text.size())
		{
			bOk = P.Fail("more after the value");
		}
	}
	if (!bOk)
	{
		if (Error)
		{
			*Error = P.Err;
		}
		Out = Value();
		return false;
	}
	Out = std::move(V);
	return true;
}

bool ParseFile(const std::string& Path, Value& Out, std::string* Error)
{
	std::ifstream F(Path, std::ios::binary);
	if (!F)
	{
		if (Error)
		{
			*Error = "cannot read " + Path;
		}
		Out = Value();
		return false;
	}
	std::ostringstream Buf;
	Buf << F.rdbuf();
	return Parse(Buf.str(), Out, Error);
}

} // namespace Wow::Json
