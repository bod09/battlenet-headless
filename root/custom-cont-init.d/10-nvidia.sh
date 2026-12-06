#!/bin/bash
# Nvidia GPUs.
#
# Intel and AMD need nothing from the host but the kernel driver: their other
# half, Mesa, is in this image. Nvidia's other half has to be the same version
# as the driver on the host, so it cannot be in an image. The Nvidia Container
# Toolkit on the host puts the host's own copy into the container at start.
# This script only checks that this happened and repairs one path.
#
# The path: the toolkit puts Nvidia's buffer allocator (the GBM backend, which
# the session's compositor needs to draw on the GPU) where the host's
# distribution keeps such files. On a host that is not Debian based (Fedora,
# RHEL, Arch) that is a folder this image's libgbm does not look in, and the
# session then draws in software. A link in this image's own folder fixes it.

OWN=/usr/lib/x86_64-linux-gnu/gbm
BACKEND=nvidia-drm_gbm.so

# The GPUs in the container, by kernel driver.
nvidia_gpu=no
other_gpu=no
for dev in /sys/class/drm/renderD*/device; do
    [ -c "/dev/dri/$(basename "$(dirname "$dev")")" ] || continue
    if [ "$(basename "$(readlink -f "$dev/driver")")" = nvidia ]; then nvidia_gpu=yes; else other_gpu=yes; fi
done
[ -c /dev/nvidiactl ] && nvidia_gpu=yes
[ "$nvidia_gpu" = yes ] || exit 0

ldconfig 2>/dev/null
if ! ldconfig -p | grep -q 'libEGL_nvidia\.so'; then
    # Only worth a line when the Nvidia GPU is the one that would be used: it
    # was chosen with GPU_PCI, or there is no other.
    chosen=""
    if [ -n "${GPU_PCI:-}" ]; then
        case "$GPU_PCI" in ????:??:??.?) addr="$GPU_PCI" ;; *) addr="0000:$GPU_PCI" ;; esac
        chosen=$(basename "$(readlink -f "/sys/bus/pci/devices/$addr/driver")")
    fi
    if [ "$chosen" = nvidia ] || { [ -z "$chosen" ] && [ "$other_gpu" = no ]; }; then
        echo "**** Nvidia: the GPU is here but its libraries are not, so it cannot be used. The host needs the Nvidia Container Toolkit and the container has to ask for the GPU (see docs/gpu.md). ****"
    fi
    exit 0
fi

if [ ! -e "$OWN/$BACKEND" ]; then
    for dir in /usr/lib64/gbm /usr/lib/gbm /usr/lib64/x86_64-linux-gnu/gbm; do
        if [ -e "$dir/$BACKEND" ]; then
            mkdir -p "$OWN"
            ln -sfn "$dir/$BACKEND" "$OWN/$BACKEND"
            break
        fi
    done
fi
if [ ! -e "$OWN/$BACKEND" ]; then
    echo "**** Nvidia: WARNING: the toolkit did not bring $BACKEND, so the session will draw in software. Ask for the graphics capability (capabilities: [gpu] or NVIDIA_DRIVER_CAPABILITIES=all). ****"
fi

if [ ! -c /dev/nvidia-modeset ]; then
    echo "**** Nvidia: WARNING: /dev/nvidia-modeset is not in the container. Add it under devices, or Vulkan will not work properly. If it does not exist on the host, run: sudo nvidia-modprobe --modeset ****"
fi

version=$(cat /sys/module/nvidia/version 2>/dev/null)
echo "**** Nvidia: host driver ${version:-unknown}, libraries from the Nvidia Container Toolkit ****"
