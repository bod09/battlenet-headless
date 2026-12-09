#!/bin/bash
# Sets up notifications, from NOTIFY_URLS: one or more Apprise addresses,
# separated by commas or spaces (https://github.com/caronc/apprise/wiki).
# Empty means no notifications, which is the default.
#
# An address holds the access token of the service it points at. So the
# addresses are moved into a file only root can read, where the svc-notify
# service picks them up, and taken out of the environment that the session
# (Wine, the games, their addons) inherits.
#
# NOTIFY_EVENTS picks what is reported (see /opt/bnet/notify.py). Empty or
# "all" means everything.

ENVDIR=/run/s6/container_environment
RUN=/run/bnet-notify
say() { echo "**** notify: $* ****"; }

urls="${NOTIFY_URLS:-}"
if [ -z "$urls" ] && [ -n "${NOTIFY_URLS_FILE:-}" ]; then
    urls=$(cat "$NOTIFY_URLS_FILE" 2>/dev/null) || say "ERROR: could not read NOTIFY_URLS_FILE"
fi
rm -f "$ENVDIR/NOTIFY_URLS"
rm -rf "$RUN"

if [ -z "${urls//[[:space:],]/}" ]; then
    say "off (NOTIFY_URLS is empty)"
    exit 0
fi

known="signin update game"
events=$(printf '%s' "${NOTIFY_EVENTS:-all}" | tr '[:upper:]' '[:lower:]' | tr ', ' '\n\n' | sed '/^$/d')
if grep -qx all <<< "$events"; then
    events=$(tr ' ' '\n' <<< "$known")
fi
for e in $events; do
    if ! grep -qw -- "$e" <<< "$known"; then
        say "ERROR: NOTIFY_EVENTS has '$e', which is not one of: $known, all. Notifications are off"
        exit 0
    fi
done

install -d -m 0755 "$RUN"
( umask 077; printf '%s' "$urls" | tr ', ' '\n\n' | sed '/^$/d' > "$RUN/urls" )
printf '%s\n' "$events" > "$RUN/events.conf"
# Where the session leaves its events (start.sh). It may add files there and
# nothing else: not list them, not read the addresses.
install -d -m 1733 "$RUN/events"
say "set up for: $(echo $events)"
