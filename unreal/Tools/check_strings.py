"""Names every key the game's code asks words for that the string table has none for.
    python3 Tools/check_strings.py      (nothing said and 0: every one has its words, in both languages)"""

import csv
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent.parent
TABLE = HERE / "Content" / "Localization"


def main():
    have = {r[0] for r in csv.reader(open(TABLE / "WowStrings.csv", encoding="utf-8")) if r}
    arabic = set(re.findall(r'msgctxt "WowStrings,([^"]+)"\nmsgid "(?:[^"\\]|\\.)*"\nmsgstr "[^"]', (TABLE / "ar" / "WowStrings.po").read_text(encoding="utf-8")))
    areas, wrong = {k.split(".")[0] for k in have}, []
    for path in sorted((HERE / "Source" / "WorldOfWarriors").rglob("*")):
        if path.suffix not in (".cpp", ".h") or "Tests" in path.parts:
            continue
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
            for key in re.findall(r'"([a-z_]+\.[a-z0-9_.]*[a-z0-9])"', line):
                # (A hint's key is the setting's with ".hint" after it; a file's name is no key.)
                if key.split(".")[0] in areas and not key.endswith(".json") and not {key, key + ".hint"} & have:
                    wrong.append("%s (%s:%d)" % (key, path.name, number))
    wrong += ["%s has no Arabic" % k for k in sorted(have - arabic) if k not in ("keys", "Key") and "." in k]
    print("\n".join(wrong), end="\n" if wrong else "")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
