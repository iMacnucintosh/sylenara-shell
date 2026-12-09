"""installer.py: what it plans for different systems, and that --dry-run changes nothing."""
import io
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path

from helpers import load

inst = load("installer")


def bare() -> "inst.Facts":
    """Arch with nothing of ours: no AUR helper, no Hyprland, a desktop (no built-in screen), another display manager."""
    return inst.Facts(arch=True, helper=None, installed={"git"}, in_aur=set(inst.AUR_DEPS),
                      display_manager="sddm")


def with_repo(**k) -> "inst.Facts":
    """A bare system where the package repository answers."""
    f = bare()
    f.repo_online = True
    for a, v in k.items():
        setattr(f, a, v)
    return f


def ids(items, **where):
    return [i.id for i in items if all(getattr(i, k) == v for k, v in where.items())]


class Plan(unittest.TestCase):
    def test_a_bare_system_needs_everything_in_order(self):
        items = inst.build_plan(bare())
        order = ids(items)
        self.assertLess(order.index("aur-helper"), order.index("aur-deps"))
        self.assertLess(order.index("aur-deps"), order.index("sylenara-cli-git"))
        pkgs = [i for i in order if i.endswith("-git")]
        self.assertEqual(pkgs, ["sylenara-cli-git", "seeker-git", "things-git", "veo-git", "sylenara-shell-git"])  # the shell last
        for i in items:
            if i.group == "Required":
                self.assertTrue(i.required)
                self.assertTrue(i.on, i.id)

    def test_nothing_is_required_twice(self):
        f = bare()
        f.helper = "yay"
        f.installed |= {"git", "base-devel", "hyprland", *inst.AUR_DEPS}
        items = inst.build_plan(f)
        todo = {i.id for i in items if i.todo and i.group == "Required"}
        self.assertEqual(todo, {"sylenara-cli-git", "seeker-git", "things-git", "veo-git", "sylenara-shell-git"})

    def test_our_packages_come_from_the_aur_when_they_are_there_and_from_github_when_not(self):
        f = bare()
        f.in_aur.add("seeker-git")
        steps = {i.id: i.steps[0] for i in inst.build_plan(f) if i.id.endswith("-git")}
        self.assertEqual(steps["seeker-git"].kind, "aur")
        self.assertEqual(steps["things-git"].kind, "build")
        self.assertTrue(steps["things-git"].args[1].endswith("/things"))

    def test_the_stable_quickshell_is_removed_first(self):
        f = bare()
        f.installed |= {"quickshell"}
        order = ids(inst.build_plan(f))
        self.assertIn("quickshell-conflict", order)
        self.assertLess(order.index("quickshell-conflict"), order.index("aur-deps"))
        f.installed |= {"quickshell-git"}
        self.assertNotIn("quickshell-conflict", ids(inst.build_plan(f)))

    def test_the_clock_font_the_recorder_and_ddcutil_come_with_the_shell(self):
        # parts of Sylenara, not options: dependencies of its package, not items of the list
        ids = {i.id for i in inst.build_plan(bare())}
        self.assertFalse(ids & {"rubik", "recorder", "ddcutil"})
        self.assertIn("ttf-rubik-vf", inst.AUR_DEPS)
        srcinfo = (Path(__file__).resolve().parent.parent / "packaging" / ".SRCINFO").read_text()
        for pkg in ("ttf-rubik-vf", "gpu-screen-recorder", "ddcutil"):
            self.assertIn(f"\tdepends = {pkg}\n", srcinfo)

    def test_the_login_screen_is_one_root_script_and_can_be_left_out(self):
        items = {i.id: i for i in inst.build_plan(bare())}
        login = items["login-screen"]
        self.assertTrue(login.on and login.root)
        self.assertIn("sddm", inst.describe(login, bare()))  # it says which display manager it replaces
        scripts = [s.args[0] for s in login.steps if s.kind == "root"]
        self.assertTrue(any(a.endswith("install-system.sh") for a in scripts))
        self.assertNotIn("login-screen", ids(inst.build_plan(bare(), login_screen=False)))

    def test_the_browser_colours_run_only_their_own_root_step(self):
        f = bare()
        f.browser_policy_needed = True
        item = {i.id: i for i in inst.build_plan(f)}["browser-colours"]
        self.assertTrue(item.on and item.root)
        self.assertTrue(item.hidden)  # automatic: not in the list, cannot be switched off
        self.assertEqual(item.steps[0].args[-2:], ["--only", "browser-policy"])  # not the login screen
        f.browser_policy_needed = False
        self.assertFalse({i.id: i for i in inst.build_plan(f)}["browser-colours"].todo)
        step = Path(__file__).resolve().parent.parent / "scripts/system/20-browser-policy.sh"
        self.assertTrue(step.is_file())
        self.assertIn("caelestia.json", step.read_text())  # the old fixed colour goes

    def test_the_login_screen_script_does_what_the_installer_relies_on(self):
        script = (Path(__file__).resolve().parent.parent / "scripts/system/10-greeter.sh").read_text()
        # greetd becomes the display manager (the one in use is disabled, nothing is restarted)
        self.assertIn("systemctl enable -f greetd.service", script)
        self.assertIn('systemctl disable "$current.service"', script)
        self.assertNotIn("systemctl restart", script)
        # the logind drop-ins are installed
        self.assertIn("/etc/systemd/logind.conf.d/sylenara-greeter.conf", script)
        import subprocess
        self.assertEqual(subprocess.run(["bash", "-n", str(Path(__file__).resolve().parent.parent / "scripts/system/10-greeter.sh")]).returncode, 0)

    def test_every_dependency_outside_the_repositories_is_installed_from_the_aur(self):
        # makepkg -s installs the repository ones; anything else must be an AUR dependency or one of our packages
        import re, subprocess, shutil
        if not shutil.which("pacman"):
            self.skipTest("needs pacman")
        pkgbuild = (Path(__file__).resolve().parent.parent / "packaging" / "PKGBUILD").read_text()
        block = re.search(r"^depends=\((.*?)\)", pkgbuild, re.S | re.M).group(1)
        deps = re.findall(r"['\"]([^'\"]+)['\"]", block)
        ours = {p for p, _ in inst.PACKAGES}
        missing = [d for d in deps if d not in ours and d not in inst.AUR_DEPS
                   and subprocess.run(["pacman", "-Si", d], capture_output=True).returncode != 0]
        self.assertEqual(missing, [])

    def test_the_setup_steps_use_the_installed_shell_not_the_clone(self):
        # planned before the package exists: hyprland.lua must still point at /etc/xdg, not at the folder cloned
        items = {i.id: i for i in inst.build_plan(bare())}
        for item in ("hyprland-config", "first-run", "login-screen"):
            for step in items[item].steps:
                if step.kind in ("user", "root"):
                    self.assertTrue(all(str(inst.ROOT) not in a for a in step.args), (item, step.args))
        hook = items["hyprland-config"].steps[0].args
        self.assertEqual(hook[hook.index("--shell-dir") + 1], str(inst.INSTALLED_SHELL))

    def test_zen_is_recommended_but_only_preselected_without_a_browser(self):
        zen = {i.id: i for i in inst.build_plan(bare())}["zen"]
        self.assertEqual(zen.group, "Recommended")
        self.assertTrue(zen.on)
        self.assertEqual(zen.steps[0].kind, "aur")
        f = bare()
        f.browser = "firefox"
        zen = {i.id: i for i in inst.build_plan(f)}["zen"]
        self.assertTrue(zen.todo)
        self.assertFalse(zen.on)

    def test_versions_compare_with_the_release(self):
        self.assertTrue(inst.behind("0.4.0.r12.gabcdef-1", "v0.5.0"))
        self.assertFalse(inst.behind("0.5.0.r0.gabcdef-1", "v0.5.0"))
        self.assertFalse(inst.behind("0.5.0.r7.gabcdef-1", "v0.5.0"))     # built from main after the release
        self.assertFalse(inst.behind(None, "v0.5.0"))
        self.assertFalse(inst.behind("0.4.0.r1.g1-1", None))               # no release known: nothing to say
        self.assertTrue(inst.behind("0.9.0.r0.g1-1", "v0.10.0"))           # numbers, not text
        self.assertTrue(inst.behind("r32.9d7e99a-1", "v0.1.2"))            # the old numbering, by commit

    def test_packages_are_built_from_their_release_and_updated_when_behind(self):
        f = bare()
        f.releases = {"sylenara-shell": "v0.5.0", "seeker": "v0.1.2"}
        f.installed |= {"seeker-git"}
        f.versions = {"seeker-git": "0.1.1.r3.gabc-1"}
        items = {i.id: i for i in inst.build_plan(f)}
        self.assertEqual(items["sylenara-shell-git"].steps[0].args[3], "v0.5.0")
        seeker = items["seeker-git"]
        self.assertTrue(seeker.todo)
        self.assertEqual(seeker.why_args, ("0.1.1", "0.1.2"))
        f.versions = {"seeker-git": "0.1.2.r0.gabc-1"}
        self.assertFalse({i.id: i for i in inst.build_plan(f)}["seeker-git"].todo)

    def test_a_release_build_clones_that_tag_and_tells_the_pkgbuild(self):
        r = inst.Runner(dry=True, helper=None, log=None)
        calls = []
        r.run = lambda cmd, **k: calls.append((cmd, k)) or True
        r.step(inst.Step("build", ["seeker-git", "https://github.com/iMacnucintosh/seeker", "packaging", "v0.1.2"]))
        clone = next(c for c, _ in calls if c[0] == "git")
        self.assertIn("--branch", clone)
        self.assertEqual(clone[clone.index("--branch") + 1], "v0.1.2")
        make = next(k for c, k in calls if c[0] == "makepkg")
        self.assertEqual(make["env"], {"SYLENARA_REF": "v0.1.2"})

    def test_without_a_terminal_every_sudo_uses_the_shells_askpass(self):
        import os
        from unittest import mock
        with mock.patch.dict(os.environ, {"SUDO_ASKPASS": "/x/askpass"}), mock.patch.object(inst.sys.stdin, "isatty", return_value=False):
            r = inst.Runner(dry=True, helper="yay", log=None)
        self.assertTrue(r.askpass)
        calls = []
        r.run = lambda cmd, **k: calls.append(cmd) or True
        r.step(inst.Step("pacman", ["greetd"]))
        r.step(inst.Step("aur", ["libcava"]))
        r.step(inst.Step("root", ["/x/install-system.sh"]))
        r.step(inst.Step("write-root", ["/etc/x.conf", "x\n"]))
        self.assertEqual(calls[0][:2], ["sudo", "-A"])
        self.assertIn("--sudoflags=-A", calls[1])
        self.assertEqual(calls[2][:2], ["sudo", "-A"])
        self.assertEqual(calls[3][:2], ["sudo", "-A"])
        with mock.patch.dict(os.environ, {}, clear=False), mock.patch.object(inst.sys.stdin, "isatty", return_value=True):
            os.environ.pop("SUDO_ASKPASS", None)
            self.assertFalse(inst.Runner(dry=True, helper="yay", log=None).askpass)

    def test_extensions_are_not_part_of_it(self):
        # they are installed later from Things; the installer only says so at the end
        self.assertNotIn("extensions", ids(inst.build_plan(bare())))

    def test_what_is_done_is_not_offered(self):
        f = bare()
        f.hyprland_needed = False
        f.first_run_needed = False
        f.greeter_installed = True
        f.installed |= {"sylenara-shell-git"}
        f.versions["sylenara-shell-git"] = f.greeter_version = "0.5.7.r0.gabc-1"
        f.releases["sylenara-shell"] = "v0.5.7"
        items = {i.id: i for i in inst.build_plan(f)}
        for i in ("hyprland-config", "first-run", "login-screen"):
            self.assertFalse(items[i].todo)
            self.assertFalse(items[i].on)

    def test_the_login_screen_follows_the_shell(self):
        # its QML and scripts are root's copies of the shell's: copied again when the shell changes
        f = bare()
        f.greeter_installed = True
        f.installed |= {"sylenara-shell-git"}
        f.versions["sylenara-shell-git"] = f.greeter_version = "0.5.6.r0.gabc-1"
        f.releases["sylenara-shell"] = "v0.5.7"
        login = {i.id: i for i in inst.build_plan(f)}["login-screen"]
        self.assertTrue(login.todo and login.on)
        self.assertEqual(login.title, "Update the login screen")
        # copied from another build than the one installed (installed before it kept a version)
        f.releases["sylenara-shell"] = "v0.5.6"
        f.greeter_version = ""
        self.assertTrue({i.id: i for i in inst.build_plan(f)}["login-screen"].todo)


