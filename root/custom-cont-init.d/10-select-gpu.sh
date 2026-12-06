#!/bin/bash
# Picks the GPU on hosts that have more than one.
#
# The whole /dev/dri folder is passed in, so every node keeps its real kernel
# name. That matters: the stream encoder and libva identify a GPU by that name,
# and a node passed in under another name loses hardware encoding.
#
# With GPU_PCI set (a PCI address such as 0000:03:00.0, from lspci), this finds
# that GPU's render node, points rendering and encoding at it, and removes the
# other GPUs' nodes from this container so nothing can pick the wrong one.
# With GPU_PCI unset, nothing is changed and Selkies uses the first GPU.
envdir=/run/s6/container_environment

# No GPU at all is worth a line: everything still works, drawn and encoded on
# the CPU, which is far too slow for a game and easy to miss otherwise.
if ! ls /dev/dri/renderD* > /dev/null 2>&1; then
    echo "**** No GPU in the container: drawing and encoding on the CPU. Pass /dev/dri in (see docs/gpu.md). ****"
    exit 0
fi

for node in /dev/dri/renderD* /dev/dri/card*; do
    [ -c "$node" ] || continue
    major=$((16#$(stat -c '%t' "$node")))
    minor=$((16#$(stat -c '%T' "$node")))
    real=$(basename "$(readlink -f "/sys/dev/char/${major}:${minor}")")
    if [ "$real" != "$(basename "$node")" ]; then
        echo "**** WARNING: $node is $real on the host. Hardware encoding will not work for a renamed node: pass the whole /dev/dri folder and set GPU_PCI. ****"
    fi
done

[ -n "${GPU_PCI:-}" ] || exit 0

case "$GPU_PCI" in ????:??:??.?) ;; ??:??.?) GPU_PCI="0000:$GPU_PCI" ;; esac
sys="/sys/bus/pci/devices/$GPU_PCI/drm"
render=$(basename "$(ls -d "$sys"/renderD* 2>/dev/null | head -1)" 2>/dev/null)
if [ -z "$render" ] || [ ! -c "/dev/dri/$render" ]; then
    echo "**** WARNING: GPU_PCI=$GPU_PCI has no render node in this container. Check the address with lspci and that /dev/dri is passed in. Using the default GPU. ****"
    exit 0
fi

for node in /dev/dri/renderD* /dev/dri/card*; do
    [ -c "$node" ] || continue
    [ -e "$sys/$(basename "$node")" ] && continue
    rm -f "$node" 2>/dev/null || true
done

for var in DRINODE DRI_NODE; do
    printf '%s' "/dev/dri/$render" > "$envdir/$var"
done
echo "**** GPU_PCI=$GPU_PCI: rendering and encoding on /dev/dri/$render ($(basename "$(readlink -f "/sys/bus/pci/devices/$GPU_PCI/driver")")) ****"
echo "**** GPU nodes left in the container: $(ls /dev/dri | grep -E '^(renderD|card)' | tr '\n' ' ')****"
