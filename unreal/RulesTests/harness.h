// A tiny test harness for the rules' tests (no dependencies). Each TEST registers itself; main.cpp
// runs them all in name order and fails the process on any failed check.
#pragma once

#include "../Source/WorldOfWarriors/Rules/WowRules.h"

#include <cmath>
#include <cstdio>
#include <map>
#include <string>

namespace Harness
{
inline int Checks = 0;
inline int Failed = 0;
inline const char* Current = "";

inline std::map<std::string, void (*)()>& Tests()
{
	static std::map<std::string, void (*)()> T;
	return T;
}

struct Registrar
{
	Registrar(const char* Name, void (*Fn)()) { Tests()[Name] = Fn; }
};
}

inline void Check(bool bOk, const std::string& What)
{
	++Harness::Checks;
	if (!bOk)
	{
		++Harness::Failed;
		std::printf("FAIL [%s] %s\n", Harness::Current, What.c_str());
	}
}

inline void Near(double A, double B, const std::string& What, double Eps = 1e-4)
{
	char Buf[320];
	std::snprintf(Buf, sizeof(Buf), "%s (got %.6f, want %.6f)", What.c_str(), A, B);
	Check(std::fabs(A - B) <= Eps, Buf);
}

inline void Eq(const std::string& A, const std::string& B, const std::string& What)
{
	Check(A == B, What + " (got \"" + A + "\", want \"" + B + "\")");
}

inline Wow::Character Make(const Wow::Balance& B) { return Wow::NewCharacter(Wow::DefaultAttributes(B), B); }

#define TEST(Name)                                                   \
	static void Name();                                              \
	static const Harness::Registrar Reg_##Name(#Name, &Name);        \
	static void Name()