class Run(unittest.TestCase):
    def test_dry_run_prints_the_commands_and_runs_nothing(self):
        r = inst.Runner(dry=True, helper="yay", log=None)
        items = inst.build_plan(bare())
        calls = []
        r.run = lambda cmd, **k: calls.append(cmd) or True      # even the printing must not reach a subprocess
        with redirect_stdout(io.StringIO()):
            results = inst.execute(items, r)
        self.assertTrue(calls)
        self.assertTrue(all(s in ("done", "skipped") for _, s, _ in results))
        flat = [" ".join(c) for c in calls]
        self.assertTrue(any(c.startswith("sudo pacman -S --needed --noconfirm") for c in flat))
        self.assertTrue(any(c.startswith("yay -S") for c in flat))

    def test_makepkg_uses_the_cached_sudo(self):
        # makepkg's own default is "sudo -k", which asks for the password again, unseen, and times out
        r = inst.Runner(dry=True, helper=None, log=None)
        calls = []
        r.run = lambda cmd, **k: calls.append(cmd) or True
        r.step(inst.Step("build", ["yay-bin", "https://aur.archlinux.org/yay-bin.git"]))
        build = next(c for c in calls if c[0] == "makepkg")
        self.assertEqual(build[1], "--config")
        self.assertIn("PACMAN_AUTH=(sudo)", inst.MAKEPKG_CONF)
        self.assertIn("source /etc/makepkg.conf", inst.MAKEPKG_CONF)

    def test_the_makepkg_configuration_is_valid_bash(self):
        import subprocess, tempfile
        with tempfile.NamedTemporaryFile("w", suffix=".conf") as f:
            f.write(inst.MAKEPKG_CONF + 'printf "%s" "${PACMAN_AUTH[*]}"\n')
            f.flush()
            out = subprocess.run(["bash", f.name], capture_output=True, text=True)
        self.assertEqual(out.stdout, "sudo")

    def test_build_jobs_fit_in_memory(self):
        gib = 1024 * 1024
        self.assertEqual(inst.build_jobs(mem_kib=4 * gib, cpus=8), 2)      # a small VM
        self.assertEqual(inst.build_jobs(mem_kib=3 * gib, cpus=8), 1)
        self.assertEqual(inst.build_jobs(mem_kib=1 * gib, cpus=8), 1)      # never zero
        self.assertEqual(inst.build_jobs(mem_kib=64 * gib, cpus=12), 12)   # plenty: all the cores
        self.assertEqual(inst.build_jobs(mem_kib=0, cpus=6), 6)            # unknown memory: no limit

    def test_the_users_own_build_flags_win(self):
        import os
        from unittest import mock
        with mock.patch.dict(os.environ, {"MAKEFLAGS": "-j7"}, clear=False):
            os.environ.pop("CMAKE_BUILD_PARALLEL_LEVEL", None)
            n = inst.limit_build_jobs()
            self.assertEqual(os.environ["MAKEFLAGS"], "-j7")
            self.assertEqual(os.environ["CMAKE_BUILD_PARALLEL_LEVEL"], str(n))

    def test_a_killed_compiler_is_recognised(self):
        self.assertTrue(inst.out_of_memory(["c++: fatal error: la señal Terminado (killed) terminó el programa cc1plus"]))
        self.assertTrue(inst.out_of_memory(["g++: internal compiler error: Killed (program cc1plus)"]))
        self.assertFalse(inst.out_of_memory(["error: undefined reference to foo"]))

    def test_an_earlier_build_is_removed_even_with_read_only_parts(self):
        import os, tempfile
        with tempfile.TemporaryDirectory() as d:
            old = Path(d) / "sylenara-shell-git"
            (old / "src" / "locked").mkdir(parents=True)
            (old / "src" / "locked" / "file").write_text("x")
            os.chmod(old / "src" / "locked" / "file", 0o444)
            os.chmod(old / "src" / "locked", 0o555)                 # a read-only directory: plain rmtree fails here
            (old / "pkg" / "inner").mkdir(parents=True)
            os.chmod(old / "pkg", 0o000)                            # one it cannot even read (what makepkg left in the VM)
            r = inst.Runner(dry=False, helper=None, log=None)
            self.assertTrue(r.remove_tree(old))
            self.assertFalse(old.exists())

    def test_a_folder_it_cannot_remove_does_not_stop_it(self):
        import tempfile
        from unittest import mock
        with tempfile.TemporaryDirectory() as d:
            old = Path(d) / "x"
            old.mkdir()
            r = inst.Runner(dry=False, helper=None, log=None)
            with mock.patch.object(inst.shutil, "rmtree", side_effect=PermissionError("root owns it")):
                self.assertFalse(r.remove_tree(old))                # no exception: the caller builds elsewhere

    def test_a_required_failure_stops_the_rest(self):
        r = inst.Runner(dry=True, helper="yay", log=None)
        r.run = lambda cmd, **k: False
        with redirect_stdout(io.StringIO()):
            results = inst.execute(inst.build_plan(bare()), r)
        self.assertEqual([s for _, s, _ in results if s == "failed"], ["failed"])
        self.assertLess(len(results), len(inst.build_plan(bare())))

    def test_an_optional_failure_does_not_stop_the_rest(self):
        f = bare()
        f.helper = "yay"
        f.installed |= {"base-devel", "hyprland", *inst.AUR_DEPS, *(p for p, _ in inst.PACKAGES)}
        r = inst.Runner(dry=True, helper="yay", log=None)
        r.run = lambda cmd, **k: False
        with redirect_stdout(io.StringIO()):
            results = inst.execute(inst.build_plan(f), r)
        self.assertGreater(len([1 for _, s, _ in results if s == "failed"]), 1)


