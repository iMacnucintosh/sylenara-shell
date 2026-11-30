#!/usr/bin/env python3
"""The colours an activity's look would give, without applying anything.

For the previews of Settings → Activities: the colours of an activity that is not the current one do not exist
until you switch to it (apply-activity-style.py makes them). This works them out the same way, from its
wallpaper and scheme, and writes nothing but the CLI's own caches (wallpaper thumbnail, dynamic scheme).

argv[1] (or stdin): a JSON list of {"id", "wallpaper", "name", "flavour", "mode", "variant"} (empty fields keep the
current scheme's). stdout: {"<id>": {"mode": "dark" | "light", "colours": {"primary": "rrggbb", …}}}; an
activity whose colours cannot be worked out is left out (the reason goes to stderr).
"""

from __future__ import annotations

import json
import sys
from pathlib import Path


def _colours_for(look: dict) -> dict:
    from sylenara.utils.paths import compute_hash, wallpapers_cache_dir
    from sylenara.utils.scheme import (
        get_scheme,
        get_scheme_flavours,
        get_scheme_modes,
        get_scheme_names,
        read_colours_from_file,
        scheme_variants,
    )
    from sylenara.utils.wallpaper import extract_first_frame, get_thumb, is_animated, is_valid_wallpaper

    scheme = get_scheme()  # a copy in memory: nothing is saved
    name = look.get("name") or ""
    flavour = look.get("flavour") or ""
    mode = look.get("mode") or ""
    variant = look.get("variant") or ""

    # The same choices as _apply_scheme in apply-activity-style.py
    if name and name != scheme._name:
        if name not in get_scheme_names():
            raise ValueError(f"invalid scheme name: {name}")
        scheme._name = name
        scheme._check_flavour()
        scheme._check_mode()
    if flavour and flavour != scheme._flavour and flavour in get_scheme_flavours(scheme._name):
        scheme._flavour = flavour
        scheme._check_mode()
    if mode and mode != scheme._mode:
        if mode not in get_scheme_modes(scheme._name, scheme._flavour):
            sibling = next((f for f in get_scheme_flavours(scheme._name)
                            if mode in get_scheme_modes(scheme._name, f)), None)
            if sibling is None:
                raise ValueError(f"invalid scheme mode: {mode}")
            scheme._flavour = sibling
        scheme._mode = mode
    if variant and variant in scheme_variants:
        scheme._variant = variant

    if scheme._name == "dynamic":
        from sylenara.utils.material import get_colours_for_image

        wall = Path(look.get("wallpaper") or "")
        if not wall.is_file() or not is_valid_wallpaper(wall):
            raise ValueError(f"no wallpaper for a dynamic scheme: {wall}")
        wall = wall.resolve()
        frame = extract_first_frame(wall) if is_animated(wall) else wall
        thumb = get_thumb(frame, wallpapers_cache_dir / compute_hash(frame))
        colours = get_colours_for_image(thumb, scheme)
    else:
        colours = read_colours_from_file(scheme.get_colours_path())

    return {"mode": scheme._mode, "colours": colours}


def main() -> int:
    try:
        looks = json.loads(sys.argv[1]) if len(sys.argv) > 1 else json.load(sys.stdin)
    except json.JSONDecodeError as e:
        print(f"bad input: {e}", file=sys.stderr)
        return 2

    out = {}
    for look in looks if isinstance(looks, list) else []:
        key = str(look.get("id") or "")
        try:
            out[key] = _colours_for(look)
        except Exception as e:  # one activity's look must not hide the others
            print(f"{key}: {e}", file=sys.stderr)
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
