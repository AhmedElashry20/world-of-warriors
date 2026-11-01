// World of Warriors: the Living World's spoken lines, standard C++. The backend sends a person's
// line as IMA ADPCM in a "WVA1" stream (backend/app/adpcm.py: magic, uint32 rate, uint32 sample
// count, then 256-byte blocks of int16 first sample, uint8 step index, uint8 0 and the nibbles, low
// nibble first). Here it is turned back into 16-bit samples for the speaker, and the game server's
// relay to the player is cut into parts and put back together in order.
#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace Wow::Voice
{

// Decodes a WVA1 stream; false (and `Out` empty) when it is not one, is cut short, or holds more
// than MaxSamples (a line is never that long).
bool Decode(const std::uint8_t* Data, std::size_t Size, int& Rate, std::vector<std::int16_t>& Out);
constexpr std::size_t MaxSamples = 16000 * 120;

// The parts of one line on its way to the player, in order: Part i of Parts. A part out of order,
// of another line, or past the size limit starts nothing and ends the line being gathered.
class Gather
{
public:
	static constexpr std::size_t MaxBytes = 400000;  // a long line (~50 s at 16 kHz ADPCM)
	// True when this was the last part (Bytes() is the whole line).
	bool Add(int Line, int Part, int Parts, const std::uint8_t* Data, std::size_t Size);
	const std::vector<std::uint8_t>& Bytes() const { return Buf; }
	void Reset();

private:
	int Current = -1;
	int Next = 0;
	std::vector<std::uint8_t> Buf;
};

} // namespace Wow::Voice
