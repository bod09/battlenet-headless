#!/usr/bin/env python3
"""Sends notifications about the session through Apprise (NOTIFY_URLS).

Runs as root, as the svc-notify service. The addresses hold access tokens, so
they live in a file only root can read (see 30-notify.sh) and never reach the
session: Wine, the games and their addons cannot see them.

What it reports, each a name that NOTIFY_EVENTS can list:

  signin   Battle.net is running and waiting for someone to sign in.
  update   Battle.net finished updating a game or itself, or an update has
           been waiting without starting.
  game     A game was closed, whether by the player or by a crash.

Whether the container itself is up and healthy is not reported from in here:
Docker's health status says that, and something outside has to watch it,
because a stopped container cannot send anything.

Where it learns these from:

  - Battle.net's own log, which it only reads. Every line used here is about
    "a product", so it holds for any game Battle.net installs.
  - Small files that start.sh drops into a folder (the game was closed).

"notify.py --test" sends one message to every address and says whether it
went out.
"""
import glob
import json
import os
import re
import subprocess
import sys
import time

RUN = "/run/bnet-notify"
URLS_FILE = f"{RUN}/urls"
EVENTS_FILE = f"{RUN}/events.conf"
SPOOL = f"{RUN}/events"
EVENTS = ("signin", "update", "game")

DATA = os.environ.get("BNET_DATA") or "/config/bnet"
LOG_GLOB = f"{DATA}/pfx/drive_c/users/steamuser/AppData/Local/Battle.net/Logs/battle.net-*.log"

# Battle.net shows its sign-in page for a moment at every start, also when a
# saved login then signs in by itself. Only a page still there after this long
# is someone having to sign in.
SIGNIN_WAIT = 120
# Battle.net starts a pending update by itself within seconds. One still
# pending after this long is waiting for something: a click, or a running game.
UPDATE_WAIT = 180
RE_LOGGED_IN = re.compile(r"\[BNLogin\] \{\w*\} Logged into Battle\.net successfully")
RE_LOGIN_FAILED = re.compile(r"\[BNLogin\] \{\w*\} Login failed\. error=(\w+)")
RE_UPDATE_PENDING = re.compile(r"InstallState \(([^)]+)\): currentOperation=Update currentOperationStatus=New\b")
RE_UPDATE_STARTED = re.compile(r"\[InstallManager\] \{\w*\} Update started: (\S+)")
RE_UPDATE_DONE = re.compile(r"\[InstallManager\] \{\w*\} Update completed: (\S+)")
RE_INSTALL_PATH = re.compile(r"InstallState \(([^)]+)\):.* installPath=(.+?) sharedContainerSubpath=")


def say(text):
    print(f"**** notify: {text} ****", flush=True)


def read_lines(path):
    try:
        with open(path, encoding="utf-8") as f:
            return [line.strip() for line in f if line.strip()]
    except OSError:
        return []


class Sender:
    """The Apprise addresses, and the events that are switched on."""

    def __init__(self):
        import apprise

        self.apprise = apprise.Apprise()
        self.count = 0
        for url in read_lines(URLS_FILE):
            if self.apprise.add(url):
                self.count += 1
            else:
                # Never the address itself: it holds a token.
                say(f"ERROR: an address in NOTIFY_URLS was not understood (it starts with '{url.split(':', 1)[0][:20]}')")
        self.events = set(read_lines(EVENTS_FILE)) or set(EVENTS)

    def send(self, event, title, body):
        """event None is the test message, which is always sent."""
        if event is not None and event not in self.events:
            return True
        import apprise

        # Apprise's own warnings say why a message did not go out. It masks
        # the tokens in what it logs.
        with apprise.LogCapture(level=apprise.logging.WARNING) as captured:
            ok = bool(self.apprise.notify(title=title, body=body))
            why = [line.split(" - ", 2)[-1] for line in captured.getvalue().splitlines() if line.strip()]
        if ok:
            say(f"sent: {title}")
        else:
            say(f"ERROR: could not send: {title}" + (f" ({why[-1][:200]})" if why else ""))
        return ok


def battle_net_running():
    """Battle.net's main program, not the helper processes it starts."""
    try:
        out = subprocess.run(["ps", "-eo", "args="], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.SubprocessError):
        return False
    return any(
        re.match(r"^[A-Za-z]:.*Battle\.net\.exe", line) and "--type=" not in line
        for line in out.splitlines()
    )


