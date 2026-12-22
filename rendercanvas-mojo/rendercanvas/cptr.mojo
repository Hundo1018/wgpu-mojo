"""Rendercanvas.cptr — C pointers that may be null (`None` is NULL; same size and C ABI as a pointer)."""

from std.memory import alloc, Layout

comptime CPtr[T: AnyType] = Optional[Pointer[T, MutUnsafeUntrackedOrigin]]
"""`T*` in C: a pointer that may be null."""

comptime COpaquePtr = CPtr[NoneType]
"""`void*` or an opaque handle in C: may be null."""


def raw_alloc[T: AnyType](count: Int) -> Pointer[T, MutUnsafeUntrackedOrigin]:
    """Heap storage for `count` values that the caller must `unsafe_free()`."""
    var allocation = alloc(Layout[T](length=count))
    return allocation^.unsafe_leak()
