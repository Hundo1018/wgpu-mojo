"""ABI pins for Mojo callbacks called from C: as call arguments, and stored
by address in a by-value CallbackInfo struct (how wgpu-native takes them)."""

from wgpu._backend.wgpu_native.cptr import COpaquePtr
from std.memory import OpaquePointer
from std.ffi import OwnedDLHandle
from std.sys import size_of
from std.testing import assert_equal, assert_true
from wgpu._backend.wgpu_native.types import WGPUAdapterHandle
from wgpu._backend.wgpu_native.loader import _DynamicLib
from wgpu._backend.wgpu_native.callbacks import (
    _AdapterResult, _PopErrorResult,
    request_adapter_callback, pop_error_scope_callback,
)


@fieldwise_init
struct _CallbackInfo40(RegisterPassable, ImplicitlyCopyable):
    var next_in_chain: COpaquePtr
    var mode: UInt32
    var callback: COpaquePtr
    var userdata1: COpaquePtr
    var userdata2: COpaquePtr


def _addr[T: AnyType](p: Pointer[T, ...]) -> COpaquePtr:
    return OpaquePointer[MutUnsafeUntrackedOrigin](unsafe_from_address=Int(p))


def triple(x: Int64) -> Int64:
    return x * Int64(3)


def plus_two(x: Int64) -> Int64:
    return x + Int64(2)


# ---------------------------------------------------------------
# Extended probes: mimic wgpu adapter callback signature
# ---------------------------------------------------------------

# Matches the C AdapterResult struct layout
@fieldwise_init
struct _ProbeAdapterResult(RegisterPassable, ImplicitlyCopyable):
    var handle: UInt64
    var status: UInt32


# Probe A: callback with scalars only (StringView decomposed into ptr+len)
def mojo_scalar_adapter_cb(
    status: UInt32,
    adapter: COpaquePtr,
    msg_data: COpaquePtr,
    msg_len: UInt64,
    ud1: COpaquePtr,
    ud2: COpaquePtr,
):
    """Scalar-only callback: receive StringView as two separate args."""
    var result_p = rebind[Pointer[_ProbeAdapterResult, MutUnsafeUntrackedOrigin]](ud1.value())
    result_p[] = _ProbeAdapterResult(UInt64(Int(adapter.value())), status)


# Probe B: callback with 16-byte struct by value (WGPUStringView equivalent)
@fieldwise_init
struct _StringView16(RegisterPassable, ImplicitlyCopyable):
    var data: COpaquePtr
    var length: UInt64


def mojo_struct_adapter_cb(
    status: UInt32,
    adapter: COpaquePtr,
    msg: _StringView16,
    ud1: COpaquePtr,
    ud2: COpaquePtr,
):
    """Struct-by-value callback: receive 16-byte StringView as single param."""
    var result_p = rebind[Pointer[_ProbeAdapterResult, MutUnsafeUntrackedOrigin]](ud1.value())
    result_p[] = _ProbeAdapterResult(UInt64(Int(adapter.value())), status)


