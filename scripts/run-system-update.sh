#!/usr/bin/env bash
# Noninteractive system update for the bar/Nexus installers.
# The sudo password arrives via stdin (first line) and is kept ONLY in the
# askpass helper process' memory (unix socket in $XDG_RUNTIME_DIR). Nothing
# with the password is written to disk — a previous temp file lived for the
# whole installation. yay/pacman use `-A` so each sudo call hits askpass
# (the sudo timestamp is per-TTY and does not survive a Quickshell Process).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
HELPER="${SCRIPT_DIR}/sudo-askpass-helper.py"
ASKPASS="${SCRIPT_DIR}/sudo-askpass-socket.py"
SOCK="${XDG_RUNTIME_DIR:-/tmp}/sylenara-sudo-$$.sock"
helper_pid=""

IFS= read -r PASSWORD || true
if [[ -z "${PASSWORD}" ]]; then
    echo "Password required" >&2
    exit 2
fi

cleanup() {
    if [[ -n "${helper_pid}" ]]; then
        kill "${helper_pid}" 2>/dev/null || true
        wait "${helper_pid}" 2>/dev/null || true
        helper_pid=""
    fi
    rm -f "${SOCK}"
}
trap cleanup EXIT

printf '%s\n' "$PASSWORD" | python3 "$HELPER" "$SOCK" &
helper_pid=$!
PASSWORD=""

for _ in $(seq 1 50); do
    if [[ -S "$SOCK" ]]; then
        break
    fi
    if ! kill -0 "${helper_pid}" 2>/dev/null; then
        echo "Failed to start sudo askpass helper" >&2
        exit 2
    fi
    sleep 0.05
done
if [[ ! -S "$SOCK" ]]; then
    echo "Failed to start sudo askpass helper" >&2
    exit 2
fi

export SUDO_ASKPASS="$ASKPASS"
export SYLENARA_SUDO_ASKPASS_SOCK="$SOCK"

do_aur=0
do_arch=0
do_flatpak=0
do_sylenara=0
extensions=()
packages=()
aur_packages=()
wrapper="yay"
aur_flags=()
flatpak_flags=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --aur)
            do_aur=1
            wrapper="${2:-yay}"
            shift 2
            ;;
        --arch)
            do_arch=1
            shift
            ;;
        --flatpak)
            do_flatpak=1
            shift
            ;;
        --aur-flag)
            aur_flags+=("$2")
            shift 2
            ;;
        --flatpak-flag)
            flatpak_flags+=("$2")
            shift 2
            ;;
        --sylenara)
            do_sylenara=1
            shift
            ;;
        --extension)
            extensions+=("$2")
            shift 2
            ;;
        --package)
            packages+=("$2")
            shift 2
            ;;
        --aur-package)
            wrapper="${2:-yay}"
            aur_packages+=("$3")
            shift 3
            ;;
        *)
            shift
            ;;
    esac
done

# A source whose tool is not installed is skipped, not fatal (a fresh system has no Flatpak, maybe no AUR
# helper): with set -e it stopped everything after it, Sylenara's own update included.
if [[ "$do_aur" -eq 1 ]] && ! command -v "$wrapper" >/dev/null; then
    echo "→ ${wrapper} is not installed: updating the official packages with pacman instead"
    do_aur=0
    do_arch=1
fi
if [[ "$do_flatpak" -eq 1 ]] && ! command -v flatpak >/dev/null; then
    echo "→ Flatpak is not installed: skipped"
    do_flatpak=0
fi

if [[ "$do_aur" -eq 1 ]]; then
    echo "→ ${wrapper} -Syu --noconfirm --sudoflags=-A ${aur_flags[*]-}"
    "$wrapper" -Syu --noconfirm --sudoflags=-A ${aur_flags[@]+"${aur_flags[@]}"}
fi

if [[ "$do_arch" -eq 1 ]]; then
    echo "→ sudo -A pacman -Syu --noconfirm"
    sudo -A pacman -Syu --noconfirm
fi

if [[ "$do_flatpak" -eq 1 ]]; then
    echo "→ flatpak update -y ${flatpak_flags[*]-}"
    flatpak update -y ${flatpak_flags[@]+"${flatpak_flags[@]}"}
fi

# Single packages (Settings → Updates, a row's Update). With -y: checkupdates reads a fresh copy of the databases,
# and without refreshing them pacman would reinstall the version it already has. Updating one package alone is a
# partial upgrade; that is why it stays off until the user allows it (utilities.updates.allowSingleModification).
if [[ ${#packages[@]} -gt 0 ]]; then
    echo "→ sudo -A pacman -Sy --needed --noconfirm ${packages[*]}"
    sudo -A pacman -Sy --needed --noconfirm "${packages[@]}"
fi

if [[ ${#aur_packages[@]} -gt 0 ]]; then
    if ! command -v "$wrapper" >/dev/null; then
        echo "${wrapper} is not installed" >&2
        exit 1
    fi
    echo "→ ${wrapper} -S --noconfirm --sudoflags=-A ${aur_packages[*]}"
    "$wrapper" -S --noconfirm --sudoflags=-A "${aur_packages[@]}"
fi

# Sylenara's own packages (built from their release by the installer, with this same askpass), then the extensions
# installed from the hub (exactly what Things runs). After the system, so they build against what was just updated.
if [[ "$do_sylenara" -eq 1 ]]; then
    echo "→ Sylenara: installer.py --update"
    python3 "${SCRIPT_DIR}/installer.py" --update --yes </dev/null
fi

for ext in ${extensions[@]+"${extensions[@]}"}; do
    echo "→ extension ${ext}: ext.py update-hub ${ext}"
    python3 "${SCRIPT_DIR}/ext.py" update-hub "${ext}" </dev/null
done

echo "Update finished."
