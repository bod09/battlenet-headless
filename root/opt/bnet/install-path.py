#!/usr/bin/env python3
"""Makes drive D: (the /games folder) Battle.net's default place to install games.

usage: install-path.py <Battle.net.config>

Battle.net offers C:\\Program Files (x86) for every new game. Here that is
inside the Wine prefix, deep in the /config folder, while the /games folder
that was mounted for games stays empty.

Only Battle.net's own default is replaced. A location chosen in Battle.net's
settings is kept, and so is every game that is already installed.
"""
import json
import os
import sys

STOCK = "c:/program files (x86)"   # Battle.net's own default
WANTED = "D:/"


def main():
    path = sys.argv[1]
    with open(path, encoding="utf-8") as f:
        config = json.load(f)

    install = config.setdefault("Client", {}).setdefault("Install", {})
    current = install.get("DefaultInstallPath")
    if current is not None and current.replace("\\", "/").rstrip("/").lower() != STOCK:
        return

    install["DefaultInstallPath"] = WANTED
    tmp = path + ".new"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(config, f, indent=4)
    os.replace(tmp, path)
    print(f"Battle.net default install location: {WANTED}")


if __name__ == "__main__":
    main()