class Options(unittest.TestCase):
    def test_parse(self):
        o = inst.parse(["--yes", "--dry-run", "--skip", "ddcutil,rubik", "--no-login-screen"])
        self.assertTrue(o["yes"] and o["dry"] and not o["login"])
        self.assertEqual(o["skip"], {"ddcutil", "rubik"})

    def test_refuses_what_it_does_not_know(self):
        with self.assertRaises(SystemExit):
            inst.parse(["--format-disk"])



class Look(unittest.TestCase):
    def test_plain_output_when_there_is_no_colour_terminal(self):
        ui = sys.modules["installer_ui"]
        out = io.StringIO()
        with redirect_stdout(out):
            ui.banner("A Material You shell for Hyprland", "v9.9.9")
        text = out.getvalue()
        self.assertNotIn("\x1b", text)            # stdout is not a terminal here
        self.assertIn("╔═╗", text)
        self.assertIn("A Material You shell for Hyprland", text)
        self.assertIn("v9.9.9", text)
        self.assertEqual(len([l for l in text.splitlines() if any(c in l for c in "╔╚╠║╦╩")]), 3)

    def test_a_failing_command_shows_its_last_lines_and_stops_a_required_item(self):
        r = inst.Runner(dry=False, helper="yay", log=None)
        item = inst.Item("x", "Required", "Something", "why", False, required=True,
                         steps=[inst.Step("user", ["sh", "-c", "echo building; echo it broke >&2; exit 3"])])
        out = io.StringIO()
        with redirect_stdout(out):
            results = inst.execute([item], r)
        self.assertEqual(results[0][1], "failed")
        self.assertIn("it broke", out.getvalue())
        self.assertIn("Something", out.getvalue())

    def test_a_working_command_is_quiet(self):
        r = inst.Runner(dry=False, helper="yay", log=None)
        item = inst.Item("x", "Setup", "Something", "why", False, steps=[inst.Step("user", ["sh", "-c", "echo secret-output"])])
        out = io.StringIO()
        with redirect_stdout(out):
            results = inst.execute([item], r)
        self.assertEqual(results[0][1], "done")
        self.assertNotIn("secret-output", out.getvalue())   # it goes to the log, not the screen
        r2 = inst.Runner(dry=False, helper="yay", log=None, verbose=True)
        out2 = io.StringIO()
        with redirect_stdout(out2):
            inst.execute([item], r2)
        self.assertIn("secret-output", out2.getvalue())

    def test_the_demo_option_is_a_dry_run(self):
        o = inst.parse(["--demo"])
        self.assertTrue(o["demo"] and o["dry"])

    def test_the_description_box_has_the_same_width_on_every_line(self):
        ui = sys.modules["installer_ui"]
        lines = ui.box("Title", ["short", "a longer line of explanation"], 60)
        self.assertEqual(len({ui.visible(l) for l in lines}), 1)
        self.assertEqual(ui.visible(lines[0]), 60)
        self.assertTrue(lines[0].lstrip("\x1b[0-9;m").startswith("╭") or "╭" in lines[0])

    def test_title_words_capitalises_every_word_and_leaves_the_rest(self):
        ui = sys.modules["installer_ui"]
        self.assertEqual(ui.title_words("lets the brightness reach a monitor over DDC/CI"),
                         "Lets The Brightness Reach A Monitor Over DDC/CI")
        self.assertEqual(ui.title_words("para que funcione syl record"), "Para Que Funcione Syl Record")


