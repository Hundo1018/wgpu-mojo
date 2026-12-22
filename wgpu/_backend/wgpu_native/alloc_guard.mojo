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
        # `alloc(Layout[T](length=n))` yields an `Allocation`, which is a linear
        # type the FFI layer cannot pass: its pointer carries the allocation's
        # own origin and will not convert to MutUnsafeUntrackedOrigin, which every
        # loader signature uses. `unsafe_leak()` hands over the raw pointer and
        # the responsibility for freeing it — which is exactly what this guard
        # exists to hold. Keeping that bridge here means no other file has to
        # touch the Layout API.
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

    The bare `alloc[T](count)` is deprecated in favour of
    `alloc(Layout[T](length=n))`, but that returns an `Allocation` — a linear
    type whose pointer carries the allocation's own origin and will not convert
    to the MutUnsafeUntrackedOrigin every loader signature uses. `unsafe_leak()`
    hands over the raw pointer and the duty to free it.

    Ownership is therefore unchanged from the old `alloc`: the caller still
    calls `unsafe_free()`. Where a scope-bound lifetime is wanted, use
    `AllocGuard` instead — it frees for you.
    """
    var allocation = alloc(Layout[T](length=count))
    return allocation^.unsafe_leak()
