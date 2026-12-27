"""Coordinate conversion checks (SDD section 9). Run: python3 -m unittest discover -s tests -p 'test_*.py'"""
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import geo  # noqa: E402


class GeoTest(unittest.TestCase):
    def test_origin(self):
        lat, lon = geo.local_to_wgs84(0, 0)
        self.assertAlmostEqual(lat, 59.5415, places=9)
        self.assertAlmostEqual(lon, 10.5570, places=9)

    def test_round_trip_under_1_cm(self):
        for x, z in ((-396, -396), (456, 296), (123.4, -77.7), (0, 0)):
            bx, bz = geo.wgs84_to_local(*geo.local_to_wgs84(x, z))
            self.assertLess(abs(bx - x), 0.01)
            self.assertLess(abs(bz - z), 0.01)

    def test_axes(self):
        lat, lon = geo.local_to_wgs84(100, 100)  # east and south of the origin
        self.assertGreater(lon, geo.LON0)
        self.assertLess(lat, geo.LAT0)

    def test_utm33_scale(self):
        # 100 m in the local frame is 100 m in UTM to within the grid scale factor.
        e0, n0 = geo.local_to_utm33(0, 0)
        e1, n1 = geo.local_to_utm33(100, 0)
        d = ((e1 - e0) ** 2 + (n1 - n0) ** 2) ** 0.5
        self.assertLess(abs(d - 100), 0.1)
        self.assertTrue(248000 < e0 < 250000 and 6608000 < n0 < 6610000)

    def test_dataset_crs_matches(self):
        with open(os.path.join(ROOT, "data", "tofte.json"), encoding="utf8") as f:
            crs = json.load(f)["meta"]["crs"]
        self.assertEqual(crs["origin_lat"], geo.LAT0)
        self.assertEqual(crs["origin_lon"], geo.LON0)
        self.assertAlmostEqual(crs["m_per_deg_lat"], geo.M_PER_DEG_LAT, places=3)


if __name__ == "__main__":
    unittest.main()
