#!/bin/bash
# Starts Battle.net under GE-Proton inside the Selkies desktop session, and keeps
# it running. Everything that must survive a rebuild lives under /config/bnet.
#
# First start: creates the Wine prefix, downloads the Battle.net installer from
# Blizzard and runs it on screen. Later starts go straight to the launcher.
#
# Several fixes here come from games-on-whales/gow PR #352: the open-files limit,
# removing the stale Agent.dat, the Battle.net.config defaults and the rule for
# deciding when a session is over.
set -u

PROTON_DIR=/opt/proton/current
DATA="${BNET_DATA:-/config/bnet}"
PFX="$DATA/pfx"
BNET_DIR="$PFX/drive_c/Program Files (x86)/Battle.net"
INSTALLER="$DATA/cache/Battle.net-Setup.exe"
INSTALLER_URL="https://www.battle.net/download/getInstallerForGame?os=win&locale=enUS&version=LIVE&id=bnetdesk"

mkdir -p "$DATA/logs" "$DATA/cache"
exec > >(tee -a "$DATA/logs/start.log") 2>&1

log() { echo "$(date '+%F %T') [bnet] $*"; }

export STEAM_COMPAT_DATA_PATH="$DATA"
export STEAM_COMPAT_CLIENT_INSTALL_PATH=/opt/proton/steam
export SteamAppId=0 SteamGameId=0 GAMEID=0
export WINEPREFIX="$PFX"
export WINEDLLOVERRIDES="locationapi=d"
export STAGING_SHARED_MEMORY=1
# Xalia is Proton's helper for driving launchers with a gamepad. It covers the
# screen with an overlay window that shows up as a white sheet here.
export PROTON_USE_XALIA=0

# 15-intel-compression.sh switches Mesa's render compression off for the
# streaming server on some Intel GPUs. Battle.net and the games do not need
# that and are faster without it, so it ends here.
if [ -n "${BNET_NOCCS_ADDED:-}" ]; then
    INTEL_DEBUG=$(printf '%s' "${INTEL_DEBUG:-}" | tr ',' '\n' | grep -vx noccs | paste -sd, -)
    [ -n "$INTEL_DEBUG" ] && export INTEL_DEBUG || unset INTEL_DEBUG
    unset BNET_NOCCS_ADDED
fi

# Containers often start with a soft open-files limit of 1024. Wine's esync and
# Battle.net need far more, so raise the soft limit to the hard limit.
ulimit -n "$(ulimit -Hn)" 2>/dev/null || true

# Optional overrides, for example: export PROTON_LOG=1
# shellcheck disable=SC1091
[ -f "$DATA/bnet.env" ] && . "$DATA/bnet.env"

# Leaves an event for the notification service (see notify.py). The folder is
# only there when notifications are set up. Written under a dot name first,
# which the service skips, so it never reads half a file.
notify() {
    local dir=/run/bnet-notify/events name
    [ -d "$dir" ] || return 0
    name="$(date +%s%N).$$"
    python3 -c 'import json, sys; print(json.dumps(dict(zip(("event", "title", "body"), sys.argv[1:4]))))' \
        "$1" "$2" "$3" > "$dir/.$name" 2>/dev/null && mv "$dir/.$name" "$dir/$name.json"
}

proton() { python3 "$PROTON_DIR/proton" "$@"; }
wineserver() { "$PROTON_DIR/files/bin/wineserver" "$@"; }

log "start: proton=$(readlink -f "$PROTON_DIR") data=$DATA nofile=$(ulimit -n)"

if [ ! -d "$PFX/drive_c" ]; then
    log "first start: creating the Wine prefix"
    proton run wineboot -u
    wineserver -w
fi

# Everything runs inside one Wine virtual desktop the size of the stream. Wine
# then places Battle.net's windows itself. Without it the streaming session's
# window manager stretches or misplaces the launcher's fixed-size windows, which
# shows up as white sheets and an empty login window. Games go fullscreen inside
# it at this resolution.
# The desktop is named "shell", which makes Wine draw a taskbar. Battle.net's
# tray icon then sits in the taskbar, where it can bring the launcher back,
# and not in a loose white tray window in the corner.
RES="${BNET_RESOLUTION:-${SELKIES_MANUAL_WIDTH:-1920}x${SELKIES_MANUAL_HEIGHT:-1080}}"
log "virtual desktop: $RES"
proton run reg add 'HKCU\Software\Wine\Explorer' /v Desktop /d shell /f
proton run reg add 'HKCU\Software\Wine\Explorer\Desktops' /v shell /d "$RES" /f
wineserver -w

