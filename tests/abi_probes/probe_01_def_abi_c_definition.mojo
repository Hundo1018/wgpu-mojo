"""Probe 01 (expected PASS): def with abi("C") compiles."""

from std.memory import OpaquePointer

def c_callback(status: UInt32, ud1: OpaquePointer[MutUntrackedOrigin], ud2: OpaquePointer[MutUntrackedOrigin]) abi("C"):
    _ = status
    _ = ud1
    _ = ud2


def main() raises:
    print("PASS: def abi(\"C\") definition compiled")
