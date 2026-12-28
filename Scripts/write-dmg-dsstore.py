#!/usr/bin/env python3
"""Deterministically writes a macOS Finder .DS_Store for Niche's DMG volume.

Requires `ds_store` and `mac_alias` (run via `uv run --with ds-store --with mac-alias`).
Zero Finder AppleScript automation permissions required — works reliably on every macOS version.
"""

import os
import sys
from ds_store import DSStore
from mac_alias import Alias


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: write-dmg-dsstore.py <mount_point> <bg_rel_path> [app_name]", file=sys.stderr)
        return 1

    mount_point = sys.argv[1]
    bg_rel_path = sys.argv[2]
    app_name = sys.argv[3] if len(sys.argv) >= 4 else "Niche.app"

    bg_abs = os.path.join(mount_point, bg_rel_path)
    if not os.path.isfile(bg_abs):
        print(f"Background file not found: {bg_abs}", file=sys.stderr)
        return 1

    ds_path = os.path.join(mount_point, ".DS_Store")
    if os.path.exists(ds_path):
        os.remove(ds_path)

    # Finder content area: 660 x 400 (window frame adds ~28pt titlebar height -> 428)
    win_x, win_y = 340, 220
    win_w, win_h = 660, 428

    bg_alias_bytes = Alias.for_file(bg_abs).to_bytes()

    with DSStore.open(ds_path, "w+") as d:
        # Force icon view mode
        d["."]["vstl"] = ("type", b"icnv")

        # Hide toolbar, sidebar, statusbar, pathbar, tabbar and lock clean 660x400 window frame
        d["."]["bwsp"] = {
            "ContainerShowSidebar": False,
            "ShowPathbar": False,
            "ShowSidebar": False,
            "ShowStatusBar": False,
            "ShowTabView": False,
            "ShowToolbar": False,
            "WindowBounds": f"{{{{{win_x}, {win_y}}}, {{{win_w}, {win_h}}}}}",
        }

        # Embed Retina TIFF background image + clean 96pt icon size
        d["."]["icvp"] = {
            "arrangeBy": "none",
            "backgroundColorBlue": 1.0,
            "backgroundColorGreen": 1.0,
            "backgroundColorRed": 1.0,
            "backgroundImageAlias": bg_alias_bytes,
            "backgroundType": 2,
            "gridOffsetX": 0.0,
            "gridOffsetY": 0.0,
            "gridSpacing": 100.0,
            "iconSize": 96.0,
            "labelOnBottom": True,
            "showIconPreview": True,
            "showItemInfo": False,
            "textSize": 12.0,
            "viewOptionsVersion": 1,
        }

        # Exact symmetrical icon coordinates flanking the centered "DRAG ->" pill (y_top = 210)
        d[app_name]["Iloc"] = (188, 210)
        d["Applications"]["Iloc"] = (472, 210)

        # Keep hidden background directory tucked far out of view if user toggles hidden files
        d[".background"]["Iloc"] = (188, 560)

    print(f"Wrote deterministic DMG .DS_Store -> {ds_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