class Repository(unittest.TestCase):
    def test_with_the_repository_everything_comes_ready_built(self):
        items = inst.build_plan(with_repo())
        order = [i.id for i in items]
        self.assertLess(order.index("repo"), order.index("aur-deps"))
        for it in items:
            if it.id == "aur-deps" or it.id in dict(inst.PACKAGES):
                self.assertEqual([s.kind for s in it.steps], ["sync"], it.id)
        # yay is only offered for Zen (no browser here), and not with a browser
        self.assertNotIn("aur-helper", ids(inst.build_plan(with_repo(browser="firefox")), on=True))

    def test_without_it_or_from_source_it_builds_as_before(self):
        for f in (bare(), with_repo(from_source=True)):
            items = inst.build_plan(f)
            self.assertNotIn("repo", [i.id for i in items])
            kinds = {s.kind for i in items if i.id in dict(inst.PACKAGES) for s in i.steps}
            self.assertNotIn("sync", kinds)

    def test_a_configured_repository_is_not_set_up_again(self):
        items = inst.build_plan(with_repo(repo_configured=True))
        self.assertFalse(next(i for i in items if i.id == "repo").todo)

    def test_sync_upgrades_the_whole_system_never_a_partial_upgrade(self):
        r = inst.Runner(dry=True, helper="yay", log=None)
        out = io.StringIO()
        with redirect_stdout(out):
            r.step(inst.Step("sync", ["veo-git"]))
        self.assertIn("pacman -Syu --needed --noconfirm veo-git", out.getvalue())

    def test_the_section_is_added_once_and_only_trusts_its_key(self):
        import subprocess
        import tempfile

        steps = inst.repo_steps()
        self.assertEqual(steps[1].args, ["pacman-key", "--init"])  # a keyring never set up cannot sign the key
        self.assertEqual(steps[3].args, ["pacman-key", "--lsign-key", inst.REPO_KEY])
        self.assertIn("BEGIN PGP PUBLIC KEY BLOCK", steps[0].args[1])
        with tempfile.TemporaryDirectory() as d:
            conf = Path(d) / "pacman.conf"
            conf.write_text("[core]\nInclude = /etc/pacman.d/mirrorlist\n")
            cmd = [*steps[4].args[:4], str(conf), steps[4].args[5]]
            for _ in range(2):
                subprocess.run(cmd, check=True)
            text = conf.read_text()
            self.assertEqual(text.count("[sylenara]"), 1)
            self.assertIn("SigLevel = Required", text)
            self.assertTrue(inst.repo_configured(conf))
            self.assertFalse(inst.repo_configured(Path(d) / "missing"))


class Translations(unittest.TestCase):
    def test_every_string_the_installer_shows_has_its_spanish(self):
        import re

        src = (Path(__file__).resolve().parent.parent / "scripts/installer.py").read_text()
        wanted = set(re.findall(r'\btr\(\s*"((?:[^"\\]|\\.)*)"', src)) | set(inst.GROUPS)
        for f in (bare(), inst.Facts(arch=True, helper="yay", installed={"quickshell"}), with_repo()):
            for it in inst.build_plan(f):
                wanted |= {it.title, it.why}
        self.assertEqual(sorted(w for w in wanted if w not in inst.ES), [])


if __name__ == "__main__":
    unittest.main()
