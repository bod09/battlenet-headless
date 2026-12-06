#!/usr/bin/env python3
"""Write a Windows shortcut (.lnk) without Windows.

usage: mklnk.py OUT.lnk 'C:\\path\\app.exe' [arguments]

Only what Wine's Start menu needs: the target path, its folder as the working
directory, and optional arguments.
"""
import struct
import sys


def text(s):
    return struct.pack("<H", len(s)) + s.encode("utf-16-le")


def main():
    out, target = sys.argv[1], sys.argv[2]
    args = sys.argv[3] if len(sys.argv) > 3 else ""
    workdir = target.rsplit("\\", 1)[0]

    flags = 0x02 | 0x10 | 0x80  # link info, working dir, unicode strings
    if args:
        flags |= 0x20
    header = struct.pack(
        "<I16sII8s8s8sIIIHHII",
        0x4C,
        bytes.fromhex("0114020000000000c000000000000046"),
        flags,
        0x20,  # FILE_ATTRIBUTE_ARCHIVE
        b"", b"", b"",
        0, 0,
        1,  # SW_SHOWNORMAL
        0, 0, 0, 0,
    )

    volume = struct.pack("<IIII", 0x11, 3, 0, 0x10) + b"\0"
    path = target.encode("cp1252") + b"\0"
    head = 0x1C
    info = struct.pack(
        "<IIIIIII",
        head + len(volume) + len(path) + 1,
        head,
        1,  # volume id and local base path
        head,
        head + len(volume),
        0,
        head + len(volume) + len(path),
    ) + volume + path + b"\0"

    data = header + info + text(workdir)
    if args:
        data += text(args)
    data += b"\0\0\0\0"
    with open(out, "wb") as f:
        f.write(data)


if __name__ == "__main__":
    main()
