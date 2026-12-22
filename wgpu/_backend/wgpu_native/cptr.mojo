"""wgpu._backend.wgpu_native.cptr — C pointers that may be null.

A Mojo `Pointer` cannot be null: since Mojo 1.3 building one from address 0
aborts. `Optional[Pointer]` stores `None` as the null address, so it has the
size and the C ABI of a plain pointer (checked by tests/test_callback_abi.mojo
and `pixi run check-struct-layout`). Every pointer that webgpu.h can hand over
or accept as NULL has one of these types; pass `None` for NULL.
"""

comptime CPtr[T: AnyType] = Optional[Pointer[T, MutUnsafeUntrackedOrigin]]
"""`T*` in C: a pointer that may be null."""

comptime COpaquePtr = CPtr[NoneType]
"""`void*` or an opaque handle in C: may be null."""
