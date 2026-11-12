// World of Warriors: a small JSON reader, standard C++ (no engine), so the rules read the same data
// files the Godot game reads (data/world/arab_world.json and the like) and the tests run without
// Unreal. Numbers are doubles; text is UTF-8 (\u escapes, surrogate pairs too); objects keep their
// keys' order.
#pragma once

#include <cstddef>
#include <string>
#include <utility>
#include <vector>

namespace Wow::Json
{

struct Value
{
	enum class Kind : unsigned char
	{
		Null,
		Bool,
		Number,
		Text,
		List,
		Object,
	};
	Kind K = Kind::Null;
	bool B = false;
	double N = 0.0;
	std::string S;
	std::vector<Value> L;
	std::vector<std::pair<std::string, Value>> O;

	// The member called Key of an object; a null value when there is none (or this is no object).
	const Value& operator[](const std::string& Key) const;
	const Value& At(std::size_t I) const;
	std::size_t Size() const { return K == Kind::List ? L.size() : (K == Kind::Object ? O.size() : 0); }
	bool Has(const std::string& Key) const;
	double Num(double Or = 0.0) const { return K == Kind::Number ? N : Or; }
	int Int(int Or = 0) const { return K == Kind::Number ? static_cast<int>(N) : Or; }
	const std::string& Str() const { return S; }
	bool Truth() const { return K == Kind::Bool ? B : false; }
};

// False (with Error saying where) when Text is not one JSON value.
bool Parse(const std::string& Text, Value& Out, std::string* Error = nullptr);
// Parse of a file's text; false when it cannot be read either.
bool ParseFile(const std::string& Path, Value& Out, std::string* Error = nullptr);

} // namespace Wow::Json
