"""Phase 1 strong-handle groundwork tests."""

from wgpu._backend.wgpu_native.cptr import COpaquePtr
from std.testing import assert_true, assert_false
from wgpu._backend.wgpu_native.handles import BufferHandle, TextureHandle, DeviceHandle, CommandBufferHandle


def test_null_constructors() raises:
    var b = BufferHandle.null()
    var t = TextureHandle.null()
    var d = DeviceHandle.null()
    assert_true(not b.raw)
    assert_true(not t.raw)
    assert_true(not d.raw)


def test_wrap_raw_pointer() raises:
    var raw: COpaquePtr = None
    var cmd = CommandBufferHandle(raw)
    assert_true(not cmd.raw)


def main() raises:
    test_null_constructors()
    print("  PASS: test_null_constructors")
    test_wrap_raw_pointer()
    print("  PASS: test_wrap_raw_pointer")
