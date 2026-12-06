"""Offline tests for build_atlas.py (no osmium or network needed): python3 -m unittest"""
import unittest
import build_atlas as b


def feat(geom, **tags):
    return {"type": "Feature", "geometry": geom, "properties": {"@type": "way", "@id": abs(hash(str(tags))) % 10**8, **tags}}


class T(unittest.TestCase):
    def test_classify(self):
        self.assertEqual(b.classify({"natural": "beach"}), ("beach", "sandy"))
        self.assertEqual(b.classify({"natural": "beach", "surface": "pebbles"}), ("beach", "rocky"))
        self.assertEqual(b.classify({"man_made": "breakwater"}), ("harbor", "rocky"))
        self.assertEqual(b.classify({"waterway": "dam"}), ("dam", "mixed"))
        self.assertEqual(b.classify({"natural": "water", "water": "reservoir"}), ("reservoir", "mixed"))
        self.assertEqual(b.classify({"natural": "water"}), ("lake", "mixed"))
        self.assertIsNone(b.classify({"natural": "water", "water": "pond"}))
        self.assertIsNone(b.classify({"highway": "residential"}))

    def test_build(self):
        casa = {"type": "Point", "coordinates": [-7.59, 33.57]}
        river = {"type": "LineString", "coordinates": [[-7.0 + i * 0.01, 33.0] for i in range(120)]}  # ~110 km
        lake = {"type": "Polygon", "coordinates": [[[-6.0, 33.0], [-5.99, 33.0], [-5.99, 33.01], [-6.0, 33.01], [-6.0, 33.0]]]}
        pond = {"type": "Polygon", "coordinates": [[[-6.0, 34.0], [-5.9999, 34.0], [-5.9999, 34.0001], [-6.0, 34.0]]]}
        feats = [
            {"type": "Feature", "geometry": casa, "properties": {"@type": "node", "@id": 1, "place": "city", "name": "Casablanca"}},
            feat({"type": "Point", "coordinates": [-7.61, 33.61]}, man_made="breakwater"),
            feat({"type": "Point", "coordinates": [-7.6101, 33.6101]}, man_made="breakwater"),  # duplicate (15 m)
            feat({"type": "Point", "coordinates": [-7.68, 33.59]}, natural="beach", name="Plage Aïn Diab", **{"name:ar": "شاطئ عين الذئاب"}),
            feat(river, waterway="river", name="Oued Test"),
            feat(river, waterway="river"),  # unnamed river: skipped
            feat(lake, natural="water", name="Lac Test"),
            feat(pond, natural="water", name="Tiny"),  # too small
        ]
        spots = b.build_spots(feats, "MA")
        envs = [s.env for s in spots]
        self.assertEqual(envs.count("harbor"), 1)
        self.assertEqual(envs.count("beach"), 1)
        self.assertEqual(envs.count("lake"), 1)
        self.assertGreaterEqual(envs.count("river"), 6)
        beach = next(s for s in spots if s.env == "beach")
        self.assertEqual(beach.region, "Casablanca")
        self.assertEqual(beach.name_ar, "شاطئ عين الذئاب")
        self.assertEqual(len({s.id for s in spots}), len(spots))
        self.assertEqual(next(s for s in spots if s.env == "harbor").name, "")


if __name__ == "__main__":
    unittest.main()
