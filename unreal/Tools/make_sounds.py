"""Makes the sounds of the cities (nothing is recorded, nothing is taken from anybody): wav files under
Import/Sounds, which Tools/import_ambience.py brings into the project. Needs numpy; pictures need matplotlib.

    python3 Tools/make_sounds.py                      all of them (some minutes on eight cores)
    python3 Tools/make_sounds.py tea copper           those
    python3 Tools/make_sounds.py tea --pictures DIR   and a sheet of their pictures to look at
    python3 Tools/make_sounds.py --measure            only the numbers of what is there
"""

import argparse
import multiprocessing
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "sound"))

import numpy as np

import dsp
import measure
from book import BOOK
import air        # noqa: F401  (each puts its sounds in the book)
import fire       # noqa: F401
import goods      # noqa: F401
import guns       # noqa: F401
import living     # noqa: F401
import music      # noqa: F401
import street     # noqa: F401


def file_of(name, take):
    e = BOOK[name]
    return name + ("_%d" % (take + 1) if e.takes > 1 else "")


def make(job):
    name, take = job
    e = BOOK[name]
    r = dsp.rng_of(name, take)
    began = time.time()
    if e.loop:
        n = dsp.secs(e.seconds * (1.0 + 0.09 * take))   # (No two loops of one kind as long: together they never come round.)
        x = e.make(r, n, take)
    else:
        x = e.make(r, take)
    x = np.atleast_2d(x)
    x = dsp.level(x, e.db, e.loop, e.whole)
    dsp.write(e.folder, file_of(name, take), x, to=e.sr)
    y, sr = dsp.read(os.path.join(dsp.OUT, e.folder, file_of(name, take) + ".wav"))
    return name, take, measure.facts(y, sr, e.loop, e.whole), time.time() - began


def main():
    p = argparse.ArgumentParser()
    p.add_argument("names", nargs="*")
    p.add_argument("--pictures")
    p.add_argument("--measure", action="store_true")
    p.add_argument("--jobs", type=int, default=6)
    a = p.parse_args()
    names = [n for n in BOOK if not a.names or n in a.names or any(q.endswith("*") and n.startswith(q[:-1]) for q in a.names)]
    jobs = [(n, k) for n in names for k in range(BOOK[n].takes)]
    began = time.time()
    bad = size = 0
    if a.measure:
        for n, k in jobs:
            y, sr = dsp.read(os.path.join(dsp.OUT, BOOK[n].folder, file_of(n, k) + ".wav"))
            f = measure.facts(y, sr, BOOK[n].loop, BOOK[n].whole)
            bad += bool(f["faults"])
            print(measure.line(file_of(n, k), f))
    else:
        with multiprocessing.Pool(a.jobs) as pool:
            for n, k, f, took in pool.imap(make, jobs):
                bad += bool(f["faults"])
                print(measure.line(file_of(n, k), f) + "  (%.1f s)" % took, flush=True)
    for n, k in jobs:
        size += os.path.getsize(os.path.join(dsp.OUT, BOOK[n].folder, file_of(n, k) + ".wav"))
    print("%d sounds, %.1f MB, %d with faults, %.0f s" % (len(jobs), size / 1e6, bad, time.time() - began))
    if a.pictures:
        for i in range(0, len(jobs), 20):
            some = []
            for n, k in jobs[i:i + 20]:
                y, sr = dsp.read(os.path.join(dsp.OUT, BOOK[n].folder, file_of(n, k) + ".wav"))
                some.append((file_of(n, k), y, sr))
            path = os.path.join(a.pictures, "sheet_%s_%02d.png" % (names[0], i // 20))
            measure.sheet(path, some)
            print(path)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
