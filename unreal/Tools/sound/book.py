"""The list of what is made: every maker in street.py, living.py, air.py, goods.py, fire.py and guns.py puts its sound down here
with how many takes it has, how it is levelled and at what rate it is kept."""

BOOK = {}


class Entry:
    def __init__(self, make, takes, loop, seconds, sr, db, folder, whole):
        self.make, self.takes, self.loop, self.seconds, self.sr, self.db, self.folder = make, takes, loop, seconds, sr, db, folder
        self.whole = whole   # (Levelled by all of it, as a loop and a piece of music are; else by its loudest moment.)


def loop(takes, seconds, sr=24000, db=-24.0, folder="City"):
    """A sound that goes round: made as f(r, n, take) -> n samples without a seam."""
    def put(f):
        BOOK[f.__name__] = Entry(f, takes, True, seconds, sr, db, folder, True)
        return f
    return put


def once(takes, sr=24000, db=-16.0, folder="City", whole=False):
    """A sound that comes and goes: made as f(r, take) -> samples."""
    def put(f):
        BOOK[f.__name__] = Entry(f, takes, False, 0, sr, db, folder, whole)
        return f
    return put
