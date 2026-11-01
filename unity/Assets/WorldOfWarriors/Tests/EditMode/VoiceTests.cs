// The Living World's spoken lines in Unity: the backend's IMA ADPCM (unreal/RulesTests/data/
// voice_fixture.wva, made by backend/app/adpcm.py and kept equal to it by backend/tests/
// test_voice.py) decoded here, and the relay's parts put back together. The same checks as the
// Unreal rules' unreal/RulesTests/voice_tests.cpp, the same numbers and check messages. Plain NUnit:
// they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.CompilerServices;
using NUnit.Framework;

namespace Wow.Tests
{
    public class VoiceTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        // The one fixture the C++ tests read, found from this source file (as their __FILE__):
        // unity/Assets/WorldOfWarriors/Tests/EditMode -> unreal/RulesTests/data.
        static byte[] Fixture([CallerFilePath] string here = "")
        {
            string dir = Path.GetDirectoryName(here) ?? "";
            string file = Path.GetFullPath(Path.Combine(dir, "..", "..", "..", "..", "..", "unreal", "RulesTests", "data", "voice_fixture.wva"));
            return File.Exists(file) ? File.ReadAllBytes(file) : new byte[0];
        }

        // The backend test's signal (test_voice.py tone()).
        static double Tone(int i, int n)
        {
            const double pi = 3.14159265358979323846;
            return Math.Truncate(9000.0 * Math.Sin(2.0 * pi * 440.0 * i / 16000.0) * (1.0 - (double)i / n)
                + 4000.0 * Math.Sin(2.0 * pi * 1250.0 * i / 16000.0));
        }

        [Test]
        public void VoiceDecodesTheBackendsLines()
        {
            byte[] data = Fixture();
            Check(data.Length > 12, "the fixture is there");
            int rate = 0;
            var s = new List<short>();
            Check(Voice.Decode(data, data.Length, ref rate, s), "decodes");
            Check(rate == 16000 && s.Count == 1200, "16 kHz, 1200 samples");
            double sig = 0.0;
            double err = 0.0;
            for (int i = 0; i < 1200; ++i)
            {
                double t = Tone(i, 1200);
                sig += t * t;
                err += (t - s[i]) * (t - s[i]);
            }
            Check(10.0 * Math.Log10(sig / Math.Max(err, 1.0)) > 20.0, "the signal back, speech-quality");
            Check(s[0] == (short)Tone(0, 1200), "a block starts with its own sample");

            Check(!Voice.Decode(data, data.Length - 40, ref rate, s) && s.Count == 0, "cut short: refused");
            var bad = (byte[])data.Clone();
            bad[0] = (byte)'X';
            Check(!Voice.Decode(bad, bad.Length, ref rate, s), "not a WVA1 stream");
            bad = (byte[])data.Clone();
            bad[14] = 200;
            Check(!Voice.Decode(bad, bad.Length, ref rate, s), "a step index out of range");
            bad = (byte[])data.Clone();
            bad[11] = 0x7F;
            Check(!Voice.Decode(bad, bad.Length, ref rate, s), "an absurd length");
            Check(!Voice.Decode(null, 0, ref rate, s), "nothing");
        }

        [Test]
        public void VoiceGathersTheRelay()
        {
            var g = new Voice.Gather();
            byte[] a = { 1, 2, 3 };
            byte[] b = { 4, 5 };
            Check(!g.Add(7, 0, 2, a, 3), "the first of two");
            Check(g.Add(7, 1, 2, b, 2) && g.Bytes().Count == 5 && g.Bytes()[4] == 5, "whole, in order");
            Check(g.Add(8, 0, 1, a, 3) && g.Bytes().Count == 3, "a line in one part");
            Check(!g.Add(9, 0, 3, a, 3) && !g.Add(9, 2, 3, a, 3), "a part skipped: dropped");
            Check(!g.Add(9, 1, 3, a, 3), "and nothing goes on from it");
            Check(!g.Add(10, 0, 2, a, 3) && !g.Add(11, 1, 2, b, 2), "another line's part: dropped");
            Check(!g.Add(1, 3, 2, a, 3) && !g.Add(1, 0, 0, a, 3), "nonsense counts");
        }
    }
}
