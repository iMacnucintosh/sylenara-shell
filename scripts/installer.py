#!/usr/bin/env python3
"""Sylenara installer: from a bare Arch + Hyprland to the complete experience, in one terminal session.

  ./install.sh [options]            (install.sh makes sure git, base-devel and python are there, then runs this)

It looks at the system, shows what is missing and why, asks, and does it with a single password:
  Required      the Sylenara package repository (signed, ready-built packages), the libraries the shell builds on
                and the five packages of Sylenara: sylenara-cli, seeker, things, veo and the shell itself
  Recommended   the Zen browser (the clock font, the screen recorder and DDC/CI brightness come with the shell)
  Setup         hook the shell into Hyprland, create the first-run settings, connect kitty
  Login screen  greetd with the Sylenara greeter (replaces the display manager you have)
Nothing is changed before you confirm. It can be run again: it only does what is still missing.
Extensions are not part of it: they are installed later from Things.

Packages come ready-built and signed from Sylenara's own pacman repository ([sylenara] in /etc/pacman.conf), so
updates arrive with the system's. Without it (unreachable, or --from-source) they are built from the latest release of
each repository, with the AUR for the libraries; --main builds the latest commit instead (implies --from-source).
--update only brings the installed packages and their setup up to date (what the shell runs when it offers a new version).

Options:  --yes (accept the defaults)   --dry-run (show the commands, run nothing)   --list (what it found, JSON)
          --from-source (build instead of using the package repository)   --only ID[,ID]   --skip ID[,ID]   --no-login-screen   --demo (preview on a bare system)   --verbose (show the output of every command)   --help
Log: ~/.local/state/sylenara/install.log
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
from collections import deque
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import installer_ui as ui  # noqa: E402
ROOT = HERE.parent
INSTALLED_SHELL = Path("/etc/xdg/quickshell/sylenara")
GREETER_DIR = Path("/etc/greetd/sylenara")
GITHUB = "https://github.com/iMacnucintosh"
# Our packages, in the order they have to be installed (the shell depends on the other three)
PACKAGES = [("sylenara-cli-git", "sylenara-cli"), ("seeker-git", "seeker"), ("things-git", "things"), ("veo-git", "veo"),
            ("sylenara-shell-git", "sylenara-shell")]
# Commands of the usual web browsers: with one of them there, Zen is offered but not selected
# Chromium browsers take their bar colour from a managed policy under /etc: the theme writes ours, a file of the user
# that scripts/system/20-browser-policy.sh creates
BROWSER_POLICIES = [("google-chrome-stable", "/etc/opt/chrome/policies/managed"), ("chromium", "/etc/chromium/policies/managed"),
                    ("brave", "/etc/brave/policies/managed")]
BROWSERS = ["zen-browser", "firefox", "chromium", "google-chrome-stable", "brave", "librewolf", "vivaldi-stable", "epiphany"]
# Dependencies of the shell package that are not in the Arch repositories (makepkg -s cannot install them)
AUR_DEPS = ["quickshell-git", "qt6-m3shapes-git", "python-materialyoucolor", "libcava", "ttf-rubik-vf"]
# Sylenara's pacman repository: built and signed by iMacnucintosh/sylenara-packages (GitHub Actions)
REPO_NAME = "sylenara"
REPO_SERVER = "https://github.com/iMacnucintosh/sylenara-packages/releases/download/x86_64"
REPO_KEY = "D99127AC7375512EF97E86982CBF92E205BD0DC9"
REPO_KEY_FILE = "/etc/pacman.d/sylenara.gpg"
REPO_KEY_ARMOR = """-----BEGIN PGP PUBLIC KEY BLOCK-----

