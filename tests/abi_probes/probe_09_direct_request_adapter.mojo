"""Probe 09: >16-byte struct-by-value ABI through OwnedDLHandle.call.

This probe validates the caller-side ABI path directly with a small C helper,
without relying on nullable pointer construction in Mojo wrappers.

The tested struct is 40 bytes on x86_64 (ptr + u32 + padding + ptr + ptr + ptr),
which mirrors the size class used by callback-info structs such as
WGPURequestAdapterCallbackInfo.
"""

from std.memory import OpaquePointer
from std.ffi import OwnedDLHandle


@fieldwise_init
struct _CallbackInfo40(TrivialRegisterPassable):
    var next_in_chain: OpaquePointer[MutUnsafeUntrackedOrigin]
    var mode: UInt32
    var callback: OpaquePointer[MutUnsafeUntrackedOrigin]
    var userdata1: OpaquePointer[MutUnsafeUntrackedOrigin]
    var userdata2: OpaquePointer[MutUnsafeUntrackedOrigin]


def _ptr(addr: Int) -> OpaquePointer[MutUnsafeUntrackedOrigin]:
    return rebind[OpaquePointer[MutUnsafeUntrackedOrigin]](
        Pointer[NoneType, MutUnsafeUntrackedOrigin](unsafe_from_address=addr)
    )


def _expected_checksum(
    next_in_chain: OpaquePointer[MutUnsafeUntrackedOrigin],
    mode: UInt32,
    callback: OpaquePointer[MutUnsafeUntrackedOrigin],
    userdata1: OpaquePointer[MutUnsafeUntrackedOrigin],
    userdata2: OpaquePointer[MutUnsafeUntrackedOrigin],
) -> UInt64:
    var out = UInt64(0)
    out ^= UInt64(Int(next_in_chain))
    out ^= UInt64(mode) << UInt64(32)
    out ^= UInt64(Int(callback))
    out ^= UInt64(Int(userdata1))
    out ^= UInt64(Int(userdata2))
    return out


def main() raises:
    var lib = OwnedDLHandle("ffi/lib/libmojo_callback_probe.so")

    var info = _CallbackInfo40(
        _ptr(0x1111),
        UInt32(42),
        _ptr(0x2222),
        _ptr(0x3333),
        _ptr(0x4444),
    )

    var got = lib.call["mojo_probe_cbinfo40_checksum", UInt64](info)
    var want = _expected_checksum(
        info.next_in_chain,
        info.mode,
        info.callback,
        info.userdata1,
        info.userdata2,
    )
    if got == want:
        print("PASS: 40-byte struct-by-value checksum =", got)
    else:
        # Passes on Mojo 1.1.0 linux-64; a mismatch is a real ABI regression.
        print("FAIL: 40-byte struct-by-value checksum mismatch")
        print("  got :", got)
        print("  want:", want)
        raise Error("probe_09: 40-byte struct-by-value ABI mismatch")