def main() raises:
    var lib = OwnedDLHandle("ffi/lib/libmojo_callback_probe.so")

    # ------ Original scalar tests ------
    var a = lib.call["mojo_probe_invoke", Int64](triple, Int64(7))
    assert_equal(a, Int64(21))
    print("  PASS: callback triple")

    var b = lib.call["mojo_probe_invoke", Int64](plus_two, Int64(40))
    assert_equal(b, Int64(42))
    print("  PASS: callback plus_two")

    # ------ Extended: scalar-decomposed StringView ------
    var handle_s = lib.call["mojo_probe_scalar_result_handle", UInt64](mojo_scalar_adapter_cb)
    assert_equal(handle_s, UInt64(0xBEEF))
    print("  PASS: scalar callback handle =", hex(handle_s))

    var status_s = lib.call["mojo_probe_scalar_result_status", UInt32](mojo_scalar_adapter_cb)
    assert_equal(status_s, UInt32(42))
    print("  PASS: scalar callback status =", status_s)

    # ------ Extended: 16-byte struct by value ------
    var handle_v = lib.call["mojo_probe_adapter_result_handle", UInt64](mojo_struct_adapter_cb)
    assert_equal(handle_v, UInt64(0xBEEF))
    print("  PASS: struct-by-value callback handle =", hex(handle_v))

    var status_v = lib.call["mojo_probe_adapter_result_status", UInt32](mojo_struct_adapter_cb)
    assert_equal(status_v, UInt32(42))
    print("  PASS: struct-by-value callback status =", status_v)

    # ------ Stored callbacks: the shape wgpu-native uses ------
    # The production callbacks from callbacks.mojo, stored by address in a
    # 40-byte CallbackInfo passed BY VALUE, and called back with a 16-byte
    # string view by value. This used to need ffi/wgpu_callbacks.c.
    var adapter_res = _AdapterResult(None, 0)
    lib.call["mojo_probe_dispatch_adapter_like"](
        _CallbackInfo40(
            None, 1, request_adapter_callback(),
            _addr(Pointer(to=adapter_res)), None,
        )
    )
    assert_equal(Int(adapter_res.adapter.raw.value()), 0xBEEF)
    assert_equal(adapter_res.status, UInt32(42))
    print("  PASS: stored callback via by-value CallbackInfo (adapter shape)")

    var pop_res = _PopErrorResult(0, 0, None, 0)
    lib.call["mojo_probe_dispatch_pop_error_like"](
        _CallbackInfo40(
            None, 1, pop_error_scope_callback(),
            _addr(Pointer(to=pop_res)), None,
        )
    )
    assert_equal(pop_res.status, UInt32(1))
    assert_equal(pop_res.type, UInt32(2))
    var p = pop_res.message_data.value().unsafe_bitcast[UInt8]()
    var msg = String(StringSpan(unsafe_from_utf8=Span(unsafe_ptr=p, length=Int(pop_res.message_len))))
    p.unsafe_free()
    # The C side overwrote its buffer after the callback returned, so this
    # only holds if the callback copied the bytes (and kept the UTF-8 intact).
    assert_equal(msg, "validation: héllo")
    print("  PASS: pop-error callback copies its message before the view dies")

    # ------ NULL arguments and fields ------
    # Optional[Pointer] has to be the null address in C's eyes, by value in a
    # struct and as an argument in both directions.
    var info = _CallbackInfo40(None, 1, None, None, None)
    assert_equal(size_of[_CallbackInfo40](), 40)
    assert_equal(lib.call["mojo_probe_cbinfo40_checksum", UInt64](info), UInt64(1) << 32)

    var null_res = _AdapterResult(WGPUAdapterHandle(raw=_addr(Pointer(to=info))), 0)
    lib.call["mojo_probe_dispatch_adapter_null"](
        _CallbackInfo40(None, 1, request_adapter_callback(), _addr(Pointer(to=null_res)), None)
    )
    assert_equal(null_res.status, UInt32(3))
    assert_true(not null_res.adapter)
    print("  PASS: NULL adapter reaches the callback as None")

    var null_msg = _PopErrorResult(0, 0, _addr(Pointer(to=info)), 9)
    lib.call["mojo_probe_dispatch_pop_error_null"](
        _CallbackInfo40(None, 1, pop_error_scope_callback(), _addr(Pointer(to=null_msg)), None)
    )
    assert_equal(null_msg.status, UInt32(1))
    assert_true(not null_msg.message_data)
    assert_equal(null_msg.message_len, UInt(0))
    print("  PASS: NULL message with length SIZE_MAX is empty")

    # ------ the loader's own call wrapper ------
    # Every wgpu call goes through _DynamicLib.call, which forwards a pack. If
    # it forwards the pack itself, C receives one pointer and garbage.
    var wrapped = _DynamicLib("libmojo_callback_probe.so", "ffi/lib/libmojo_callback_probe.so")
    var device: COpaquePtr = OpaquePointer[MutUnsafeUntrackedOrigin](unsafe_from_address=0x1234)
    assert_equal(
        wrapped.call["mojo_probe_poll_like", UInt32](device, UInt32(1), COpaquePtr(None)), UInt32(0)
    )
    print("  PASS: _DynamicLib.call passes each argument, NULL included")
