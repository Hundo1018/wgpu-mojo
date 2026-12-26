"""wgpu._backend.wgpu_native.alloc_guard - scoped heap allocation helper for FFI structs."""

from std.memory import alloc, Layout


struct AllocGuard[T: AnyType](Movable):
    """Owns an `alloc[T](count)` allocation and frees it on scope exit.

    Use it only as a `with` block. There is deliberately no pointer getter:
    a bare guard whose last use is reading its pointer is destroyed right
    there by ASAP destruction, before the FFI call that needed the memory
    (that was the v0.3.0 "Unsupported Surface" panic in surface.mojo).
    """

    var _ptr: Pointer[Self.T, MutUnsafeUntrackedOrigin]
    var _is_live: Bool

    def __init__(out self, count: Int):
        # `alloc(Layout[T](length=n))` yields an `Allocation`, a linear type
        # whose pointer carries the allocation's own origin. `unsafe_leak()`
        # hands over the raw pointer and the responsibility for freeing it,
        # which is exactly what this guard exists to hold.
        var allocation = alloc(Layout[Self.T](length=count))
        self._ptr = allocation^.unsafe_leak()
        self._is_live = True

    def __init__(out self, *, deinit move: Self):
        self._ptr = move._ptr
        self._is_live = move._is_live

    def __deinit__(deinit self):
        if self._is_live:
            self._ptr.unsafe_free()

    def __enter__(mut self) -> Pointer[Self.T, MutUnsafeUntrackedOrigin]:
        return self._ptr

    def __exit__(mut self):
        if self._is_live:
            self._ptr.unsafe_free()
            self._ptr = Pointer[Self.T, MutUnsafeUntrackedOrigin].unsafe_dangling()
            self._is_live = False


def raw_alloc[T: AnyType](count: Int) -> Pointer[T, MutUnsafeUntrackedOrigin]:
    """`alloc[T](count)`'s replacement: heap storage the caller must free.

    One value for one call needs no heap: loader methods take a pointer of any
    origin, so write `Pointer(to=value)` (#45). This is for storage that must
    outlive the function, or an array whose address goes into a C struct.

    `alloc(Layout[T](length=n))` returns an `Allocation`, a linear type;
    `unsafe_leak()` hands over the raw pointer and the duty to free it.

    The caller calls `unsafe_free()`. Where a scope-bound lifetime is wanted, use
    `AllocGuard` instead — it frees for you.
    """
    var allocation = alloc(Layout[T](length=count))
    return allocation^.unsafe_leak()


def untracked[T: AnyType](ref value: T) -> Pointer[T, MutUnsafeUntrackedOrigin]:
    """The address of `value`, for a pointer field of a C struct.

    Such a field has no origin, so nothing tells Mojo that the C call reads
    `value` through it: a local must be used again after the call (`_ = value`),
    or its memory is reused before wgpu reads it (measured: wrong 1000 times
    in 1000). A pointer passed to a loader method itself needs neither: write
    `Pointer(to=value)`, whose origin keeps `value` alive.
    """
    return Pointer(to=value).unsafe_mut_cast[True]().unsafe_origin_cast[MutUnsafeUntrackedOrigin]()
