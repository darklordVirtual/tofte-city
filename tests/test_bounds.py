"""Numeric limits in the data tools, case by case (see data/bounds_families.json)."""
import itertools
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import rebuild_dataset  # noqa: E402
import roof_fit  # noqa: E402

REL = {"lt": lambda a, b: a < b, "le": lambda a, b: a <= b, "eq": lambda a, b: a == b,
       "ne": lambda a, b: a != b, "ge": lambda a, b: a >= b, "gt": lambda a, b: a > b}


def family(name):
    doc = json.load(open(os.path.join(ROOT, "data", "bounds_families.json"), encoding="utf8"))
    return next(f for f in doc["families"] if f["family"] == name)


class Bounds(unittest.TestCase):
    def run_family(self, name, fn):
        f = family(name)
        names = list(f["domains"])
        rows = [dict(zip(names, v)) for v in itertools.product(*(f["domains"][n] for n in names))]
        self.assertEqual(len(rows), f["mgav"]["case_count"])
        seen = set()
        for r in rows:
            want = all(REL[rel](r[left], k) for left, rel, k in f["predicates"])
            seen.add(want)
            self.assertEqual(fn(r), want, "%s %s" % (name, r))
        self.assertEqual(seen, {True, False})

    def test_roof_pitch_accept(self):
        self.run_family("tofte_roof_pitch_accept", lambda r: roof_fit.is_pitched(r["pitch"] / 10.0))

    def test_ridge_measured(self):
        self.run_family("tofte_ridge_measured", lambda r: rebuild_dataset.ridge_is_measured(r["ridge"] / 1000.0))


if __name__ == "__main__":
    unittest.main()
