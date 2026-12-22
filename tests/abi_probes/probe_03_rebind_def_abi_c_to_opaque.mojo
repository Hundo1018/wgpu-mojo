"""Probe 03 (expected FAIL): rebind def abi("C") callback to OpaquePointer."""

from std.memory import OpaquePointer

def c_callback(status: UInt32, ud1: OpaquePointer[MutUnsafeUntrackedOrigin], ud2: OpaquePointer[MutUnsafeUntrackedOrigin]) abi("C"):
    _ = status
    _ = ud1
    _ = ud2


def main() raises:
    # Expected to fail: rebind input is !kgen.generator, not !kgen.pointer.
    var ptr = rebind[OpaquePointer[MutUnsafeUntrackedOrigin]](c_callback)
    print(ptr)
