#!/usr/bin/env python3
"""Gives WowUp a window size that suits the desktop.

usage: wowup-window.py <preferences.json> <desktop width>x<desktop height>

WowUp opens at its smallest size (940x700) in the top left corner the first
time: with no size stored it falls back to its minimum, not to its default.
Its window has no Windows frame, and under Wine the edges of such a window
cannot be dragged, so it would stay that small for good.

WowUp restores the size stored under "main-window-state" in its preferences,
so this stores one: five sixths of the desktop, centred above the taskbar.
A stored size is replaced only when it is missing, still the minimum, or does
not fit the desktop (the stream size was changed). Everything else in the file
is left as it is.
"""
import json
import os
import sys

MIN_W, MIN_H = 940, 700   # WowUp's own minimum window size
TASKBAR = 40              # room kept free for the Wine taskbar
KEY = "main-window-state"


def main():
    path = sys.argv[1]
    desk_w, desk_h = (int(n) for n in sys.argv[2].lower().split("x"))

    prefs = {}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            prefs = json.load(f)
        if not isinstance(prefs, dict):
            raise ValueError("preferences are not a JSON object")

    old = prefs.get(KEY)
    if isinstance(old, dict):
        try:
            x, y, w, h = (int(old[k]) for k in ("x", "y", "width", "height"))
            fits = x >= 0 and y >= 0 and x + w <= desk_w and y + h <= desk_h
            if fits and (w, h) != (MIN_W, MIN_H):
                return
        except (KeyError, TypeError, ValueError):
            pass

    w = max(MIN_W, desk_w * 5 // 6)
    h = max(MIN_H, desk_h * 5 // 6)
    prefs[KEY] = {
        "x": max(0, (desk_w - w) // 2),
        "y": max(0, (desk_h - TASKBAR - h) // 2),
        "width": w,
        "height": h,
    }

    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".new"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(prefs, f, indent="\t")
    os.replace(tmp, path)
    print(f"WowUp window: {w}x{h}")


if __name__ == "__main__":
    main()
