"""wgpu._backend.wgpu_native.callbacks — the functions wgpu-native calls back.

wgpu-native reports every async result (adapter, device, buffer map, queue
done, error scope) through a C function pointer stored in a `*CallbackInfo`
struct that is passed BY VALUE, and every log line through the one pointer
given to `wgpuSetLogCallback`. tests/test_callback_abi.mojo pins the exact ABI
shapes on every CI platform.

Each completion callback writes into the `_*Result` struct its caller passes as
`userdata1`, then gives up its share of the `CallbackSlot` passed as
`userdata2` (null: the caller owns the storage and frees it itself). The log
callback appends to the `LogQueue` passed as its `userdata`. Signatures must
match the header typedefs named in the `# C typedef:` comments;
scripts/check_signatures.py compares them.
"""

from wgpu._backend.wgpu_native.cptr import COpaquePtr
from std.atomic import Atomic
from std.collections import Deque
from std.sys import size_of
from std.utils.lock import BlockingScopedLock, BlockingSpinLock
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

trait CallbackResult(RegisterPassable, ImplicitlyCopyable, Deinitable):
    @staticmethod
    def pending() -> Self: ...

    def done(self) -> Bool: ...

    def discard(self):
        """Free what the callback allocated for this result; its slot calls it once, on being freed."""
        pass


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
    """`message_data` is a heap copy (null when empty), freed with the slot:
    the view wgpu-native passes is only valid until the callback returns."""
    var status: UInt32
    var type: UInt32
    var message_data: COpaquePtr
    var message_len: UInt

    @staticmethod
    def pending() -> Self:
        return Self(0, 0, None, 0)

    def done(self) -> Bool:
        return self.status != 0

    def discard(self):
        if case .some(data) = self.message_data:
            data.unsafe_bitcast[UInt8]().unsafe_free()


# ---------------------------------------------------------------------------
# CallbackSlot — where a request's callback writes
# ---------------------------------------------------------------------------

struct _Cell[R: CallbackResult](Movable):
    var result: Self.R
    var shares: Atomic[UInt32]

    def __init__(out self):
        self.result = Self.R.pending()
        self.shares = Atomic[UInt32](2)


def _give_up_share[R: CallbackResult](cell: Pointer[_Cell[R], MutUnsafeUntrackedOrigin]):
    # Atomic: wgpu may run the callback on another thread than the one that
    # drops the slot.
    if cell[].shares.fetch_sub(1) == 1:
        cell[].result.discard()
        cell.unsafe_free()


struct CallbackSlot[R: CallbackResult](Movable):
    """The heap cell one request's callback writes its result into.

    Two hold it: this object and the callback that is still to come. Whichever
    lets go last frees it, so a request that is dropped, or whose wait raises,
    before its callback fired neither leaks the cell nor lets the callback
    write into freed memory. Make one only for a request that is really sent.
    """

    var _cell: Pointer[_Cell[Self.R], MutUnsafeUntrackedOrigin]

    def __init__(out self):
        self._cell = raw_alloc[_Cell[Self.R]](1)
        self._cell.unsafe_write(_Cell[Self.R]())

    def __deinit__(deinit self):
        _give_up_share(self._cell)

    def done(self) -> Bool:
        return self._cell[].result.done()

    def result(self) -> Self.R:
        """What the callback reported (`pending()` until it has fired). What
        it points to lives as long as this slot."""
        return self._cell[].result

    def userdata1(self) -> COpaquePtr:
        return Pointer(to=self._cell[].result).unsafe_bitcast[NoneType]()

    def userdata2(self) -> COpaquePtr:
        return self._cell.unsafe_bitcast[NoneType]()


def deliver[R: CallbackResult](userdata1: COpaquePtr, userdata2: COpaquePtr, result: R):
    """What every callback ends with: write the result, give up the share."""
    userdata1.value().unsafe_bitcast[R]()[] = result
    if case .some(cell) = userdata2:
        _give_up_share(cell.unsafe_bitcast[_Cell[R]]())


