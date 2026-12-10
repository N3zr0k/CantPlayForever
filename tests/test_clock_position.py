"""Eigener Uhr-Rahmen (mittel/groß ohne LibDBIcon), Minimap-Kreis-Option, Skalierung der großen Uhr."""
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
CLOCK = ROOT / 'CantPlayForever' / 'Modules' / 'Clock'


class ClockPositionTests(unittest.TestCase):
    def test_options_and_locales(self):
        options = (CLOCK / 'Options.lua').read_text(encoding='utf-8')
        for key in ('largeScale', 'mediumOnMinimap', 'mediumAngle', 'mediumOffsetY'):
            self.assertIn(key, options)
        keys = ('LARGE_SCALE', 'LARGE_SCALE_DESC', 'MEDIUM_ON_MINIMAP', 'MEDIUM_ON_MINIMAP_DESC',
                'MEDIUM_ANGLE', 'MEDIUM_ANGLE_DESC', 'MEDIUM_OFFSET_Y', 'MEDIUM_OFFSET_Y_DESC')
        for lang in ('enUS', 'deDE', 'frFR'):
            text = (CLOCK / 'Locales' / (lang + '.lua')).read_text(encoding='utf-8')
            for key in keys:
                self.assertIn('L.' + key + ' =', text, lang + ' ' + key)

    def test_medium_is_no_minimap_button(self):
        code = (CLOCK / 'Clock.lua').read_text(encoding='utf-8')
        self.assertIn("CLOCK_FRAME_NAME = 'CantPlayForeverClock'", code)
        self.assertNotIn("DBIcon:Register('CantPlayForever'", code)

    def test_runtime(self):
        lua = shutil.which('lua5.1') or shutil.which('lua')
        if not lua:
            self.skipTest('lua nicht installiert')
        result = subprocess.run([lua, 'tests/clock_position_runtime.lua'], cwd=ROOT,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('ClockPosition OK', result.stdout)


if __name__ == '__main__':
    unittest.main()