# Battle.net defaults (from the Lutris installer, by way of PR #352). Hardware
# acceleration is on: software rendering leaves repaint artifacts in the login
# window. Written once, so changes made in the client are kept.
#
# GameLaunchWindowBehavior "2" makes Battle.net exit when a game starts, which
# frees its memory for the game. It comes back when the game is closed (see the
# loop at the end).
CFG="$PFX/drive_c/users/steamuser/AppData/Roaming/Battle.net/Battle.net.config"
if [ ! -f "$CFG" ] && [ -d "$PFX/drive_c" ]; then
    mkdir -p "$(dirname "$CFG")"
    cat > "$CFG" << 'JSON'
{
  "Client": {
    "GameLaunchWindowBehavior": "2",
    "GameSearch": { "BackgroundSearch": "true" },
    "HardwareAcceleration": "true",
    "Install": { "DownloadLimitNextPatchInBps": "0" },
    "Sound": { "Enabled": "false" },
    "Streaming": { "StreamingEnabled": "false" }
  }
}
JSON
fi

# A folder mounted at /games shows up as drive D: and is where Battle.net
# offers to install games (see install-path.py). Games then sit in a plain
# folder of their own on the host, apart from the prefix: easy to reach for
# addons, and a game copied in there by hand only needs "Locate the game".
# Without a mount, games stay on C: inside /config, so they still persist.
if mountpoint -q /games && [ -w /games ] && [ -d "$PFX/dosdevices" ]; then
    ln -sfn /games "$PFX/dosdevices/d:"
    [ -f "$CFG" ] && { python3 /opt/bnet/install-path.py "$CFG" \
        || log "could not set Battle.net's default install location"; }
elif mountpoint -q /games; then
    log "/games is not writable for user $(id -u): games will be installed on C:, inside /config"
else
    log "no folder is mounted at /games: games will be installed on C:, inside /config"
fi

# bnet-session.exe is the first program started in Wine and the last one left.
# It keeps Wine's desktop open when nothing else is running, and makes a new
# window the active one when no program has the keyboard (see
# tools/bnet-session.c). Without it, closing a game after Battle.net had exited
# closed the whole desktop, and a game started that way waited for a click.
SESSION_EXE=/opt/bnet/bnet-session.exe
session_running() { ps -eo args= 2>/dev/null | grep -qE '^[A-Za-z]:.*bnet-session\.exe'; }

start_session() {
    local waited=0
    session_running && return 0
    # Nothing of an earlier Wine session may be left behind.
    wineserver -k 2>/dev/null
    wineserver -w 2>/dev/null
    log "starting the desktop"
    proton run "$SESSION_EXE" &
    until session_running; do
        sleep 1
        waited=$((waited + 1))
        if [ "$waited" -ge 120 ]; then
            log "the desktop did not start"
            return 1
        fi
    done
}

# Windows programs running in Wine, without Windows' own and this image's
# helper. Proton's wrapper around each started program (steam.exe) is one of
# Windows' own here, and it outlives the program it started.
wine_programs() {
    ps -eo args= 2>/dev/null | grep -E '^[A-Za-z]:[\\/]' \
        | grep -viE '^[a-z]:[\\/]windows[\\/]|bnet-session\.exe' || true
}

