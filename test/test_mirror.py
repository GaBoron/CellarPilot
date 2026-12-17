"""Check Auto as well as the explicit Mother route in route_matrix."""
import os
from pathlib import Path
import unittest

import server


@unittest.skipUnless(Path(os.getenv("ISAAC_ENUMS", server.DEFAULT_ENUMS)).is_file(),
                     "Isaac enums required for Lua simulation")
class MirrorTests(unittest.TestCase):
    def test_auto_round_trip(self):
        # Fire first on Dross XL, or mirror first on a blind Downpour II.
        # Lost and Tainted Forgotten can pass directly through the mirror.
        for role in (0, 10, 35):
            for seed in (1, 3):
                with self.subTest(role=role, seed=seed):
                    _, path, error = server.load_game().routeChain(role, 1, seed, None)
                    self.assertFalse(error, f"{path} / {error}")
                    visits = path.split(">")
                    self.assertEqual(visits.count("fire"), int(role == 0))
                    self.assertEqual(visits.count("enter"), 1)
                    self.assertIn("treasure>knife>back>return>mirror", path)
