"""One type per kind of handle: NULL, truth, size, and wrapping a pointer from outside."""

from std.sys import size_of
from std.testing import assert_equal, assert_false, assert_true
from wgpu._backend.wgpu_native.cptr import COpaquePtr
from wgpu._backend.wgpu_native.handles import (
    BufferHandle,
    CommandBufferHandle,
    TextureHandle,
)


def is_null(texture: TextureHandle) -> Bool:
    return not texture


def test_none_is_null() raises:
    assert_true(not BufferHandle.null())
    assert_true(is_null(None))
    var texture: TextureHandle = None
    assert_true(not texture)
    texture = None
    assert_true(is_null(texture))


def test_wrap_raw_pointer() raises:
    var x = 7
    var address = Pointer(to=x).unsafe_bitcast[NoneType]()
    var cmd = CommandBufferHandle(raw=rebind[Pointer[NoneType, MutUnsafeUntrackedOrigin]](address))
    assert_true(cmd)
    var copy = cmd
    assert_equal(Int(copy.raw.value()), Int(address))
    assert_false(CommandBufferHandle(raw=None))
    _ = x


def test_size_is_one_pointer() raises:
    assert_equal(size_of[BufferHandle](), size_of[COpaquePtr]())
    assert_equal(size_of[BufferHandle](), 8)


def main() raises:
    test_none_is_null()
    print("  PASS: test_none_is_null")
    test_wrap_raw_pointer()
    print("  PASS: test_wrap_raw_pointer")
    test_size_is_one_pointer()
    print("  PASS: test_size_is_one_pointer")