mDMEavxmfxYJKwYBBAHaRw8BAQdAPc3I5Gh4+UigEf7U2lv0lT11NEKjVfdTjGE0
Y0kTU5G0EVN5bGVuYXJhIHBhY2thZ2VziJAEExYKADgWIQTZkSesc3VRLvl+hpgs
v5LiBb0NyQUCavxmfwIbAwULCQgHAgYVCgkICwIEFgIDAQIeAQIXgAAKCRAsv5Li
Bb0NyZj7APsE7GBRZzxcJ4yJR2KrmssBsUP0IJUTya2amDqmuuHOMQD/X6XWjcZU
x1HTk0Q8TPe0f0YDxIJJKYqtQKznWyiLygI=
=sBMO
-----END PGP PUBLIC KEY BLOCK-----
"""
PACMAN_CONF = Path("/etc/pacman.conf")
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "sylenara"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "sylenara-install"

# makepkg installs with "sudo -k", which throws away the password the installer already checked, so sudo
# asks again where nobody sees it and gives up after five minutes. This configuration keeps everything
# from the system's makepkg.conf and only makes it use plain sudo (the cached password, kept alive).
MAKEPKG_CONF = """source /etc/makepkg.conf
for _conf in /etc/makepkg.conf.d/*.conf; do [[ -f $_conf ]] && source "$_conf"; done
PACMAN_AUTH=(sudo)
"""


def build_jobs(mem_kib: int | None = None, cpus: int | None = None) -> int:
    """Parallel compile jobs that fit in memory: about 2 GiB each (optimised C++ such as Quickshell)."""
    if mem_kib is None:
        try:
            mem_kib = next(int(l.split()[1]) for l in Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemTotal:"))
        except (OSError, StopIteration, ValueError):
            mem_kib = 0
    cpus = cpus or os.cpu_count() or 1
    if mem_kib <= 0:
        return cpus
    return max(1, min(cpus, mem_kib // (2 * 1024 * 1024)))


def limit_build_jobs() -> int:
    """Without this, a machine with little RAM (a VM) runs out of memory compiling and the compiler is killed.
    makepkg reads MAKEFLAGS; CMake projects built with Ninja read CMAKE_BUILD_PARALLEL_LEVEL. The user's own values win."""
    n = build_jobs()
    os.environ.setdefault("MAKEFLAGS", f"-j{n}")
    os.environ.setdefault("CMAKE_BUILD_PARALLEL_LEVEL", str(n))
    return n


def out_of_memory(lines) -> bool:
    """The compiler was killed (the usual sign of running out of memory while building)."""
    return any("killed" in l.lower() or "signal 9" in l.lower() for l in lines)

ES = {
    "Sylenara installer": "Instalador de Sylenara",
    "Required": "Necesario", "Recommended": "Recomendado", "Setup": "Configuración", "Login screen": "Pantalla de inicio de sesión",
    "Already done": "Ya hecho",
    "Nothing to do: everything is already in place.": "Nada que hacer: todo está ya en su sitio.",
    "Type the number of an item to switch it on or off, Enter to continue, q to quit": "Escribe el número de un elemento para activarlo o desactivarlo, Intro para continuar, q para salir",
    "Nothing has been changed yet.": "Todavía no se ha cambiado nada.",
    "Cancelled. Nothing was changed.": "Cancelado. No se ha cambiado nada.",
    "It did not finish: %s": "No terminó: %s",
    "Want more? Extensions (dashboard widgets, your Steam library, a VPN...) are installed from Things, in its Sylenara section.":
        "¿Quieres más? Las extensiones (widgets del dashboard, tu biblioteca de Steam, una VPN...) se instalan desde Things, en su sección Sylenara.",
    "The computer ran out of memory while compiling. Give it more RAM, or run the installer again with fewer builds at once: %s":
        "El equipo se quedó sin memoria al compilar. Dale más RAM o vuelve a lanzar el instalador compilando menos cosas a la vez: %s", "See the log: %s": "Mira el registro: %s",
    "Do not run this as root: the AUR packages cannot be built as root. Run it as your user; it asks for sudo when it needs it.": "No lo ejecutes como root: los paquetes del AUR no se pueden construir como root. Ejecútalo con tu usuario; pide sudo cuando lo necesita.",
    "This installer is for Arch Linux and its derivatives.": "Este instalador es para Arch Linux y derivados.",
    "sudo does not work for this user: it is needed to install packages.": "sudo no funciona con este usuario: hace falta para instalar paquetes.",
    "Base tools": "Herramientas base", "to build packages from the AUR and run this installer": "para construir paquetes del AUR y ejecutar este instalador",
    "Hyprland": "Hyprland", "the compositor Sylenara runs on": "el compositor sobre el que corre Sylenara",
    "AUR helper (yay)": "Ayudante del AUR (yay)", "to install packages that are only in the AUR": "para instalar paquetes que solo están en el AUR",
    "Sylenara package repository": "Repositorio de paquetes de Sylenara",
    "signed, ready-built packages: installing and updating takes seconds instead of compiling, and comes with the system's updates": "paquetes firmados y ya compilados: instalar y actualizar lleva segundos en vez de compilar, y llega con las actualizaciones del sistema",
    "Libraries from the AUR": "Librerías del AUR", "Quickshell (git version), the Material shapes, the colour library, the audio visualiser and the clock font the shell is built on": "Quickshell (versión git), las formas Material, la librería de color, el visualizador de audio y la fuente del reloj sobre los que se construye la shell",
    "Remove the stable Quickshell": "Quitar el Quickshell estable", "it conflicts with the git version the shell needs": "choca con la versión git que necesita la shell",
    "sylenara-cli": "sylenara-cli", "the sylenara command (shell, themes, wallpapers, screenshots)": "el comando sylenara (shell, temas, fondos, capturas)",
    "Seeker": "Seeker", "the file manager of Sylenara": "el explorador de archivos de Sylenara",
    "Things": "Things", "Veo": "Veo", "the package manager and extension manager": "el gestor de paquetes y de extensiones",
    "Sylenara shell": "Shell de Sylenara", "the shell itself, with its icons, GTK theme, fonts and tools": "la shell, con sus iconos, tema GTK, fuentes y herramientas",
    "Zen browser": "Navegador Zen",
    "Browser bar in your colours": "La barra del navegador con tus colores",
    "Chrome, Chromium and Brave follow the colours of each activity":
        "Chrome, Chromium y Brave siguen los colores de cada actividad",
    "a Firefox-based web browser that suits Sylenara": "un navegador web basado en Firefox que encaja con Sylenara",
    "a Firefox-based web browser that suits Sylenara; not selected because you already have a browser":
        "un navegador web basado en Firefox que encaja con Sylenara; no viene marcado porque ya tienes un navegador",
    "a new version: %s → %s": "una versión nueva: %s → %s",
    "Sylenara is up to date.": "Sylenara está al día.",
    "Hook Sylenara into Hyprland": "Enganchar Sylenara a Hyprland", "starts the shell with the session and loads its shortcuts and rules; your configuration is only added to, and copied first": "arranca la shell con la sesión y carga sus atajos y reglas; a tu configuración solo se le añade, y se copia antes",
    "First-run settings": "Ajustes del primer arranque", "the recommended settings, one activity with its wallpaper, and kitty connected to the colours": "los ajustes recomendados, una actividad con su fondo y kitty conectado a los colores",
    "Sylenara login screen": "Pantalla de inicio de sesión de Sylenara", "greetd with the Material You greeter; it replaces %s": "greetd con el greeter Material You; sustituye a %s",
    "greetd with the Material You greeter": "greetd con el greeter Material You",
    "the video player of Sylenara": "el reproductor de vídeo de Sylenara",
    "Veo opens your videos": "Veo abre tus vídeos", "the video player of Sylenara becomes the default one; a player you chose yourself is kept": "el reproductor de vídeo de Sylenara pasa a ser el predeterminado; si elegiste otro, se respeta",
    "Update the login screen": "Actualizar la pantalla de inicio de sesión", "brings it to the new version of the shell": "la pone al día con la versión nueva de la shell",
    "yes": "sí", "no": "no",
    "A Material You shell for Hyprland": "Una shell Material You para Hyprland",
    "This is what Sylenara needs on this computer. Nothing is changed until you press Enter.": "Esto es lo que Sylenara necesita en este equipo. No se cambia nada hasta que pulses Intro.",
    "↑↓ move   space switch on or off   enter install   q quit": "↑↓ moverse   espacio activar o desactivar   intro instalar   q salir",
    "%d of %d selected": "%d de %d seleccionados", "required": "necesario",
    "It will ask for your administrator password once.": "Pedirá tu contraseña de administrador una vez.",
    "No password needed.": "No hace falta contraseña.",
    "Installing": "Instalando", "Everything is ready": "Todo está listo", "Something did not go as planned": "Algo no ha salido como se esperaba",
    "Restart the computer to start using Sylenara": "Reinicia el equipo para empezar a usar Sylenara",
    "Your Hyprland configuration was copied to": "Tu configuración de Hyprland se copió en", "Details of every step": "Detalle de cada paso",
    "Welcome to Sylenara.": "Bienvenido a Sylenara.",
    "The installer will open the welcome guide the first time the shell starts.": "La primera vez que arranque la shell se abrirá la guía de bienvenida.",
    "(dry run: nothing was changed)": "(simulación: no se ha cambiado nada)",
    "Last lines of the output:": "Últimas líneas de la salida:",
}


def tr(text: str) -> str:
    lang = ""
    for key in ("LC_ALL", "LC_MESSAGES", "LANG"):
        v = os.environ.get(key, "")
        if v and v != "C" and not v.startswith("C."):
            lang = v.replace("-", "_").split(".")[0].split("_")[0].lower()
            break
    return ES.get(text, text) if lang == "es" else text


# ── What the system has ──────────────────────────────────────────────────────────────────────────

def sh(cmd: list[str], timeout: int = 20) -> tuple[int, str]:
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return r.returncode, r.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return 1, ""


@dataclass
class Facts:
    arch: bool = True
    is_root: bool = False
    helper: str | None = None
    installed: set[str] = field(default_factory=set)
    in_aur: set[str] = field(default_factory=set)         # of the packages we may need from there
    display_manager: str | None = None
    hyprland_needed: bool = True                            # setup-hyprland.py --check says it would change something
    first_run_needed: bool = True                           # same for the first-run settings and kitty
    player_status: str = "skipped"                          # setup-player.py --check: Veo as the video player
    greeter_installed: bool = False
    greeter_version: str = ""                               # the shell the login screen was copied from (its version file)
    versions: dict[str, str] = field(default_factory=dict)  # our packages that are installed → their version
    releases: dict[str, str] = field(default_factory=dict)  # our repositories → the tag of their latest release
    browser: str | None = None                              # a web browser that is already there (then Zen is not preselected)
    browser_policy_needed: bool = False                     # a Chromium browser whose colour policy the user cannot write
    repo_configured: bool = False                           # [sylenara] is in pacman.conf
    repo_online: bool = False                               # its database answers (only asked when not configured)
    from_source: bool = False                               # --from-source / --main: build, even with the repository

    @property
    def use_repo(self) -> bool:
        return not self.from_source and (self.repo_configured or self.repo_online)

    def have(self, pkg: str) -> bool:
        return pkg in self.installed


def provided(pkg: str) -> bool:
    return sh(["pacman", "-Qq", pkg])[0] == 0


def aur_knows(pkgs: list[str]) -> set[str]:
    if not pkgs:
        return set()
    url = "https://aur.archlinux.org/rpc/v5/info?" + "&".join("arg[]=" + p for p in pkgs)
    try:
        with urllib.request.urlopen(url, timeout=8) as r:
            return {i["Name"] for i in json.load(r).get("results", [])}
    except (OSError, ValueError, urllib.error.URLError):
        return set()


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def latest_release(repo: str) -> str | None:
    """The tag of the latest release of one of our repositories (what the installer and the updates install).
    github.com/<repo>/releases/latest redirects to …/releases/tag/<tag>: the web page, unlike the API, is not limited
    to 60 requests an hour without an account (the shell asks every few minutes)."""
    req = urllib.request.Request(f"https://github.com/iMacnucintosh/{repo}/releases/latest", method="HEAD",
                                 headers={"User-Agent": "sylenara-installer"})
    try:
        urllib.request.build_opener(_NoRedirect).open(req, timeout=8)
    except urllib.error.HTTPError as e:
        location = e.headers.get("Location", "") if e.code in (301, 302, 303, 307, 308) else ""
        return location.rsplit("/tag/", 1)[1] if "/tag/" in location else None
    except (OSError, urllib.error.URLError):
        return None
    return None


def repo_configured(conf: Path = PACMAN_CONF) -> bool:
    try:
        return re.search(rf"^\s*\[{REPO_NAME}\]\s*$", conf.read_text(), re.M) is not None
    except OSError:
        return False


def repo_online() -> bool:
    req = urllib.request.Request(f"{REPO_SERVER}/{REPO_NAME}.db", method="HEAD", headers={"User-Agent": "sylenara-installer"})
    try:
        with urllib.request.urlopen(req, timeout=8) as r:
            return r.status == 200
    except (OSError, urllib.error.URLError):
        return False


def installed_version(pkg: str) -> str | None:
    code, out = sh(["pacman", "-Q", pkg])
    return out.split()[1] if code == 0 and len(out.split()) > 1 else None


def version_tuple(version: str | None) -> tuple[int, int, int] | None:
    """0.4.0.r12.gabc-1 (a -git package) or v0.5.0 (a tag) → (0, 4, 0)."""
    m = re.match(r"v?(\d+)\.(\d+)\.(\d+)", version or "")
    return tuple(int(x) for x in m.groups()) if m else None


def behind(installed: str | None, tag: str | None) -> bool:
    """True when the release is newer than what is installed (a build from main after that release is not behind)."""
    have, latest = version_tuple(installed), version_tuple(tag)
    if installed and latest and not have:
        return True                      # numbered the old way (r32.9d7e99a, by commit): older than any release
    return bool(have and latest and have < latest)


def check_status(script: str) -> str:
    """What a setup script (--check: it changes nothing) says it would do: needed | already | seen | kept | ..."""
    path = installed_shell_dir() / "scripts" / script
    code, out = sh([sys.executable, str(path), "--check"], timeout=60)
    try:
        return json.loads(out)["status"]
    except (ValueError, KeyError, TypeError):
        return "needed" if code else "unknown"


def scan(from_main: bool = False, from_source: bool = False) -> Facts:
    f = Facts()
    f.from_source = from_source or from_main
    f.repo_configured = repo_configured()
    f.repo_online = f.repo_configured or (not f.from_source and repo_online())
    f.arch = Path("/etc/arch-release").exists() or shutil.which("pacman") is not None
    f.is_root = os.geteuid() == 0
    f.helper = next((h for h in ("yay", "paru") if shutil.which(h)), None)
    names = ["git", "base-devel", "hyprland", "quickshell", "quickshell-git", "greetd", "rsync", "zen-browser-bin", *AUR_DEPS, *(p for p, _ in PACKAGES)]
    f.installed = {n for n in dict.fromkeys(names) if provided(n)}
    f.in_aur = aur_knows([*AUR_DEPS, *(p for p, _ in PACKAGES)])
    unit = Path("/etc/systemd/system/display-manager.service")
    if unit.is_symlink():
        f.display_manager = os.path.basename(os.readlink(unit)).removesuffix(".service")
    f.hyprland_needed = check_status("setup-hyprland.py") in ("needed", "failed")
    f.first_run_needed = any(check_status(n) == "needed" for n in ("setup-defaults.py", "setup-kitty.py"))
    f.player_status = check_status("setup-player.py")
    f.greeter_installed = GREETER_DIR.is_dir() and f.display_manager == "greetd"
    try:
        f.greeter_version = (GREETER_DIR / "version").read_text().strip()
    except OSError:
        f.greeter_version = ""
    f.browser = next((b for b in BROWSERS if shutil.which(b)), None)
    f.browser_policy_needed = any(shutil.which(cmd) and not os.access(Path(d) / "sylenara.json", os.W_OK)
                                  for cmd, d in BROWSER_POLICIES)
    f.versions = {p: v for p, _ in PACKAGES if (v := installed_version(p))}
    # Friends get what has been released, not every commit (--main builds the latest commit instead)
    f.releases = {} if from_main else {repo: tag for _, repo in PACKAGES if (tag := latest_release(repo))}
    return f


# ── The plan ─────────────────────────────────────────────────────────────────────────────────────

@dataclass
class Step:
    kind: str            # pacman | sync (pacman -Syu with them) | aur | build | user | root | write-root
    args: list = field(default_factory=list)


@dataclass
class Item:
    id: str
    group: str
    title: str
    why: str
    root: bool
    todo: bool = True
    default: bool = True
    required: bool = False
    steps: list[Step] = field(default_factory=list)
    on: bool = True
    why_args: tuple = ()
    # Done under the hood when needed: not in the list, cannot be switched off, run with the rest (within its sudo)
    hidden: bool = False


def installed_shell_dir() -> Path:
    return INSTALLED_SHELL if INSTALLED_SHELL.is_dir() else ROOT


def repo_steps() -> list[Step]:
    """Trust the repository's key (only for it: a local signature) and add it at the end of pacman.conf."""
    section = f"\n[{REPO_NAME}]\nSigLevel = Required\nServer = {REPO_SERVER}\n"
    # --init first: signing our key locally needs pacman's own key, which a system whose keyring was never set up
    # (a container, some minimal installs) lacks; where it exists, --init changes nothing
    return [Step("write-root", [REPO_KEY_FILE, REPO_KEY_ARMOR]),
            Step("root", ["pacman-key", "--init"]),
            Step("root", ["pacman-key", "--add", REPO_KEY_FILE]),
            Step("root", ["pacman-key", "--lsign-key", REPO_KEY]),
            Step("root", ["sh", "-c", f'grep -q "^\\[{REPO_NAME}\\]" "$1" || printf "%s" "$2" >> "$1"', "_",
                          str(PACMAN_CONF), section])]


def build_plan(f: Facts, login_screen: bool = True) -> list[Item]:
    items: list[Item] = []
    helper = f.helper or "yay"

    def add(*a, **k) -> Item:
        it = Item(*a, **k)
        it.on = it.default and it.todo
        items.append(it)
        return it

    missing_tools = [p for p in ("git", "base-devel") if not f.have(p)]
    add("tools", "Required", "Base tools", "to build packages from the AUR and run this installer", True, todo=bool(missing_tools),
        required=True, steps=[Step("pacman", missing_tools)] if missing_tools else [])
    add("hyprland", "Required", "Hyprland", "the compositor Sylenara runs on", True, todo=not f.have("hyprland"), required=True,
        steps=[Step("pacman", ["hyprland"])])
    if f.use_repo:
        add("repo", "Required", "Sylenara package repository",
            "signed, ready-built packages: installing and updating takes seconds instead of compiling, and comes with the system's updates",
            True, todo=not f.repo_configured, required=True, steps=repo_steps())
    need_aur = [p for p in AUR_DEPS if not f.have(p)]
    own_from_aur = [p for p, _ in PACKAGES if not f.have(p) and p in f.in_aur]
    # With the repository nothing of ours comes from the AUR: the helper is only for Zen
    need_helper = f.helper is None and bool((not f.use_repo and (need_aur or own_from_aur))
                                            or (f.browser is None and not f.have("zen-browser-bin")))
    add("aur-helper", "Required", "AUR helper (yay)", "to install packages that are only in the AUR", True, todo=need_helper,
        required=True, steps=[Step("build", ["yay-bin", "https://aur.archlinux.org/yay-bin.git"])])
    conflict = f.have("quickshell") and not f.have("quickshell-git") and "quickshell-git" in need_aur
    if conflict:
        add("quickshell-conflict", "Required", "Remove the stable Quickshell", "it conflicts with the git version the shell needs",
            True, required=True, steps=[Step("root", ["pacman", "-Rdd", "--noconfirm", "quickshell"])])
    add("aur-deps", "Required", "Libraries from the AUR",
        "Quickshell (git version), the Material shapes, the colour library, the audio visualiser and the clock font the shell is built on", True, todo=bool(need_aur),
        required=True, steps=[Step("sync" if f.use_repo else "aur", need_aur)] if need_aur else [])
    labels = {"sylenara-cli-git": ("sylenara-cli", "the sylenara command (shell, themes, wallpapers, screenshots)"),
              "seeker-git": ("Seeker", "the file manager of Sylenara"), "things-git": ("Things", "the package manager and extension manager"),
              "veo-git": ("Veo", "the video player of Sylenara"),
              "sylenara-shell-git": ("Sylenara shell", "the shell itself, with its icons, GTK theme, fonts and tools")}
    for pkg, repo in PACKAGES:
        title, why = labels[pkg]
        tag = f.releases.get(repo, "")
        if f.use_repo:
            step = Step("sync", [pkg])
        elif pkg in f.in_aur:
            step = Step("aur", [pkg])
        else:
            step = Step("build", [pkg, f"{GITHUB}/{repo}", "packaging", tag])
        it = add(pkg, "Required", title, why, True, todo=not f.have(pkg) or behind(f.versions.get(pkg), tag), required=True,
                 steps=[step])
        if f.have(pkg) and it.todo:
            it.why, it.why_args = "a new version: %s → %s", (f.versions[pkg].split(".r")[0].split("-")[0], tag.lstrip("v"))
    add("zen", "Recommended", "Zen browser",
        "a Firefox-based web browser that suits Sylenara; not selected because you already have a browser" if f.browser
        else "a Firefox-based web browser that suits Sylenara",
        True, todo=not f.have("zen-browser-bin") and f.browser != "zen-browser", default=f.browser is None,
        steps=[Step("aur", ["zen-browser-bin"])])
    # The setup steps run after the packages, so they use the installed shell even though, while planning, it is
    # not there yet (otherwise hyprland.lua and the settings would point at the clone, which may be deleted)
    shell_dir = INSTALLED_SHELL if any(i.id == "sylenara-shell-git" for i in items) else installed_shell_dir()
    add("hyprland-config", "Setup", "Hook Sylenara into Hyprland",
        "starts the shell with the session and loads its shortcuts and rules; your configuration is only added to, and copied first",
        False, todo=f.hyprland_needed,
        steps=[Step("user", [sys.executable, str(shell_dir / "scripts" / "setup-hyprland.py"), "--shell-dir", str(shell_dir)])])
    add("first-run", "Setup", "First-run settings",
        "the recommended settings, one activity with its wallpaper, and kitty connected to the colours", False,
        todo=f.first_run_needed, steps=[Step("user", [sys.executable, str(shell_dir / "scripts" / "setup-defaults.py")]),
               Step("user", [sys.executable, str(shell_dir / "scripts" / "setup-kitty.py")])])
    # Veo opens videos: done once, also when Veo arrives with an update (it is not installed yet while planning)
    add("default-player", "Setup", "Veo opens your videos",
        "the video player of Sylenara becomes the default one; a player you chose yourself is kept", False,
        todo=f.player_status == "needed" or (f.player_status == "skipped" and not f.have("veo-git")),
        steps=[Step("user", [sys.executable, str(shell_dir / "scripts" / "setup-player.py")])])
    # Chrome, Chromium and Brave follow the colours of each activity: their policy file becomes the user's. Automatic,
    # also on --update (a browser installed later is picked up by the next one)
    add("browser-colours", "Setup", "Browser bar in your colours",
        "Chrome, Chromium and Brave follow the colours of each activity", True,
        todo=f.browser_policy_needed, hidden=True,
        steps=[Step("root", [str(shell_dir / "scripts" / "install-system.sh"), "--only", "browser-policy"])])
    if login_screen:
        dm = f.display_manager if f.display_manager not in (None, "greetd") else None
        steps = [Step("pacman", [p for p in ("greetd", "rsync") if not f.have(p)])] if not (f.have("greetd") and f.have("rsync")) else []
        # install-system.sh (10-greeter.sh) also makes greetd the display manager: it disables the one in use
        steps += [Step("root", [str(shell_dir / "scripts" / "install-system.sh")])]
        if not f.greeter_installed:
            add("login-screen", "Login screen", "Sylenara login screen",
                "greetd with the Material You greeter; it replaces %s" if dm else "greetd with the Material You greeter",
                True, todo=True, steps=steps)
        else:
            # Its QML and scripts are root's (a copy of the shell's): when the shell changes, copy them again
            shell = next((i for i in items if i.id == "sylenara-shell-git"), None)
            stale = (shell is not None and shell.todo) or (f.have("sylenara-shell-git")
                                                           and f.greeter_version != f.versions.get("sylenara-shell-git", ""))
            add("login-screen", "Login screen", "Update the login screen", "brings it to the new version of the shell",
                True, todo=stale, steps=steps)
    return items


# ── Doing it ─────────────────────────────────────────────────────────────────────────────────────

class Runner:
    """Runs the steps; `dry` only prints them. Quiet by default (a spinner and the log); `verbose` shows the output."""

    def __init__(self, dry: bool, helper: str | None, log: Path | None, verbose: bool = False):
        self.dry, self.helper, self.log, self.verbose = dry, helper or "yay", log, verbose
        # Run by the shell's updates (no terminal): every sudo asks the password the shell keeps in memory through
        # SUDO_ASKPASS (scripts/run-system-update.sh). From a terminal: sudo's own prompt, once, kept alive.
        self.askpass = bool(os.environ.get("SUDO_ASKPASS")) and not sys.stdin.isatty()
        self.sudo = ["sudo", "-A"] if self.askpass else ["sudo"]
        self._sudo_alive = False
        self.spinner: ui.Spinner | None = None
        self.recent: deque[str] = deque(maxlen=60)

    def _to_log(self, text: str) -> None:
        if self.log:
            with self.log.open("a") as fh:
                fh.write(text if text.endswith("\n") else text + "\n")

    def say(self, text: str) -> None:
        print(text, flush=True)
        self._to_log(text)

    def run(self, cmd: list[str], cwd: Path | None = None, input_text: str | None = None, env: dict | None = None) -> bool:
        line = "$ " + " ".join(cmd)
        self._to_log(line)
        if self.dry:
            print("   " + ui.style(line, dim=True))
            return True
        if self.spinner:
            self.spinner.detail = line
        try:
            p = subprocess.Popen(cmd, cwd=cwd, env={**os.environ, **env} if env else None,
                                 stdin=subprocess.PIPE if input_text is not None else subprocess.DEVNULL,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        except OSError as e:
            self._to_log(str(e))
            self.recent.append(str(e))
            return False
        if input_text is not None:
            p.stdin.write(input_text)
            p.stdin.close()
        for out in p.stdout:
            self._to_log(out)
            self.recent.append(out)
            if self.verbose:
                sys.stdout.write("   │ " + out)
            elif self.spinner and out.strip():
                self.spinner.detail = out.strip()
        return p.wait() == 0

    def remove_tree(self, path: Path) -> bool:
        """Remove an earlier build, even with folders it may not read or write; True if it is gone. It never raises:
        whatever stops it goes to the log, and the caller builds somewhere else."""
        if not path.exists():
            return True

        def force(_func, p, _exc):
            try:
                os.chmod(os.path.dirname(p), 0o700)
                if os.path.isdir(p) and not os.path.islink(p):
                    os.chmod(p, 0o700)
                    shutil.rmtree(p, onexc=force)
                else:
                    os.unlink(p)
            except OSError as e:
                self._to_log(f"could not remove {p}: {e}")

        try:
            shutil.rmtree(path, onexc=force)
        except Exception as e:  # noqa: BLE001 — a leftover folder must not stop the installer
            self._to_log(f"could not remove {path}: {e}")
        return not path.exists()

    def keep_sudo(self) -> bool:
        if self.dry:
            return True
        if self.askpass:
            return subprocess.run([*self.sudo, "-v"], stdin=subprocess.DEVNULL).returncode == 0
        if subprocess.run(["sudo", "-v"]).returncode != 0:
            return False
        self._sudo_alive = True

        def refresh() -> None:
            while self._sudo_alive:
                time.sleep(50)
                subprocess.run(["sudo", "-n", "-v"], capture_output=True)

        threading.Thread(target=refresh, daemon=True).start()
        return True

    def stop_sudo(self) -> None:
        self._sudo_alive = False

    def step(self, s: Step) -> bool:
        k, a = s.kind, s.args
        if k == "pacman":
            return not a or self.run([*self.sudo, "pacman", "-S", "--needed", "--noconfirm", *a])
        if k == "sync":
            # A fresh database with the whole system up to date (never -Sy alone: a partial upgrade breaks Arch)
            return not a or self.run([*self.sudo, "pacman", "-Syu", "--needed", "--noconfirm", *a])
        if k == "aur":
            return not a or self.run([self.helper, "-S", "--needed", "--noconfirm", *(["--sudoflags=-A"] if self.askpass else []), *a])
        if k == "build":
            name, url = a[0], a[1]
            sub = a[2] if len(a) > 2 else "."
            ref = a[3] if len(a) > 3 else ""             # a release tag: its PKGBUILD, and its code (SYLENARA_REF)
            work = CACHE / name
            conf = CACHE / "makepkg.conf"
            if not self.dry:
                CACHE.mkdir(parents=True, exist_ok=True)
                conf.write_text(MAKEPKG_CONF.replace("PACMAN_AUTH=(sudo)", "PACMAN_AUTH=(sudo -A)") if self.askpass else MAKEPKG_CONF)
                if not self.remove_tree(work):
                    # Something in an earlier build could not be removed: build somewhere new instead of failing
                    work = CACHE / f"{name}-{int(time.time())}"
            clone = ["git", "clone", "--depth", "1", *(["--branch", ref] if ref else []), url, str(work)]
            return self.run(clone) and \
                self.run(["makepkg", "--config", str(conf), "-si", "--noconfirm", "--needed"], cwd=(work / sub),
                         env={"SYLENARA_REF": ref} if ref else None)
        if k == "user":
            return self.run(a)
        if k == "root":
            return self.run([*self.sudo, *a])
        if k == "write-root":
            path, content = a
            return self.run([*self.sudo, "tee", path], input_text=content)
        raise ValueError(k)


def execute(items: list[Item], r: Runner) -> list[tuple[Item, str, int]]:
    """[(item, "done" | "failed" | "skipped", seconds)]. A required item that fails stops the rest."""
    results: list[tuple[Item, str, int]] = []
    todo = [i for i in items if i.on and i.todo and not i.hidden]
    for it in items:
        if not it.on or not it.todo:
            results.append((it, "skipped", 0))
            continue
        if it.hidden:
            # Under the hood: only the log tells
            r._to_log(f"==> {it.title}")
            results.append((it, "done" if all(r.step(s) for s in it.steps) else "failed", 0))
            continue
        n = len([x for x in results if x[1] != "skipped" and not x[0].hidden]) + 1
        title = f"[{n}/{len(todo)}] {tr(it.title)}"
        r.recent.clear()
        r._to_log(f"==> {it.title}")
        started = time.time()
        if r.dry or r.verbose:
            print(f"\n  {ui.rgb(ui.LAVENDER, '◆', True)} {ui.style(title, bold=True)}")
            ok = all(r.step(s) for s in it.steps)
        else:
            with ui.Spinner(title) as sp:
                r.spinner = sp
                ok = all(r.step(s) for s in it.steps)
                r.spinner = None
        secs = int(time.time() - started)
        results.append((it, "done" if ok else "failed", secs))
        if not (r.dry or r.verbose):
            took = ui.style(f"{secs}s", dim=True)
            print(("  " + ui.ok(f"{tr(it.title)}  {took}")) if ok else ("  " + ui.bad(f"{tr(it.title)}  {took}")), flush=True)
        if not ok:
            if not (r.dry or r.verbose) and r.recent:
                print("\n  " + ui.style(tr("Last lines of the output:"), dim=True))
                print(ui.tail(r.recent))
            if out_of_memory(r.recent):
                hint = tr("The computer ran out of memory while compiling. Give it more RAM, or run the installer again with fewer builds at once: %s")
                print("\n  " + hint % "MAKEFLAGS=-j1 CMAKE_BUILD_PARALLEL_LEVEL=1 ./install.sh")
            if it.required:
                print("\n  " + ui.bad(tr("It did not finish: %s") % tr(it.title)))
                break
    return results


# ── The conversation ─────────────────────────────────────────────────────────────────────────────

GROUPS = ["Required", "Recommended", "Setup", "Login screen"]


def version() -> str:
    code, out = sh(["git", "-C", str(ROOT), "describe", "--tags", "--match", "v0.*"])
    return out.split("-")[0] if code == 0 and out else ""


def describe(it: Item, f: Facts) -> str:
    if not it.todo:
        return tr("Already done")
    why = tr(it.why)
    if it.why_args:
        return why % it.why_args
    return why % (f.display_manager or "") if "%s" in why else why


def lock_text(it: Item) -> str:
    if not it.todo:
        return ""
    return tr("It will ask for your administrator password once.") if it.root else tr("No password needed.")


def grouped(items: list[Item]) -> list[tuple[str, list[Item]]]:
    return [(tr(g), [i for i in items if i.group == g]) for g in GROUPS if any(i.group == g for i in items)]


def show_plain(items: list[Item], f: Facts) -> None:
    for g in GROUPS:
        rows = [(i, it) for i, it in enumerate(items, 1) if it.group == g]
        if not rows:
            continue
        ui.rule(tr(g))
        for i, it in rows:
            mark = ui.rgb(ui.GREEN, "✔") if not it.todo else (ui.rgb(ui.LAVENDER, "◉") if it.on else ui.style("○", dim=True))
            head = f"    {mark} {i:>2}. "
            print(ui.wrap(f"{tr(it.title)}  {ui.style('— ' + describe(it, f), dim=True)}", 11, head))
    print()


def conversation(items: list[Item], f: Facts, yes: bool) -> bool:
    todo = lambda: [i for i in items if i.todo and i.on]  # noqa: E731
    ui.banner(tr("A Material You shell for Hyprland"), version())
    if not any(i.todo for i in items):
        show_plain(items, f)
        print("  " + tr("Nothing to do: everything is already in place."))
        return False
    print(ui.wrap(tr("This is what Sylenara needs on this computer. Nothing is changed until you press Enter."), 2, "  "))
    if yes or not sys.stdin.isatty():
        show_plain(items, f)
        return True
    if ui.can_interact():
        groups = grouped(items)
        status = lambda flat: tr("%d of %d selected") % (len([i for i in flat if i.todo and i.on]), len([i for i in flat if i.todo]))  # noqa: E731
        return ui.checklist(groups, lambda it: describe(it, f), lock_text, tr("↑↓ move   space switch on or off   enter install   q quit"), status,
                            label=lambda it: tr(it.title), required_text=tr("required"))
    # A terminal without cursor control: switch items by number
    while True:
        show_plain(items, f)
        print("  " + tr("Nothing has been changed yet."))
        answer = input("  " + tr("Type the number of an item to switch it on or off, Enter to continue, q to quit") + ": ").strip().lower()
        if answer in ("q", "quit", "n", "no"):
            return False
        if answer == "":
            return True
        for token in answer.replace(",", " ").split():
            if token.isdigit() and 1 <= int(token) <= len(items):
                it = items[int(token) - 1]
                if it.todo and not it.required:
                    it.on = not it.on


def parse(argv: list[str]) -> dict:
    opts = {"demo": False, "yes": False, "dry": False, "list": False, "only": None, "skip": set(), "login": True, "verbose": False,
            "main": False, "update": False, "source": False}
    it = iter(argv)
    for a in it:
        if a in ("--yes", "-y"):
            opts["yes"] = True
        elif a == "--dry-run":
            opts["dry"] = True
        elif a == "--list":
            opts["list"] = True
        elif a == "--demo":
            opts["demo"] = True
            opts["dry"] = True
        elif a == "--verbose":
            opts["verbose"] = True
        elif a == "--main":
            opts["main"] = True
        elif a == "--from-source":
            opts["source"] = True
        elif a == "--update":
            opts["update"] = True
        elif a == "--no-login-screen":
            opts["login"] = False
        elif a == "--only":
            opts["only"] = set(next(it, "").split(","))
        elif a == "--skip":
            opts["skip"] |= set(next(it, "").split(","))
        elif a in ("-h", "--help"):
            print(__doc__)
            raise SystemExit(0)
        else:
            print(f"unknown option: {a}", file=sys.stderr)
            raise SystemExit(2)
    return opts


def finish(results: list[tuple[Item, str, int]], dry: bool, log: Path) -> int:
    failed = [it for it, s, _ in results if s == "failed"]
    done = [it for it, s, _ in results if s == "done"]
    ui.rule(tr("Something did not go as planned") if failed else tr("Everything is ready"))
    for it, s, secs in results:
        if s != "skipped" and (not it.hidden or s == "failed"):
            print("  " + (ui.ok if s == "done" else ui.bad)(tr(it.title)))
    print()
    if failed:
        print("  " + tr("See the log: %s") % log)
        return 1
    if dry:
        print("  " + ui.style(tr("(dry run: nothing was changed)"), dim=True))
        return 0
    print("  " + ui.rgb(ui.LAVENDER, tr("Welcome to Sylenara."), True))
    print(ui.wrap(tr("The installer will open the welcome guide the first time the shell starts."), 2, "  "))
    print()
    print(ui.wrap(tr("Want more? Extensions (dashboard widgets, your Steam library, a VPN...) are installed from Things, in its Sylenara section."), 2, "  "))
    print()
    # A fresh start, not a shell launched by hand: the login screen, the Hyprland hook and the environment
    # (Qt theme…) only apply cleanly to a new session
    print("  " + ui.style(tr("Restart the computer to start using Sylenara"), bold=True) + ":  " + ui.rgb(ui.ROSE, "sudo reboot"))
    backup = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "hypr" / "hyprland.lua.sylenara-backup"
    if backup.exists():
        print("\n  " + ui.style(f"{tr('Your Hyprland configuration was copied to')} {backup}", dim=True))
    print("  " + ui.style(f"{tr('Details of every step')}: {log}", dim=True) + "\n")
    return 0


def main(argv: list[str] | None = None) -> int:
    opts = parse(sys.argv[1:] if argv is None else argv)
    f = scan(from_main=opts["main"], from_source=opts["source"])
    if opts["demo"]:
        # What a bare Arch looks like (nothing of ours, no AUR helper, a desktop, another display manager); changes nothing
        f = Facts(arch=True, helper=None, installed={"git"}, in_aur=set(AUR_DEPS),
                  display_manager="sddm")
    if f.is_root:
        print(tr("Do not run this as root: the AUR packages cannot be built as root. Run it as your user; it asks for sudo when it needs it."), file=sys.stderr)
        return 1
    if not f.arch:
        print(tr("This installer is for Arch Linux and its derivatives."), file=sys.stderr)
        return 1
    items = build_plan(f, login_screen=opts["login"])
    if opts["update"]:
        # Updating Sylenara: new versions of its packages and whatever its setup needs now; nothing new is offered
        for it in items:
            if it.group == "Recommended":
                it.on = False
        if not any(i.todo and i.on for i in items):
            print("\n  " + tr("Sylenara is up to date.") + "\n")
            return 0
    for it in items:
        if opts["only"] is not None and it.id not in opts["only"] and not it.required:
            it.on = False
        if it.id in opts["skip"] and not it.required:
            it.on = False
    if opts["list"]:
        print(json.dumps([{"id": i.id, "group": i.group, "title": i.title, "root": i.root, "todo": i.todo, "on": i.on, "required": i.required}
                          for i in items if not i.hidden]))
        return 0
    # What is done under the hood is not shown: the conversation is about the rest
    shown = [i for i in items if not i.hidden]
    hidden_todo = [i for i in items if i.hidden and i.todo]
    if not conversation(shown, f, opts["yes"]):
        if any(i.todo and i.on for i in shown):
            if sys.stdin.isatty():
                print("\n  " + tr("Cancelled. Nothing was changed.") + "\n")
            return 0
        if not hidden_todo:
            return 0
        # Nothing else to do: just what goes under the hood
        for it in shown:
            it.on = False
    STATE.mkdir(parents=True, exist_ok=True)
    log = STATE / "install.log"
    r = Runner(opts["dry"], f.helper, log if not opts["dry"] else None, verbose=opts["verbose"])
    print()
    if any(i.root and i.on and i.todo for i in items) and not r.keep_sudo():
        print(tr("sudo does not work for this user: it is needed to install packages."), file=sys.stderr)
        return 1
    r._to_log(f"parallel build jobs: {limit_build_jobs()}")
    ui.rule(tr("Installing"))
    try:
        results = execute(items, r)
    finally:
        r.stop_sudo()
    # Only what goes under the hood was done: no welcome, no restart
    if all(it.hidden or s == "skipped" for it, s, _ in results):
        failed = any(s == "failed" for _, s, _ in results)
        print("  " + (ui.bad(tr("It did not finish: %s") % tr("Browser bar in your colours")) if failed else ui.ok(tr("Sylenara is up to date."))))
        return 1 if failed else 0
    return finish(results, opts["dry"], log)


if __name__ == "__main__":
    sys.exit(main())
