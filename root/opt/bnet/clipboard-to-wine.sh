#!/bin/bash
# Makes Wine notice text that arrives on the session clipboard.
#
# Text from the browser is put on the Wayland clipboard. Wine reads the X11
# clipboard and only looks again when told that its owner changed. The
# session's Wayland to X11 bridge does not always say so, and never does once
# a Windows program has copied something itself: Wine then still owns the X11
# clipboard and keeps pasting its own old text. Clicking another window used
# to be the only thing that shook it loose.
#
# Run as "clipboard-to-wine.sh watch", this waits for clipboard changes and
# for each new text takes the X11 clipboard over with that text, which is the
# notice Wine acts on. Text only: other clipboard content is left alone.

if [ "${1:-}" = "watch" ]; then
    exec wl-paste --type text --watch "$0"
fi

# Called by wl-paste for every change, with the text on stdin.
state="${XDG_RUNTIME_DIR:-/tmp}/bnet-clipboard.sum"
text=$(cat)
[ -n "$text" ] || exit 0
# Taking the X11 clipboard over is itself a clipboard change and comes back
# here. A checksum of the last text (not the text) stops the loop.
sum=$(printf %s "$text" | sha256sum | cut -d' ' -f1)
[ "$sum" = "$(cat "$state" 2>/dev/null)" ] && exit 0
printf %s "$sum" > "$state"
printf %s "$text" | xclip -i -selection clipboard
