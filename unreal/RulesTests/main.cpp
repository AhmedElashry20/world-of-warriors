#include "harness.h"

int main()
{
	for (const auto& [Name, Fn] : Harness::Tests())
	{
		Harness::Current = Name.c_str();
		Fn();
	}
	std::printf("%zu tests, %d checks, %d failed\n", Harness::Tests().size(), Harness::Checks, Harness::Failed);
	return Harness::Failed == 0 ? 0 : 1;
}
