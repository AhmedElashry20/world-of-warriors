#include "../Source/Batha/BathaFrameWindow.h"
#include <cassert>
#include <limits>
#include <cstdio>
int main()
{
    using Result = FBathaFrameWindow::EResult;
    FBathaFrameWindow w;
    for (int rate : {30, 60, 120}) {
        w.Reset(100);
        for (int i=1;i<=rate*30;i++)
            assert(w.Add(100+i/double(rate))==(i==rate*30?Result::Ready:Result::Sampling));
        assert(w.Count()==30*rate);
        assert(std::abs(w.Percentile(95)-1000.0/rate)<1e-6);
    }
    w.Reset(1);
    assert(w.Add(3.1)==Result::Invalid);
    w.Reset(1);
    assert(w.Add(1)==Result::Invalid);
    w.Reset(1);
    assert(w.Add(std::numeric_limits<double>::quiet_NaN())==Result::Invalid);
    w.Reset(10);
    for(int i=1;i<=99;i++) assert(w.Add(10+i*.3)==Result::Sampling);
    assert(w.Add(40.7)==Result::Ready);
    assert(w.Percentile(100)>990 && w.Percentile(99)<301);
    puts("PASS synthetic 30/60/120 Hz, long frame, pause and invalid clocks");
}
