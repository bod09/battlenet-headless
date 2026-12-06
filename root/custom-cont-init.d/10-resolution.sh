#!/bin/bash
# RESOLUTION, for example 2560x1440: the size of the stream, which is also the
# size of Wine's desktop and so the resolution games run at. It is passed on
# to the streaming server under its own two names. Without it the image's
# default applies (1920x1080).
#
# A value that cannot be used locks the container, the same way a mistake in
# the login settings does (see 20-auth.sh, which reads the reason left here).
# Running at some other size than the one asked for would hide the mistake.

ENVDIR=/run/s6/container_environment
LOCK=/run/bnet-lock
rm -f "$LOCK"

[ -n "${RESOLUTION:-}" ] || exit 0

value=$(printf '%s' "$RESOLUTION" | tr 'X' 'x')
if [[ "$value" =~ ^([1-9][0-9]{2,3})x([1-9][0-9]{2,3})$ ]]; then
    width=${BASH_REMATCH[1]}
    height=${BASH_REMATCH[2]}
    if [ "$width" -ge 640 ] && [ "$width" -le 7680 ] && [ "$height" -ge 480 ] && [ "$height" -le 4320 ]; then
        printf '%s' "$width" > "$ENVDIR/SELKIES_MANUAL_WIDTH"
        printf '%s' "$height" > "$ENVDIR/SELKIES_MANUAL_HEIGHT"
        echo "**** RESOLUTION: stream and games at ${width}x${height} ****"
        exit 0
    fi
fi
printf '%s' "RESOLUTION must be WIDTHxHEIGHT, from 640x480 to 7680x4320, for example 1920x1080 (got '$RESOLUTION')" > "$LOCK"
