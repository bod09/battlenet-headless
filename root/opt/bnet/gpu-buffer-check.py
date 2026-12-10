#!/usr/bin/env python3
"""Checks that a GPU buffer the driver calls linear is stored as plain rows.

The stream's compositor draws its own frames into buffers it asks the driver
for without naming a layout, and hands them to the video encoder with the
layout the driver reports. On Intel's Xe2 GPUs (Lunar Lake, Battlemage), Mesa
before 25.2.4 keeps such a buffer compressed and still reports it as linear,
so the encoder reads compressed data as pixels (see 15-intel-compression.sh).

This asks for a buffer the same way, writes a pattern into it through the
driver, and reads the buffer's memory directly.

Exit status: 0 the memory holds the pattern as plain rows, 3 it does not,
2 this could not be found out (no such buffer, or its memory cannot be read).

Usage: gpu-buffer-check.py /dev/dri/renderD128
"""
import ctypes
import mmap
import os
import sys
import time

WIDTH, HEIGHT = 1920, 1080
ARGB8888 = 0x34325241
USE_RENDERING = 4
MAP_READ_WRITE = 3
LINEAR = 0


def pattern(stride):
    base = bytes(range(256)) * (stride // 256 + 2)
    return b"".join(base[y % 251:y % 251 + stride] for y in range(HEIGHT))


def main():
    try:
        gbm = ctypes.CDLL("libgbm.so.1")
        fd = os.open(sys.argv[1], os.O_RDWR)
    except (OSError, IndexError):
        return 2
    vp, u32 = ctypes.c_void_p, ctypes.c_uint32
    gbm.gbm_create_device.restype = vp
    gbm.gbm_create_device.argtypes = [ctypes.c_int]
    gbm.gbm_bo_create.restype = vp
    gbm.gbm_bo_create.argtypes = [vp, u32, u32, u32, u32]
    gbm.gbm_bo_get_modifier.restype = ctypes.c_uint64
    gbm.gbm_bo_get_modifier.argtypes = [vp]
    gbm.gbm_bo_get_stride.restype = u32
    gbm.gbm_bo_get_stride.argtypes = [vp]
    gbm.gbm_bo_get_fd.restype = ctypes.c_int
    gbm.gbm_bo_get_fd.argtypes = [vp]
    gbm.gbm_bo_map.restype = vp
    gbm.gbm_bo_map.argtypes = [vp, u32, u32, u32, u32, u32, ctypes.POINTER(u32), ctypes.POINTER(vp)]
    gbm.gbm_bo_unmap.argtypes = [vp, vp]

    device = gbm.gbm_create_device(fd)
    if not device:
        return 2
    bo = gbm.gbm_bo_create(device, WIDTH, HEIGHT, ARGB8888, USE_RENDERING)
    # Only a buffer reported as linear makes a promise about its memory.
    if not bo or gbm.gbm_bo_get_modifier(bo) != LINEAR:
        return 2
    stride = gbm.gbm_bo_get_stride(bo)

    map_stride, map_data = u32(0), vp(0)
    mapped = gbm.gbm_bo_map(bo, 0, 0, WIDTH, HEIGHT, MAP_READ_WRITE,
                            ctypes.byref(map_stride), ctypes.byref(map_data))
    if not mapped or map_stride.value != stride:
        return 2
    want = pattern(stride)
    (ctypes.c_char * len(want)).from_address(mapped)[:] = want
    gbm.gbm_bo_unmap(bo, vp(map_data.value))

    try:
        dmabuf = gbm.gbm_bo_get_fd(bo)
        memory = mmap.mmap(dmabuf, stride * HEIGHT, mmap.MAP_SHARED, mmap.PROT_READ)
    except (OSError, ValueError):
        return 2
    # The driver may still be copying the pattern in: give it a few seconds.
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        if memory[:] == want:
            return 0
        time.sleep(0.25)
    return 3


if __name__ == "__main__":
    # No clean-up: the driver's objects go with the process.
    os._exit(main())
