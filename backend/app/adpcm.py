"""IMA ADPCM for the Living World's voices: 16-bit mono PCM to 4 bits a sample (a quarter of the
size), so a spoken line goes from the backend through the game server to the player cheaply. The
game decodes it with the same rules (unreal/Source/WorldOfWarriors/Rules/WowVoice.h).

Stream ("WVA1"): magic b"WVA1", uint32 sample rate, uint32 sample count (little-endian), then blocks
of BLOCK bytes (the last may be shorter): int16 first sample, uint8 step index, uint8 0, then the
nibbles of the following samples, low nibble first (the Microsoft IMA layout, mono).
"""

from __future__ import annotations

import struct

MAGIC = b"WVA1"
BLOCK = 256                          # bytes a block
PER_BLOCK = (BLOCK - 4) * 2 + 1      # samples a full block

STEPS = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
    130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060,
    1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
    7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
]
INDEX = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]


def _clamp(v: int, lo: int, hi: int) -> int:
    return lo if v < lo else hi if v > hi else v


def _step(code: int, pred: int, index: int) -> tuple[int, int]:
    """The decoder's step: the next sample and step index after `code` (shared by both ends)."""
    step = STEPS[index]
    diff = step >> 3
    if code & 4:
        diff += step
    if code & 2:
        diff += step >> 1
    if code & 1:
        diff += step >> 2
    pred = _clamp(pred - diff if code & 8 else pred + diff, -32768, 32767)
    return pred, _clamp(index + INDEX[code], 0, 88)


def encode(samples: list[int], rate: int) -> bytes:
    """16-bit samples (ints in -32768..32767) to a WVA1 stream."""
    out = bytearray(MAGIC + struct.pack("<II", rate, len(samples)))
    # The first step fits the opening's swing (from the smallest, the start of a line would come out
    # muffled while the step grows); after that each block goes on from the last one's.
    swing = max((abs(int(samples[k + 1]) - int(samples[k])) for k in range(min(len(samples) - 1, 8))), default=0)
    index = next((k for k, s in enumerate(STEPS) if s >= swing // 2), 88)
    i = 0
    while i < len(samples):
        pred = _clamp(int(samples[i]), -32768, 32767)
        block = bytearray(struct.pack("<hBB", pred, index, 0))
        i += 1
        nibbles = []
        for _ in range(PER_BLOCK - 1):
            if i >= len(samples):
                break
            target = _clamp(int(samples[i]), -32768, 32767)
            step = STEPS[index]
            delta = target - pred
            code = 8 if delta < 0 else 0
            delta = abs(delta)
            if delta >= step:
                code |= 4
                delta -= step
            if delta >= step >> 1:
                code |= 2
                delta -= step >> 1
            if delta >= step >> 2:
                code |= 1
            pred, index = _step(code, pred, index)
            nibbles.append(code)
            i += 1
        for k in range(0, len(nibbles), 2):
            lo = nibbles[k]
            hi = nibbles[k + 1] if k + 1 < len(nibbles) else 0
            block.append(lo | (hi << 4))
        out += block
    return bytes(out)


def decode(data: bytes) -> tuple[int, list[int]]:
    """A WVA1 stream back to (rate, samples). ValueError when it is not one."""
    if len(data) < 12 or data[:4] != MAGIC:
        raise ValueError("not a WVA1 stream")
    rate, count = struct.unpack_from("<II", data, 4)
    pos = 12
    out: list[int] = []
    while pos + 4 <= len(data) and len(out) < count:
        pred, index, _ = struct.unpack_from("<hBB", data, pos)
        if index > 88:
            raise ValueError("bad step index")
        end = min(pos + BLOCK, len(data))
        out.append(pred)
        for b in data[pos + 4:end]:
            for code in (b & 0x0F, b >> 4):
                if len(out) >= count or len(out) % PER_BLOCK == 0:
                    break
                pred, index = _step(code, pred, index)
                out.append(pred)
        pos = end
    if len(out) != count:
        raise ValueError("short stream")
    return rate, out
