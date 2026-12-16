#pragma once
#include <algorithm>
#include <cmath>
#include <vector>

// Wall time between game ticks, independent of simulation time dilation.
class FBathaFrameWindow
{
    std::vector<double> Intervals;
    double Start = 0, Last = 0;
public:
    enum class EResult { Sampling, Ready, Invalid };
    void Reset(double Now)
    {
        Intervals.clear();
        Intervals.reserve(5000);
        Start = Now;
        Last = Now;
    }
    EResult Add(double Now)
    {
        const double Delta = Now - Last;
        Last = Now;
        if (!std::isfinite(Delta) || Delta <= 0 || Delta > 2.0)
            return EResult::Invalid;
        Intervals.push_back(1000.0 * Delta);
        if (Last - Start < 30.0) return EResult::Sampling;
        std::sort(Intervals.begin(), Intervals.end());
        return EResult::Ready;
    }
    int Count() const { return static_cast<int>(Intervals.size()); }
    double Seconds() const { return Last - Start; }
    double Percentile(int P) const
    {
        const int Rank = (P * Count() + 99) / 100;
        return Intervals[Rank-1];
    }
};
