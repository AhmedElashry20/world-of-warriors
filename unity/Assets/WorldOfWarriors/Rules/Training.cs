// World of Warriors: what trains the skills as a body moves (the Godot test bed's player.gd meters),
// the Unreal rules' Wow::Training (WowTraining.h/.cpp), plain C#. Sprinting adds the metres times
// the effort; hard going that is not a sprint (sand, a slope, a headwind) adds (effort - 1) x 4 a
// metre to a march. Each full unit is one Progression.Train of that activity. Jumps, strikes and
// aimed hits train one unit each.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Training
    {
        // The march counts effort above this (easy going adds nothing).
        public const double MarchFrom = 1.05;

        public class Meters
        {
            public double Sprint;
            public double March;

            // One step of `metres` on the ground: the activities that came due ("sprint", "march"),
            // at most a few (a teleport is not a marathon).
            public List<string> Step(double metres, bool sprinting, double effort, Balance b)
            {
                var due = new List<string>();
                if (!WowMath.IsFinite(metres) || metres <= 0.0 || !WowMath.IsFinite(effort))
                {
                    return due;
                }
                // A step longer than any stride in a tick (a respawn, a correction) counts as one stride.
                double m = Math.Min(metres, 2.0);
                double e = Math.Max(1.0, effort);
                if (sprinting)
                {
                    Sprint += m * e;
                    double unit = Math.Max(1.0, b.SprintTrainingMeters);
                    while (Sprint >= unit && due.Count < 4)
                    {
                        Sprint -= unit;
                        due.Add("sprint");
                    }
                    Sprint = Math.Min(Sprint, unit);
                }
                else if (e > MarchFrom)
                {
                    March += m * (e - 1.0) * 4.0;
                    double unit = Math.Max(1.0, b.MarchTrainingUnits);
                    while (March >= unit && due.Count < 4)
                    {
                        March -= unit;
                        due.Add("march");
                    }
                    March = Math.Min(March, unit);
                }
                return due;
            }
        }

        // Training not yet sent to the backend, one batch per activity, summed (one event per batch,
        // not per unit). A batch holds one day's practice and stays within one event's limits: at most
        // MaxIntensity of intensity and MaxGain of each skill.
        public class Batch
        {
            public string Activity = "";
            public int Day = -1;
            public double Intensity;
            public double Xp;
            public SortedDictionary<string, double> Gains = new SortedDictionary<string, double>(StringComparer.Ordinal);

            public Batch Clone()
            {
                var o = (Batch)MemberwiseClone();
                o.Gains = new SortedDictionary<string, double>(Gains, StringComparer.Ordinal);
                return o;
            }
        }

        public class Pending
        {
            public const double MaxIntensity = 10.0;
            public const double MaxGain = 5.0;
            public List<Batch> Batches = new List<Batch>();

            // Adds one training (`r` from Progression.Train): the batches that must go now (the one
            // this would overfill, or another day's).
            public List<Batch> Add(string activity, double intensity, int day, Progression.TrainResult r)
            {
                var due = new List<Batch>();
                if (!(intensity > 0.0) || !WowMath.IsFinite(intensity) || r == null || r.Gains.Count == 0)
                {
                    return due;
                }
                Batch it = Batches.Find(x => x.Activity == activity);
                if (it != null)
                {
                    bool full = it.Day != day || it.Intensity + intensity > MaxIntensity;
                    foreach (var kv in r.Gains)
                    {
                        full = full || (it.Gains.TryGetValue(kv.Key, out double held) ? held : 0.0) + kv.Value > MaxGain;
                    }
                    if (full)
                    {
                        due.Add(it);
                        Batches.Remove(it);
                        it = null;
                    }
                }
                if (it == null)
                {
                    it = new Batch { Activity = activity, Day = day };
                    Batches.Add(it);
                }
                it.Intensity += intensity;
                it.Xp += WowMath.IsFinite(r.Xp) ? Math.Max(0.0, r.Xp) : 0.0;
                foreach (var kv in r.Gains)
                {
                    it.Gains.TryGetValue(kv.Key, out double had);
                    it.Gains[kv.Key] = had + (WowMath.IsFinite(kv.Value) ? Math.Max(0.0, kv.Value) : 0.0);
                }
                return due;
            }

            // Everything held, and nothing left.
            public List<Batch> TakeAll()
            {
                List<Batch> all = Batches;
                Batches = new List<Batch>();
                return all;
            }

            public bool Empty() => Batches.Count == 0;
        }

        // What `trained` (the body) learned kept in `dest` (an older copy of the same character: a
        // record read before the training reached the backend): each skill the higher (skills only
        // grow), each activity's practice the later day's (or the larger on the same day), and the
        // further level and experience with the points the extra levels gave. Attributes are not
        // inferred from the body (a body may not have been built from this character yet): spent
        // points are applied by name.
        public static void Merge(Character dest, Character trained, Balance b)
        {
            for (int i = 0; i < dest.Skl.Length; ++i)
            {
                if (WowMath.IsFinite(trained.Skl[i]) && !(dest.Skl[i] >= trained.Skl[i]))
                {
                    dest.Skl[i] = trained.Skl[i];
                }
            }
            // Further on: its level and experience, and a point for each level the older copy lacks.
            if (WowMath.IsFinite(trained.Xp) && (trained.Level > dest.Level || (trained.Level == dest.Level && trained.Xp > dest.Xp)))
            {
                int levels = Math.Max(0, trained.Level - dest.Level);
                dest.FreePoints = Math.Min(b.MaxFreePoints, dest.FreePoints + levels * b.AttributePointsPerLevel);
                dest.Level = trained.Level;
                dest.Xp = trained.Xp;
            }
            foreach (var kv in trained.Practices)
            {
                if (!dest.Practices.TryGetValue(kv.Key, out Character.Practice mine))
                {
                    mine = new Character.Practice();
                    dest.Practices[kv.Key] = mine;
                }
                Character.Practice p = kv.Value;
                if (p.Day > mine.Day || (p.Day == mine.Day && p.Amount > mine.Amount))
                {
                    mine.Day = p.Day;
                    mine.Amount = p.Amount;
                }
            }
        }
    }
}