# Returns when Battle.net should be started again: Battle.net (or its installer)
# is not running and no game or other program is left. What Battle.net and
# games leave behind (Agent, crash handlers) does not count. Also returns when
# the desktop itself is gone.
# After a game the wait is short. Otherwise it is longer, because Battle.net
# restarts itself when it updates. Battle.net gets three minutes to show up
# after it was started.
GAME_RAN=0
GAME_NAME=""
# A name for a running program: the folder it was started from, leaving out
# Blizzard's version folders (_retail_ and the like). "World of Warcraft" for
# D:\World of Warcraft\_retail_\Wow.exe. A program with no folder of its own
# goes by its file name.
program_name() {
    local path="${1//\\//}" file dir
    path="${path%%.[eE][xX][eE]*}"
    file="${path##*/}"
    dir="${path%/*}"
    while [[ "${dir##*/}" == _* ]]; do dir="${dir%/*}"; done
    dir="${dir##*/}"
    if [[ -z "$dir" || "$dir" == ?: ]]; then echo "$file"; else echo "$dir"; fi
}
watch_session() {
    local seen=0 gone=0 waited=0 procs other
    GAME_RAN=0
    GAME_NAME=""
    while sleep 5; do
        session_running || return 0
        procs=$(wine_programs)
        if grep -E 'Battle\.net( Launcher)?\.exe|Battle\.net-Setup' <<< "$procs" | grep -qv -- '--type='; then
            seen=1; gone=0
            continue
        fi
        if [ "$seen" = 0 ]; then
            waited=$((waited + 5))
            [ "$waited" -ge 180 ] && return 0
            continue
        fi
        other=$(grep -viE 'Battle\.net|Agent|Blizzard.*(Error|Crash)|Crash.?Handler' <<< "$procs" | head -1)
        if [ -n "$other" ]; then
            gone=0
            GAME_RAN=1
            GAME_NAME=$(program_name "$other")
            continue
        fi
        gone=$((gone + 5))
        if [ "$GAME_RAN" = 1 ]; then
            [ "$gone" -ge 10 ] && return 0
        else
            [ "$gone" -ge 20 ] && return 0
        fi
    done
}


# Hands text that arrives from the browser on to Wine (see the script).
(
    while true; do
        /opt/bnet/clipboard-to-wine.sh watch
        sleep 5
    done
) &

# WowUp (the addon manager, CurseForge edition) is optional and off unless
# WOWUP=true. It is the Windows build, running in the same Wine prefix as
# Battle.net. That is what makes it need no setup: on every start WowUp reads
# Battle.net's own list of installed games (C:\ProgramData\Battle.net\Agent\
# product.db) and adds every World of Warcraft it finds there, whichever
# flavour and whichever drive.
#
# It is unpacked from the official installer, not installed by it: the
# installer exits under Wine without installing anything. The app's own
# updater relies on that installer too, so updates are done here.
WOWUP_FEED="https://github.com/WowUp/WowUp.CF/releases/latest/download"
WOWUP_DIR="$PFX/drive_c/Program Files/WowUp-CF"
WOWUP_LINK="$PFX/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs/WowUp.lnk"
WOWUP_DESKTOP_LINK="$PFX/drive_c/users/Public/Desktop/WowUp.lnk"
WOWUP_PREFS="$PFX/drive_c/users/steamuser/AppData/Roaming/WowUpCf/preferences.json"

wowup_running() { ps -eo args= | grep -qiE '^[A-Za-z]:.*WowUp-CF\.exe'; }

# GPU drawing is off for WowUp: with it on the window stays white under Wine.
wowup_links() {
    local link
    for link in "$WOWUP_LINK" "$WOWUP_DESKTOP_LINK"; do
        mkdir -p "$(dirname "$link")"
        python3 /opt/bnet/mklnk.py "$link" 'C:\Program Files\WowUp-CF\WowUp-CF.exe' '--disable-gpu'
    done
}

