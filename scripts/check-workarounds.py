#!/usr/bin/env python3
"""Looks upstream for signs that a workaround in docs/workarounds.md can go.

Each entry below names one workaround and the upstream change that would make
it unnecessary: a fix reaching the base image, or a bug report being resolved.
Only what can be read from upstream is checked here. That a fix has arrived is
a reason to retest without the workaround, not proof that it can be deleted, so
the workflow that runs this opens an issue and removes nothing.

Workarounds whose only test is to run the image and look (the "Not reported"
table) have no entry: nothing upstream announces them.

Prints one JSON object per line for each sign found:
  {"id", "title", "where", "sign", "next"}
"""
import json
import re
import sys
import urllib.request

BASE_REPO = "linuxserver/docker-baseimage-selkies"
BASE_BRANCH = "master"   # the branch that publishes the debiantrixie tag

RETEST = "Update the base image if the pinned one is older, repeat the row's test in docs/workarounds.md with the workaround off, then remove it and its row."

WORKAROUNDS = [
    {"id": "intel-compression",
     "title": "Render compression off for the streaming server on Intel",
     "where": "15-intel-compression.sh, gpu-buffer-check.py, start.sh",
     "check": ("base_package", "mesa-libgallium", "25.2.4"),
     "next": "On an Intel Xe2 GPU the start log should no longer have the \"Intel GPU:\" line. " + RETEST},
    {"id": "wine-taskbar-foreground",
     "title": "Foreground handed from Wine's taskbar to the program window",
     "where": "tools/bnet-session.c",
     "check": ("winehq_resolved", 60941),
     "next": "Find the Wine release with the fix and the GE-Proton that carries it, then retest World of Warcraft's login without the helper's foreground step."},
]


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "check-workarounds"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read().decode("utf-8", "replace")


def raw(repo, branch, path):
    return fetch(f"https://raw.githubusercontent.com/{repo}/{branch}/{path}")


def version_key(text):
    """The upstream part of a Debian version, as numbers: 25.0.7-2+deb13u1 -> (25, 0, 7)."""
    text = text.split(":", 1)[-1]
    m = re.match(r"\d+(?:\.\d+)*", text)
    return tuple(int(p) for p in m.group(0).split(".")) if m else None


def base_package(name, wanted):
    for line in raw(BASE_REPO, BASE_BRANCH, "package_versions.txt").splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[0] == name:
            have = version_key(parts[1])
            if have is None:
                raise ValueError(f"cannot read the version of {name}: {parts[1]}")
            if have >= version_key(wanted):
                return f"The base image ({BASE_REPO}, {BASE_BRANCH}) has {name} {parts[1]}, and the fix is in {wanted}."
            return None
    raise ValueError(f"{name} is not in the base image's package list")


def winehq_resolved(number):
    bug = json.loads(fetch(f"https://bugs.winehq.org/rest/bug/{number}?include_fields=status,resolution"))["bugs"][0]
    if bug["status"] in ("RESOLVED", "CLOSED"):
        return f"WineHQ bug {number} is {bug['status']} {bug['resolution']}."
    return None


CHECKS = {"base_package": base_package, "winehq_resolved": winehq_resolved}


def main():
    failed = False
    for item in WORKAROUNDS:
        kind, *args = item["check"]
        try:
            sign = CHECKS[kind](*args)
        except Exception as e:
            # A check that cannot run is a broken check, not "nothing to do".
            print(f"{item['id']}: could not check ({e})", file=sys.stderr)
            failed = True
            continue
        if sign:
            print(json.dumps({"id": item["id"], "title": item["title"], "where": item["where"],
                              "sign": sign, "next": item["next"]}))
        else:
            print(f"{item['id']}: still needed", file=sys.stderr)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
