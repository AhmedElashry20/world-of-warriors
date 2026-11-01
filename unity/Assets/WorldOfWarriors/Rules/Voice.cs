// World of Warriors: the Living World's spoken lines, the Unreal rules' Wow::Voice (WowVoice.h/.cpp),
// plain C#. The backend sends a person's line as IMA ADPCM in a "WVA1" stream (backend/app/adpcm.py:
// magic, uint32 rate, uint32 sample count, then 256-byte blocks of int16 first sample, uint8 step
// index, uint8 0 and the nibbles, low nibble first). Here it is turned back into 16-bit samples for
// the speaker, and the game server's relay to the player is cut into parts and put back together in
// order.
using System.Collections.Generic;

namespace Wow
{
    public static class Voice
    {
        static readonly int[] Steps =
        {
            7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
            130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411,
            1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487,
            12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
        };

        static readonly int[] IndexMove = { -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8 };
        const int Block = 256;
        const int PerBlock = (Block - 4) * 2 + 1;

        // A line is never longer than this.
        public const int MaxSamples = 16000 * 120;

        static int Clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

        static uint U32(byte[] p, int at) => p[at] | ((uint)p[at + 1] << 8) | ((uint)p[at + 2] << 16) | ((uint)p[at + 3] << 24);

        // Decodes the first `size` bytes of `data` as a WVA1 stream into `output`; false (and
        // `output` empty) when it is not one, is cut short, or holds more than MaxSamples. `rate` is
        // set only on success.
        public static bool Decode(byte[] data, int size, ref int rate, List<short> output)
        {
            output.Clear();
            if (data == null || size > data.Length || size < 12 || data[0] != 'W' || data[1] != 'V' || data[2] != 'A' || data[3] != '1')
            {
                return false;
            }
            uint r = U32(data, 4);
            uint count = U32(data, 8);
            if (r < 4000 || r > 48000 || count > MaxSamples)
            {
                return false;
            }
            int pos = 12;
            while (pos + 4 <= size && output.Count < count)
            {
                int pred;
                unchecked
                {
                    pred = (short)(ushort)(data[pos] | (data[pos + 1] << 8));
                }
                int index = data[pos + 2];
                if (index > 88)
                {
                    output.Clear();
                    return false;
                }
                int end = pos + Block < size ? pos + Block : size;
                int blockStart = output.Count;
                output.Add((short)pred);
                for (int i = pos + 4; i < end; ++i)
                {
                    for (int half = 0; half < 2; ++half)
                    {
                        if (output.Count >= count || output.Count - blockStart >= PerBlock)
                        {
                            break;
                        }
                        int code = half == 0 ? (data[i] & 0x0F) : (data[i] >> 4);
                        int step = Steps[index];
                        int diff = step >> 3;
                        if ((code & 4) != 0)
                        {
                            diff += step;
                        }
                        if ((code & 2) != 0)
                        {
                            diff += step >> 1;
                        }
                        if ((code & 1) != 0)
                        {
                            diff += step >> 2;
                        }
                        pred = Clamp((code & 8) != 0 ? pred - diff : pred + diff, -32768, 32767);
                        index = Clamp(index + IndexMove[code], 0, 88);
                        output.Add((short)pred);
                    }
                }
                pos = end;
            }
            if (output.Count != count)
            {
                output.Clear();
                return false;
            }
            rate = (int)r;
            return true;
        }

        // The parts of one line on its way to the player, in order: part i of parts. A part out of
        // order, of another line, or past the size limit starts nothing and ends the line being
        // gathered.
        public class Gather
        {
            public const int MaxBytes = 400000;  // a long line (~50 s at 16 kHz ADPCM)

            int _current = -1;
            int _next;
            readonly List<byte> _buf = new List<byte>();

            // True when this was the last part (Bytes() is the whole line).
            public bool Add(int line, int part, int parts, byte[] data, int size)
            {
                if (parts < 1 || part < 0 || part >= parts || size < 0 || (size > 0 && (data == null || size > data.Length)))
                {
                    Reset();
                    return false;
                }
                if (part == 0)
                {
                    Reset();
                    _current = line;
                }
                else if (line != _current || part != _next)
                {
                    Reset();
                    return false;
                }
                if (_buf.Count + size > MaxBytes)
                {
                    Reset();
                    return false;
                }
                for (int i = 0; i < size; ++i)
                {
                    _buf.Add(data[i]);
                }
                _next = part + 1;
                if (_next == parts)
                {
                    _current = -1;
                    _next = 0;
                    return true;
                }
                return false;
            }

            public IReadOnlyList<byte> Bytes() => _buf;

            public void Reset()
            {
                _current = -1;
                _next = 0;
                _buf.Clear();
            }
        }
    }
}