update_wowup() {
    local yml version file sum setup got tmp
    yml=$(curl -fsSL --retry 2 "$WOWUP_FEED/latest.yml") || { log "WowUp: could not check for updates"; return 0; }
    version=$(sed -n 's/^version: *//p' <<< "$yml" | head -1)
    file=$(sed -n 's/^path: *//p' <<< "$yml" | head -1)
    sum=$(sed -n 's/^sha512: *//p' <<< "$yml" | head -1)
    if ! [[ "$version" =~ ^[0-9][0-9A-Za-z.-]*$ && "$file" =~ ^[A-Za-z0-9._-]+\.exe$ && -n "$sum" ]]; then
        log "WowUp: the update feed was not understood, skipping"
        return 0
    fi
    if [ "$(cat "$WOWUP_DIR/.version" 2>/dev/null)" = "$version" ] && [ -f "$WOWUP_DIR/WowUp-CF.exe" ]; then
        return 0
    fi
    if wowup_running; then
        log "WowUp $version is available, it will be installed once WowUp is closed"
        return 1
    fi
    log "WowUp: downloading $version"
    setup="$DATA/cache/$file"
    tmp="$DATA/cache/wowup-unpack"
    rm -rf "$tmp" "$WOWUP_DIR.new"
    if ! curl -fsSL --retry 3 -o "$setup" "$WOWUP_FEED/$file"; then
        log "WowUp: download failed"
        rm -f "$setup"
        return 0
    fi
    got=$(python3 -c 'import base64, hashlib, sys
h = hashlib.sha512()
with open(sys.argv[1], "rb") as f:
    for chunk in iter(lambda: f.read(1 << 20), b""):
        h.update(chunk)
print(base64.b64encode(h.digest()).decode())' "$setup")
    if [ "$got" != "$sum" ]; then
        log "WowUp: checksum mismatch, not installing"
        rm -f "$setup"
        return 0
    fi
    # The installer is an archive holding the app as a second archive.
    if 7z x -y -o"$tmp" "$setup" '$PLUGINSDIR/app-64.7z' > /dev/null \
        && 7z x -y -o"$WOWUP_DIR.new" "$tmp/\$PLUGINSDIR/app-64.7z" > /dev/null \
        && [ -f "$WOWUP_DIR.new/WowUp-CF.exe" ]; then
        if wowup_running; then
            log "WowUp was opened during the update, trying again later"
            rm -rf "$tmp" "$setup" "$WOWUP_DIR.new"
            return 1
        fi
        rm -rf "$WOWUP_DIR"
        mv "$WOWUP_DIR.new" "$WOWUP_DIR"
        echo "$version" > "$WOWUP_DIR/.version"
        wowup_links
        log "WowUp $version installed (Start menu and desktop, WowUp)"
    else
        log "WowUp: could not unpack $file"
        rm -rf "$WOWUP_DIR.new"
    fi
    rm -rf "$tmp" "$setup"
    return 0
}

# Checked a little after each start and then every six hours, or every ten
# minutes while an update is waiting for WowUp to be closed. It waits for
# Battle.net to be installed first.
if [ "${WOWUP:-false}" = "true" ]; then
    [ -f "$WOWUP_DIR/WowUp-CF.exe" ] && wowup_links
    # WowUp would open at its smallest size and cannot be resized under Wine,
    # so it is given a size that suits the desktop (see the script).
    python3 /opt/bnet/wowup-window.py "$WOWUP_PREFS" "$RES" \
        || log "WowUp: could not set the window size"
    (
        sleep 45
        while true; do
            if [ -f "$BNET_DIR/Battle.net Launcher.exe" ]; then
                if update_wowup; then sleep 21600; else sleep 600; fi
            else
                sleep 60
            fi
        done
    ) &
else
    rm -f "$WOWUP_LINK" "$WOWUP_DESKTOP_LINK"
fi

while true; do
    if ! start_session; then
        sleep 60
        continue
    fi
    started=$(date +%s)

    # The Agent's PID file from a previous run makes Battle.net fail silently.
    # A running Agent still needs its file.
    if ! ps -eo args= | grep -qiE '^[A-Za-z]:.*[\\/]Agent\.exe'; then
        rm -f "$PFX/drive_c/ProgramData/Battle.net/Agent/Agent.dat"
    fi

    if [ -f "$BNET_DIR/Battle.net Launcher.exe" ]; then
        log "starting Battle.net"
        proton run "$BNET_DIR/Battle.net Launcher.exe" &
    else
        if [ ! -s "$INSTALLER" ]; then
            log "downloading the Battle.net installer from Blizzard"
            if ! curl -fL --retry 3 -o "$INSTALLER.part" "$INSTALLER_URL"; then
                log "installer download failed, trying again in 60 s"
                rm -f "$INSTALLER.part"
                sleep 60
                continue
            fi
            mv "$INSTALLER.part" "$INSTALLER"
        fi
        log "running the Battle.net installer"
        proton run "$INSTALLER" --lang=enUS --installpath="C:\\Program Files (x86)\\Battle.net" &
    fi

    watch_session

    ran=$(( $(date +%s) - started ))
    if ! session_running; then
        log "the desktop closed after ${ran}s"
    elif [ "$GAME_RAN" = 1 ]; then
        log "the game was closed, bringing Battle.net back"
        notify game "${GAME_NAME:-The game} was closed" "${GAME_NAME:-The game} is no longer running. Battle.net is starting again."
    else
        log "Battle.net was closed after ${ran}s"
    fi
    # Blizzard treats many quick logins as suspicious and asks for the password
    # again, so when Battle.net went away early by itself the next try waits.
    if [ "$ran" -lt 120 ] && [ "$GAME_RAN" = 0 ]; then sleep 60; fi
done
