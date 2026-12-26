"""wgpu._backend.wgpu_native.callbacks — Mojo implementations of wgpu-native's
async completion callbacks.

wgpu-native reports every async result (adapter, device, buffer map, queue
done, error scope) through a C function pointer stored in a `*CallbackInfo`
struct that is passed BY VALUE. Until Mojo 1.1.0 both halves needed C:
`def` values could not be turned into storable pointers, and >16-byte structs
did not survive `OwnedDLHandle.call` by value. ffi/wgpu_callbacks.c supplied
the callbacks and a pointer-taking wrapper per entry point. Both limits are
gone on 1.1.0 (tests/test_callback_abi.mojo pins the exact ABI shapes on every
CI platform), so the callbacks live here.

Each callback writes into the `_*Result` struct its caller passes as
`userdata1`. Signatures must match the header typedefs named in the
`# C typedef:` comments; scripts/check_signatures.py compares them.
"""

from wgpu._backend.wgpu_native.cptr import COpaquePtr
from std.sys import size_of
from wgpu._backend.wgpu_native.alloc_guard import raw_alloc
from wgpu._backend.wgpu_native.structs import WGPUStringView
from wgpu._backend.wgpu_native.types import (
    WGPUAdapterHandle, WGPUDeviceHandle, WGPU_STRLEN,
)


def c_fn_ptr[F: TrivialRegisterPassable](f: F) -> COpaquePtr:
    """The address of an `abi("C")` function, for a C struct's callback field.

    `rebind` refuses the conversion (a function value is a `!kgen.generator`,
    not a `!kgen.pointer`), but the value itself is the bare code address, so it
    is read back through memory instead.

    On wasm64 (host IR retargeted, as in scripts/check-wasm-fnptr.sh) the value
    is a function-table index, which is what a C function pointer is there. The
    host calls a callback through that table. A `WGPUStringView` parameter is
    two i64s (pointer, length), and the JS side passes it that way.
    """
    comptime assert size_of[F]() == size_of[COpaquePtr](), (
        "c_fn_ptr takes an abi(\"C\") function value"
    )
    var slot = f
    return Pointer(to=slot).unsafe_bitcast[COpaquePtr]()[]


# ---------------------------------------------------------------------------
# Result structs, written through userdata1
#
# A status of 0 means "callback not called yet": every webgpu.h status enum
# starts at 1, so a callback always overwrites it.
# ---------------------------------------------------------------------------

trait CallbackResult(RegisterPassable, ImplicitlyCopyable):
    @staticmethod
    def pending() -> Self: ...

    def done(self) -> Bool: ...


@fieldwise_init
struct _AdapterResult(CallbackResult):
    var adapter: WGPUAdapterHandle
    var status: UInt32

    @staticmethod
    def pending() -> Self:
        return Self(None, 0)

    def done(self) -> Bool:
        return self.status != 0


@fieldwise_init
struct _DeviceResult(CallbackResult):
    var device: WGPUDeviceHandle
    var status: UInt32

    @staticmethod
    def pending() -> Self:
        return Self(None, 0)

    def done(self) -> Bool:
        return self.status != 0


@fieldwise_init
struct _MapResult(CallbackResult):
    var status: UInt32

    @staticmethod
    def pending() -> Self:
        return Self(0)

    def done(self) -> Bool:
        return self.status != 0


@fieldwise_init
struct _WorkDoneResult(CallbackResult):
    var status: UInt32

    @staticmethod
    def pending() -> Self:
        return Self(0)

    def done(self) -> Bool:
        return self.status != 0


@fieldwise_init
struct _PopErrorResult(CallbackResult):
    """`message_data` is a heap copy the caller owns (null when empty): the
    view wgpu-native passes is only valid until the callback returns."""
    var status: UInt32
    var type: UInt32
    var message_data: COpaquePtr
    var message_len: UInt

    @staticmethod
    def pending() -> Self:
        return Self(0, 0, None, 0)

    def done(self) -> Bool:
        return self.status != 0


# ---------------------------------------------------------------------------
# Callbacks
# ---------------------------------------------------------------------------

# C typedef: WGPURequestAdapterCallback
def _on_request_adapter(
    status: UInt32,
    adapter: WGPUAdapterHandle,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    userdata1.value().unsafe_bitcast[_AdapterResult]()[] = _AdapterResult(adapter, status)


# C typedef: WGPURequestDeviceCallback
def _on_request_device(
    status: UInt32,
    device: WGPUDeviceHandle,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    userdata1.value().unsafe_bitcast[_DeviceResult]()[] = _DeviceResult(device, status)


# C typedef: WGPUBufferMapCallback
def _on_buffer_map(
    status: UInt32,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    userdata1.value().unsafe_bitcast[_MapResult]()[] = _MapResult(status)


# C typedef: WGPUQueueWorkDoneCallback
def _on_queue_work_done(
    status: UInt32,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    userdata1.value().unsafe_bitcast[_WorkDoneResult]()[] = _WorkDoneResult(status)


# C typedef: WGPUPopErrorScopeCallback
def _on_pop_error_scope(
    status: UInt32,
    type: UInt32,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    # A NULL view is an empty message whatever its length says.
    guard case .some(data) = message.data else:
        userdata1.value().unsafe_bitcast[_PopErrorResult]()[] = _PopErrorResult(status, type, None, 0)
        return
    var src = data.unsafe_bitcast[UInt8]()
    var n = message.length
    if n == WGPU_STRLEN:
        n = 0
        while src.unsafe_offset(Int(n))[] != 0:
            n += 1
    var copy: COpaquePtr = None
    if n > 0:
        var dst = raw_alloc[UInt8](Int(n))
        for i in range(Int(n)):
            dst.unsafe_offset(i)[] = src.unsafe_offset(i)[]
        copy = dst.unsafe_bitcast[NoneType]()
    userdata1.value().unsafe_bitcast[_PopErrorResult]()[] = _PopErrorResult(status, type, copy, n)


# Addresses for the `callback` field of each *CallbackInfo struct.
def request_adapter_callback() -> COpaquePtr:
    return c_fn_ptr(_on_request_adapter)


def request_device_callback() -> COpaquePtr:
    return c_fn_ptr(_on_request_device)


def buffer_map_callback() -> COpaquePtr:
    return c_fn_ptr(_on_buffer_map)


def queue_work_done_callback() -> COpaquePtr:
    return c_fn_ptr(_on_queue_work_done)


def pop_error_scope_callback() -> COpaquePtr:
    return c_fn_ptr(_on_pop_error_scope)