class BattleNetLog:
    """Follows Battle.net's newest log file and turns its lines into events."""

    def __init__(self, sender):
        self.sender = sender
        self.path = None
        self.file = None
        self.partial = ""
        self.names = {"battle.net": "Battle.net"}
        self.logged_in = False
        self.opened_at = 0.0
        self.login_error = None
        self.signin_notified = False
        self.pending = {}   # product -> when its update was first seen pending
        self.waiting_notified = set()

    def name(self, uid):
        return self.names.get(uid, uid)

    def poll(self):
        newest = max(glob.glob(LOG_GLOB), default=None)
        if newest and newest != self.path:
            first = self.path is None
            self.open(newest)
            # The file that is already there when this service starts is read
            # for what it says about now (signed in or not, which names), and
            # nothing in it is reported: it happened before.
            self.read(live=not first)
        elif self.file:
            self.read(live=True)
        self.check_signin()
        self.check_waiting()

    def open(self, path):
        if self.file:
            self.file.close()
        self.path = path
        self.partial = ""
        self.logged_in = False
        self.login_error = None
        self.opened_at = time.monotonic()
        self.pending.clear()
        try:
            self.file = open(path, encoding="utf-8", errors="replace")
        except OSError:
            self.file = None
            self.path = None

    def read(self, live):
        if not self.file:
            return
        try:
            chunk = self.file.read()
        except OSError:
            return
        if not chunk:
            return
        lines = (self.partial + chunk).split("\n")
        self.partial = lines.pop()
        for line in lines:
            self.line(line, live)

    def line(self, line, live):
        m = RE_INSTALL_PATH.search(line)
        if m and m.group(1) != "battle.net":
            folder = m.group(2).replace("\\", "/").rstrip("/").rsplit("/", 1)[-1]
            if folder:
                self.names[m.group(1)] = folder
        if RE_LOGGED_IN.search(line):
            self.logged_in = True
            self.login_error = None
            self.signin_notified = False
            return
        m = RE_LOGIN_FAILED.search(line)
        if m:
            self.logged_in = False
            self.login_error = m.group(1)
            return
        m = RE_UPDATE_PENDING.search(line)
        if m:
            self.pending.setdefault(m.group(1), time.monotonic())
            return
        m = RE_UPDATE_STARTED.search(line)
        if m:
            self.pending.pop(m.group(1), None)
            return
        m = RE_UPDATE_DONE.search(line)
        if m:
            uid = m.group(1)
            self.pending.pop(uid, None)
            self.waiting_notified.discard(uid)
            if live:
                body = "Battle.net updated itself." if uid == "battle.net" else f"Battle.net finished updating {self.name(uid)}."
                self.sender.send("update", f"{self.name(uid)} was updated", body)

    def check_signin(self):
        if self.logged_in or self.signin_notified or not self.path:
            return
        if time.monotonic() - self.opened_at < SIGNIN_WAIT or not battle_net_running():
            return
        body = "Battle.net is open and waiting for you to sign in."
        if self.login_error:
            body += f" The saved login was refused ({self.login_error})."
        self.signin_notified = True
        self.sender.send("signin", "Battle.net needs signing in", body)

    def check_waiting(self):
        now = time.monotonic()
        for uid, since in list(self.pending.items()):
            if now - since < UPDATE_WAIT or uid in self.waiting_notified:
                continue
            self.waiting_notified.add(uid)
            self.sender.send("update", f"An update for {self.name(uid)} is waiting",
                             f"Battle.net has an update for {self.name(uid)} that has not started.")


def drain_spool(sender):
    """Events written by the session (start.sh), one small JSON file each."""
    try:
        names = sorted(os.listdir(SPOOL))
    except OSError:
        return
    for name in names:
        path = os.path.join(SPOOL, name)
        try:
            # The folder is writable by the session, so nothing in it is
            # trusted: a plain small file, a known event, short text.
            st = os.lstat(path)
            if not os.path.isfile(path) or os.path.islink(path) or st.st_size > 4096:
                raise ValueError
            with open(path, encoding="utf-8") as f:
                item = json.load(f)
            event, title, body = item["event"], str(item["title"])[:120], str(item["body"])[:500]
            if event not in EVENTS:
                raise ValueError
        except (OSError, ValueError, KeyError, TypeError):
            event = None
        try:
            os.unlink(path)
        except OSError:
            continue
        if event:
            sender.send(event, title, body)


def main():
    test = "--test" in sys.argv[1:]
    if not read_lines(URLS_FILE):
        say("no addresses, nothing to do")
        return 1 if test else 0
    sender = Sender()
    if not sender.count:
        say("ERROR: no usable address in NOTIFY_URLS, notifications are off")
        if test:
            return 1
        # Said once. Leaving would have the service started again, and the
        # same line written, for as long as the container runs.
        while True:
            time.sleep(3600)

    if test:
        ok = sender.send(None, "Test notification", "Notifications from the Battle.net container are set up.")
        return 0 if ok else 1

    say(f"on, {sender.count} address(es), for: {', '.join(e for e in EVENTS if e in sender.events)}")

    log = BattleNetLog(sender)
    while True:
        drain_spool(sender)
        log.poll()
        time.sleep(2)


if __name__ == "__main__":
    sys.exit(main())
