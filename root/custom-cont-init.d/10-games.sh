#!/bin/bash
# The games folder must be writable by the user the session runs as, like
# /config, which the base image takes care of. Only the folder itself is
# changed: games inside it keep whatever they have, so a large library is not
# walked on every start.
if mountpoint -q /games; then
    owner="$(stat -c %u:%g /games)"
    want="$(id -u abc):$(id -g abc)"
    if [ "$owner" != "$want" ]; then
        if chown abc:abc /games 2> /dev/null; then
            echo "[bnet] /games now belongs to $want (was $owner)"
        else
            echo "[bnet] /games belongs to $owner and could not be changed: make it writable for $want"
        fi
    fi
fi
