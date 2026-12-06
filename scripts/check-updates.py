#!/usr/bin/env python3
"""Finds newer releases of the tools the Dockerfile pins by version.

A release is only taken once it has been out for MIN_AGE_DAYS (7 by default),
so a release that gets pulled or patched in its first days never lands here.
The wait is skipped when the project has published a security advisory that
the pinned version does not have the fix for.

Prints one JSON object per line for each update found:
  {"name", "arg", "current", "new", "security", "url", "notes"}
With --apply NAME it also rewrites that ARG in the Dockerfile.

Uses the GitHub API through GH_TOKEN or GITHUB_TOKEN when set.
"""
import datetime
import json
import os
import re
import sys
import urllib.request

MIN_AGE_DAYS = int(os.environ.get("MIN_AGE_DAYS", "7"))
DOCKERFILE = os.environ.get("DOCKERFILE", "Dockerfile")

PINS = [
    {"name": "ge-proton", "arg": "GE_PROTON_VERSION", "repo": "GloriousEggroll/proton-ge-custom",
     "tag": r"^GE-Proton(\d+)-(\d+)$"},
    {"name": "oauth2-proxy", "arg": "OAUTH2_PROXY_VERSION", "repo": "oauth2-proxy/oauth2-proxy",
     "tag": r"^v(\d+)\.(\d+)\.(\d+)$"},
]


def api(path):
    req = urllib.request.Request("https://api.github.com/" + path, headers={"Accept": "application/vnd.github+json"})
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def key(pattern, tag):
    m = re.match(pattern, tag)
    return tuple(int(g) for g in m.groups()) if m else None


def when(stamp):
    return datetime.datetime.fromisoformat(stamp.replace("Z", "+00:00"))


def security_fix_pending(pin, current):
    """True when a published advisory names a fixed version newer than ours."""
    try:
        advisories = api(f"repos/{pin['repo']}/security-advisories?per_page=100")
    except Exception:
        return False
    for adv in advisories:
        for vuln in adv.get("vulnerabilities") or []:
            for found in re.findall(r"v?\d+\.\d+\.\d+", vuln.get("patched_versions") or ""):
                fixed = key(pin["tag"], found if found.startswith("v") else "v" + found)
                # ">= X" and "> X" are both treated as "X or later carries the fix".
                if fixed and fixed >= current:
                    op = (vuln.get("patched_versions") or "").strip()
                    if fixed > current or op.startswith(">") and not op.startswith(">="):
                        return True
    return False


def check(pin, text):
    m = re.search(rf"^ARG {pin['arg']}=(\S+)$", text, re.M)
    if not m:
        raise SystemExit(f"{pin['arg']} not found in {DOCKERFILE}")
    current_tag = m.group(1)
    current = key(pin["tag"], current_tag)
    if current is None:
        raise SystemExit(f"{pin['arg']}={current_tag} is not in the expected form")
    releases = [r for r in api(f"repos/{pin['repo']}/releases?per_page=30")
                if not r["draft"] and not r["prerelease"] and key(pin["tag"], r["tag_name"])]
    newer = sorted((r for r in releases if key(pin["tag"], r["tag_name"]) > current),
                   key=lambda r: key(pin["tag"], r["tag_name"]), reverse=True)
    if not newer:
        return None
    now = datetime.datetime.now(datetime.timezone.utc)
    security = security_fix_pending(pin, current)
    for rel in newer:
        age = (now - when(rel["published_at"])).days
        if security or age >= MIN_AGE_DAYS:
            return {"name": pin["name"], "arg": pin["arg"], "current": current_tag, "new": rel["tag_name"],
                    "security": security, "url": rel["html_url"], "age_days": age,
                    "notes": (rel.get("body") or "").strip()[:1500]}
    return None


def main():
    text = open(DOCKERFILE).read()
    apply = sys.argv[2] if len(sys.argv) > 2 and sys.argv[1] == "--apply" else None
    for pin in PINS:
        found = check(pin, text)
        if not found:
            continue
        print(json.dumps(found))
        if apply == pin["name"]:
            text = re.sub(rf"^ARG {pin['arg']}=\S+$", f"ARG {pin['arg']}={found['new']}", text, flags=re.M)
            open(DOCKERFILE, "w").write(text)


if __name__ == "__main__":
    main()
