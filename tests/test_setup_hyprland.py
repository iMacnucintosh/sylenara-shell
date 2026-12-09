"""setup-hyprland.py in a sandboxed HOME: what it adds to hyprland.lua, and what it leaves alone."""
import json
import unittest
from pathlib import Path

from helpers import run_script, tmpdir

SCRIPT = "setup-hyprland.py"


def run(home: Path, *args: str, keyboard: str = "") -> dict:
    p = run_script(SCRIPT, list(args), home, {"SYLENARA_TEST_KEYBOARD": keyboard})
    return {**json.loads(p.stdout), "rc": p.returncode}


def conf(home: Path) -> Path:
    return home / ".config/hypr/hyprland.lua"


class Hyprland(unittest.TestCase):
    def test_adds_a_block_once_and_keeps_the_user_content(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })\n')
            self.assertEqual(run(home, "--check")["status"], "needed")
            self.assertEqual(conf(home).read_text().count("sylenara"), 0)  # --check writes nothing
            self.assertEqual(run(home)["status"], "done")
            text = conf(home).read_text()
            self.assertIn("hl.monitor(", text)
            self.assertEqual(text.count(">>> sylenara"), 1)
            self.assertIn('hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")', text)
            self.assertIn("start-shell-with-tray-watcher.sh", text)
            for name in ("sylenara-monitors", "sylenara-input", "sylenara-binds", "sylenara-activity-rules", "sylenara-animation"):
                self.assertIn(f'"{name}"', text)
            self.assertIn("pcall(require", text)
            self.assertEqual(Path(str(conf(home)) + ".sylenara-backup").read_text().count("sylenara"), 0)
            before = text
            self.assertEqual(run(home)["status"], "already")
            self.assertEqual(conf(home).read_text(), before)

    def test_does_not_repeat_what_the_file_already_does(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")\n'
                                  'hl.on("hyprland.start", function() hl.exec_cmd("syl shell -d") end)\n'
                                  'require("sylenara-binds")\nrequire("sylenara-monitors")\n')
            self.assertEqual(run(home, "--check")["notes"], ["the configuration already starts the shell"])
            self.assertEqual(run(home)["status"], "done")
            text = conf(home).read_text()
            self.assertEqual(text.count("QT_QPA_PLATFORMTHEME"), 1)
            self.assertEqual(text.count("syl shell"), 1)
            self.assertEqual(text.count('"sylenara-binds"'), 1)
            self.assertIn('"sylenara-input"', text)

    def test_a_file_that_already_has_everything_is_not_touched(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            text = ('hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")\nhl.exec_cmd("qs -c sylenara")\n'
                    'hl.config({ misc = { disable_hyprland_logo = true }, general = { border_size = 0 } })\n'
                    + "".join(f'require("{n}")\n' for n in ("sylenara-monitors", "sylenara-input", "sylenara-binds", "sylenara-activity-rules", "sylenara-animation")))
            conf(home).write_text(text)
            self.assertEqual(run(home)["status"], "already")
            self.assertEqual(conf(home).read_text(), text)
            self.assertFalse(Path(str(conf(home)) + ".sylenara-backup").exists())

    def test_creates_the_file_when_there_is_none(self):
        with tmpdir() as d:
            home = Path(d)
            self.assertEqual(run(home)["status"], "done")
            self.assertIn(">>> sylenara", conf(home).read_text())

    def test_a_result_that_is_not_valid_is_not_written(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text("this is not lua (\n")
            r = run(home)
            if r["status"] == "failed":  # only when luac or Hyprland is there to tell
                self.assertEqual(conf(home).read_text(), "this is not lua (\n")
                self.assertEqual(r["rc"], 1)


if __name__ == "__main__":
    unittest.main()


class Keyboard(unittest.TestCase):
    def test_the_system_layout_replaces_hyprlands_default_us(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.config({ input = { kb_layout = "us", kb_variant = "" } })\n')
            self.assertEqual(run(home, keyboard="es")["status"], "done")
            self.assertIn('kb_layout = "es"', conf(home).read_text())
            self.assertEqual(run(home, keyboard="es")["status"], "already")

    def test_a_layout_of_your_own_is_left_alone(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.config({ input = { kb_layout = "de" } })\n')
            run(home, keyboard="es")
            self.assertNotIn('kb_layout = "es"', conf(home).read_text())

    def test_nothing_when_the_system_is_us_or_unknown(self):
        for layout in ("", "us"):
            with tmpdir() as d:
                home = Path(d)
                run(home, keyboard=layout)
                self.assertEqual(conf(home).read_text().count("kb_layout = \"us\", kb_variant = \"\" } })"), 0)

    def test_the_variant_goes_with_it(self):
        with tmpdir() as d:
            home = Path(d)
            run(home, keyboard="es:cat")
            self.assertIn('kb_layout = "es", kb_variant = "cat"', conf(home).read_text())


class Wallpaper(unittest.TestCase):
    def test_hyprlands_wallpaper_is_turned_off(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.config({ misc = { disable_hyprland_logo = false } })\n')
            run(home)
            self.assertIn("disable_hyprland_logo = true", conf(home).read_text().split(">>> sylenara")[1])

    def test_left_alone_when_the_configuration_already_does_it(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.config({ misc = { disable_hyprland_logo = true } })\n')
            run(home)
            self.assertNotIn("disable_splash_rendering", conf(home).read_text())


class Borders(unittest.TestCase):
    def write(self, home: Path, text: str) -> str:
        conf(home).parent.mkdir(parents=True)
        conf(home).write_text(text)
        run(home)
        return conf(home).read_text()

    def test_hyprlands_default_border_goes(self):
        with tmpdir() as d:
            text = self.write(Path(d), 'hl.config({ general = { gaps_in = 5, border_size = 2 } })\n')
            self.assertIn("border_size = 0", text.split(">>> sylenara")[1])

    def test_no_border_setting_means_hyprlands_default(self):
        with tmpdir() as d:
            self.assertIn("border_size = 0", self.write(Path(d), "-- empty\n").split(">>> sylenara")[1])

    def test_a_width_of_your_own_is_left_alone(self):
        with tmpdir() as d:
            text = self.write(Path(d), 'hl.config({ general = { border_size = 3 } })\n')
            self.assertNotIn("border_size = 0", text)

    def test_already_without_borders_adds_nothing(self):
        with tmpdir() as d:
            text = self.write(Path(d), 'hl.config({ general = { border_size = 0 } })\n')
            self.assertEqual(text.count("border_size"), 1)

    def test_commented_settings_do_not_count(self):
        with tmpdir() as d:
            text = self.write(Path(d), 'hl.config({ general = { border_size = 2 } })\n-- border_size = 4,\n')
            self.assertIn("border_size = 0", text.split(">>> sylenara")[1])

    def test_a_new_configuration_from_hyprlands_default_has_no_borders(self):
        with tmpdir() as d:
            home = Path(d)
            run(home)
            self.assertIn("border_size = 0", conf(home).read_text().split(">>> sylenara")[1])


class Refresh(unittest.TestCase):
    """What the shell runs after an update: once per version, only on a configuration that has the block."""

    def test_brings_an_old_block_up_to_date_once(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            conf(home).write_text('hl.config({ general = { border_size = 2 } })\n'
                                  '-- >>> sylenara (added by Sylenara: remove this block to disconnect it) >>>\n'
                                  'hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")\n-- <<< sylenara <<<\n')
            self.assertEqual(run(home, "--refresh", "0.14.0")["status"], "done")
            text = conf(home).read_text()
            self.assertEqual(text.count(">>> sylenara"), 1)
            self.assertIn("border_size = 0", text.split(">>> sylenara")[1])
            # Removed by hand inside the block: the same version does not put it back
            conf(home).write_text(text.replace("hl.config({ general = { border_size = 0 } })\n", ""))
            self.assertEqual(run(home, "--refresh", "0.14.0")["status"], "already")
            self.assertNotIn("border_size = 0", conf(home).read_text())

    def test_a_configuration_without_the_block_is_left_alone(self):
        with tmpdir() as d:
            home = Path(d)
            conf(home).parent.mkdir(parents=True)
            text = 'hl.config({ general = { border_size = 2 } })\nhl.exec_cmd("syl shell -d")\n'
            conf(home).write_text(text)
            self.assertEqual(run(home, "--refresh", "0.14.0")["status"], "skipped")
            self.assertEqual(conf(home).read_text(), text)

    def test_no_configuration_is_not_created(self):
        with tmpdir() as d:
            home = Path(d)
            self.assertEqual(run(home, "--refresh", "0.14.0")["status"], "skipped")
            self.assertFalse(conf(home).exists())
