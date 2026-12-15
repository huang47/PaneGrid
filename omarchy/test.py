import re
import unittest
from pathlib import Path
from unittest.mock import patch

import panegrid as pg
import settings


class Placement(unittest.TestCase):
    def test_install(self):
        import tempfile

        import install

        with tempfile.TemporaryDirectory() as folder:
            for lua in (False, True):
                config = Path(folder) / ("bindings.lua" if lua else "bindings.conf")
                config.write_text("existing\n")
                install.update(config, lua, False, settings.defaults())
                install.update(config, lua, False, settings.defaults())
                self.assertEqual(config.read_text().count("panegrid.py"), 22)
                install.update(config, lua, True)
                self.assertEqual(config.read_text(), "existing\n")

    def test_settings(self):
        import tempfile

        rows = settings.defaults()
        rows[2].update(name="Wide", key="Y", mods=5)
        rows[3]["enabled"] = False
        rows[4]["tile"]["width"] = 9
        rows[4]["tile"]["x"] = 0
        with (
            tempfile.TemporaryDirectory() as folder,
            patch.object(Path, "home", return_value=Path(folder)),
            patch.object(settings, "PATH", Path(folder) / "prefs.json"),
            patch("subprocess.run"),
            patch("subprocess.check_output", return_value="") as errors,
        ):
            config = Path(folder) / ".config/hypr/bindings.conf"
            config.parent.mkdir(parents=True)
            config.write_text("# custom\n")
            settings.save(rows)
            self.assertEqual(settings.read(), rows)
            saved = config.read_text()
            self.assertIn("CTRL SHIFT, Y", saved)
            self.assertNotIn("tile-3\n", saved)
            errors.return_value = "config error"
            with self.assertRaises(ValueError):
                settings.save(settings.defaults())
            self.assertEqual(settings.read(), rows)
            self.assertEqual(config.read_text(), saved)
        for bad in ("A", "A;exec", "J\n"):
            rows[2].update(key=bad, mods=11)
            with self.assertRaises(ValueError):
                settings.validate(rows)

    def test_mac_parity(self):
        source = Path(__file__).resolve().parents[1].joinpath("main.swift").read_text()
        matches = re.findall(r'"([A-Z])", "[^"]+", Tile\(([0-9, ]+)\)', source)
        self.assertEqual(len(matches), 20)
        self.assertEqual(
            {k: tuple(map(int, v.split(","))) for k, v in matches}, pg.TILES
        )

    def test_geometry(self):
        m = {
            "width": 1800,
            "height": 3000,
            "transform": 1,
            "scale": 1.5,
            "x": -2000,
            "y": 0,
            "reserved": [0, 30, 0, 0],
        }
        self.assertEqual(pg.area(m), (-2000, 30, 2000, 1170))
        self.assertEqual(pg.frame(pg.area(m), pg.TILES["L"]), (-1000, 30, 1000, 1170))
        for n in (6, 12):
            self.assertEqual(
                pg.snap((-2000, 30, 1000, 1170), pg.area(m), n), (0, 0, 6, 12)
            )

    def test_fractional_edges(self):
        area = (-1729, 29, 1729, 935)
        for n in (6, 12):
            step = 12 // n
            for x in range(0, 12, step):
                for y in range(0, 12, step):
                    tile = (x, y, step, step)
                    self.assertEqual(pg.snap(pg.frame(area, tile), area, n), tile)

    def test_dispatch(self):
        for lua in (True, False):
            with patch.object(pg, "ctl", return_value="ok") as call:
                pg.apply("0x123", (-100, 30, 100, 200), lua)
                self.assertIn("address:0x123", str(call.call_args_list))
                self.assertIn("resize", str(call.call_args_list))
                self.assertIn("-100", str(call.call_args_list))
        with self.assertRaises(ValueError):
            pg.apply("bad", (0, 0, 10, 10), True)


if __name__ == "__main__":
    unittest.main()
