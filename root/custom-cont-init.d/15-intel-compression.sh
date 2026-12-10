#!/bin/bash
# Workaround for a Mesa bug on Intel's Xe2 GPUs (Lunar Lake, Arc Battlemage),
# fixed in Mesa 25.2.4 ("iris: Disable compression on sharing without
# modifier"). Debian 13 has 25.0.7.
#
# The stream encodes a single full-screen window straight from that window's
# picture. As soon as a second window is on screen, or a window is translucent,
# the compositor draws the frame itself into a buffer it gets from Mesa. With
# the bug, Mesa keeps that buffer compressed while reporting it as plain rows,
# and the encoder turns it into vertical stripes.
#
# gpu-buffer-check.py measures exactly that on the GPU in use. Only where it
# finds the bug, and finds it gone with Mesa's render compression switched off
# (INTEL_DEBUG=noccs), is that switch set for the streaming server. start.sh
# takes it off again for Battle.net and the games, which are not affected.
# On a Mesa with the fix the check passes and nothing is set.
envdir=/run/s6/container_environment
check=/opt/bnet/gpu-buffer-check.py

node=$(cat "$envdir/DRINODE" 2>/dev/null)
[ -n "$node" ] || node=$(ls /dev/dri/renderD* 2>/dev/null | head -1)
[ -c "$node" ] || exit 0

driver=$(basename "$(readlink -f "/sys/class/drm/$(basename "$node")/device/driver")")
case "$driver" in xe|i915) ;; *) exit 0 ;; esac

# A value of noccs from the compose file already does this.
case ",${INTEL_DEBUG:-}," in *,noccs,*) exit 0 ;; esac

python3 "$check" "$node" > /dev/null 2>&1
[ $? -eq 3 ] || exit 0

INTEL_DEBUG="${INTEL_DEBUG:+$INTEL_DEBUG,}noccs" python3 "$check" "$node" > /dev/null 2>&1
if [ $? -eq 0 ]; then
    printf '%s' "${INTEL_DEBUG:+$INTEL_DEBUG,}noccs" > "$envdir/INTEL_DEBUG"
    printf '1' > "$envdir/BNET_NOCCS_ADDED"
    echo "**** Intel GPU: this Mesa compresses the stream's own frame buffers (fixed in Mesa 25.2.4). Render compression is off for the streaming server. ****"
else
    echo "**** Intel GPU: WARNING: this Mesa stores the stream's own frame buffers in a layout the encoder cannot read, and switching render compression off did not help. The stream may show stripes when more than one window is on screen. ****"
fi
exit 0