# ---------------------------------------------------------------------------
# LogQueue — where the log callback writes
# ---------------------------------------------------------------------------

comptime LOG_QUEUE_LEN = 256
"""Messages a `LogQueue` holds; one more pushes the oldest out."""


@fieldwise_init
struct LogMessage(Copyable):
    var level: UInt32
    var text: String


struct LogQueue(Movable):
    """The newest `LOG_QUEUE_LEN` log messages. wgpu-native logs from its own
    threads, several at once, so every access takes the lock."""

    var _lock: BlockingSpinLock
    var _messages: Deque[LogMessage]
    var _dropped: UInt64

    def __init__(out self):
        self._lock = BlockingSpinLock()
        self._messages = Deque[LogMessage](maxlen=LOG_QUEUE_LEN)
        self._dropped = 0

    def push(mut self, var message: LogMessage):
        with BlockingScopedLock(self._lock):
            if len(self._messages) == LOG_QUEUE_LEN:
                self._dropped += 1
            self._messages.append(message^)

    def take_all(mut self) -> Deque[LogMessage]:
        """Every message held, oldest first; the queue is empty afterwards."""
        var taken = Deque[LogMessage](maxlen=LOG_QUEUE_LEN)
        with BlockingScopedLock(self._lock):
            swap(self._messages, taken)
        return taken^

    def dropped(mut self) -> UInt64:
        """How many messages were pushed out before anyone took them."""
        with BlockingScopedLock(self._lock):
            return self._dropped


def _view_bytes(view: WGPUStringView) -> Span[UInt8, MutUnsafeUntrackedOrigin]:
    """The bytes of a view wgpu-native passes to a callback, valid until the callback returns."""
    # A NULL view is an empty message whatever its length says.
    guard case .some(data) = view.data else:
        return {}
    var src = data.unsafe_bitcast[UInt8]()
    var n = Int(view.length)
    if view.length == WGPU_STRLEN:
        n = 0
        while src.unsafe_offset(n)[] != 0:
            n += 1
    return Span(unsafe_ptr=src, length=n)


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
    deliver(userdata1, userdata2, _AdapterResult(adapter, status))


# C typedef: WGPURequestDeviceCallback
def _on_request_device(
    status: UInt32,
    device: WGPUDeviceHandle,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    deliver(userdata1, userdata2, _DeviceResult(device, status))


# C typedef: WGPUBufferMapCallback
def _on_buffer_map(
    status: UInt32,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    deliver(userdata1, userdata2, _MapResult(status))


# C typedef: WGPUQueueWorkDoneCallback
def _on_queue_work_done(
    status: UInt32,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    deliver(userdata1, userdata2, _WorkDoneResult(status))


# C typedef: WGPUPopErrorScopeCallback
def _on_pop_error_scope(
    status: UInt32,
    type: UInt32,
    message: WGPUStringView,
    userdata1: COpaquePtr,
    userdata2: COpaquePtr,
) abi("C"):
    var text = _view_bytes(message)
    var copy: COpaquePtr = None
    if len(text) > 0:
        var dst = raw_alloc[UInt8](len(text))
        Span(unsafe_ptr=dst, length=len(text)).copy_from(text)
        copy = dst.unsafe_bitcast[NoneType]()
    deliver(userdata1, userdata2, _PopErrorResult(status, type, copy, UInt(len(text))))


# C typedef: WGPULogCallback
def _on_log(level: UInt32, message: WGPUStringView, userdata: COpaquePtr) abi("C"):
    # Copied before the queue is locked: wgpu-native reuses the text once this returns.
    var copy = LogMessage(level, String(from_utf8_lossy=_view_bytes(message)))
    userdata.value().unsafe_bitcast[LogQueue]()[].push(copy^)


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


def log_callback() -> COpaquePtr:
    return c_fn_ptr(_on_log)
