#!/usr/bin/env python3
"""Read the practice target's state from outside (Linux).

Usage: python3 reader.py PID G_GAME_OFFSET
G_GAME_OFFSET is the address `nm target | grep g_game` prints, for example 0x4040.
"""
import struct
import sys


def module_base(pid, name):
    """Start address of the first mapping of the named file."""
    with open(f"/proc/{pid}/maps") as maps:
        for line in maps:
            if line.rstrip().endswith(name):
                return int(line.split("-")[0], 16)
    raise SystemExit(f"{name} is not mapped in process {pid}")


def read(mem, address, size):
    mem.seek(address)
    return mem.read(size)


pid, offset = int(sys.argv[1]), int(sys.argv[2], 16)
base = module_base(pid, "/target")
with open(f"/proc/{pid}/mem", "rb", buffering=0) as mem:
    tick, _, local = struct.unpack("<iiQ", read(mem, base + offset, 16))
    ident, x, y, z, health, max_health, name = struct.unpack(
        "<ifffii16s", read(mem, local, 40))
    name = name.split(b"\0")[0].decode()
    print(f"base {base:#x}  g_game {base + offset:#x}  player {local:#x}")
    print(f"tick {tick}  id {ident}  {name}  "
          f"health {health}/{max_health}  position {x:.1f} {y:.1f} {z:.1f}")
