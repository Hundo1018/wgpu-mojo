"""Tests/test_public_surface.mojo: what a consumer may import from the top-level `wgpu` package.

ludens-engine reached into `wgpu._ffi` and `wgpu._backend` for these names. They are now exported from `wgpu`, and
this test imports them only from there, so removing one from the public surface fails here."""

from std.sys import size_of
from std.testing import assert_equal, assert_true
from wgpu import (
    CPtr, COpaquePtr, raw_alloc,
    WGPUTextureHandle, WGPUPassTimestampWrites,
    WGPUTextureFormat, WGPUTextureUsage, WGPUTextureAspect,
    WGPUStringView, str_to_sv, WGPUOrigin3D, WGPUColor,
    WGPUBlendComponent, WGPUBlendState, WGPUConstantEntry, WGPUColorTargetState,
    WGPUDepthStencilState, WGPUFragmentState, WGPUMultisampleState, WGPUPrimitiveState,
    WGPURenderPassColorAttachment, WGPURenderPassDepthStencilAttachment, WGPURenderPassDescriptor,
    WGPURenderPipelineDescriptor, WGPUStencilFaceState, WGPUVertexAttribute, WGPUVertexBufferLayout,
    WGPUVertexState, WGPUTextureViewDescriptor,
)


def test_null_pointers() raises:
    var o: COpaquePtr = None
    assert_true(not o)
    var p: CPtr[Int] = None
    assert_true(not p)
    # What C reads must be the null address in exactly one word.
    assert_equal(size_of[COpaquePtr](), size_of[Int]())
    assert_equal(Pointer(to=p).unsafe_bitcast[Int]()[], 0)
    var x = 7
    p = Pointer(to=x).unsafe_origin_cast[MutUnsafeUntrackedOrigin]()
    assert_equal(Pointer(to=p).unsafe_bitcast[Int]()[], Int(p.value()))
    assert_equal(p.value()[], 7)


def test_raw_alloc() raises:
    var p = raw_alloc[Int](4)
    for i in range(4):
        p.unsafe_offset(i)[] = i * 11
    assert_equal(p.unsafe_offset(3)[], 33)
    p.unsafe_free()


def test_string_view() raises:
    var s = String("hello")
    var sv = str_to_sv(s)
    assert_equal(Int(sv.length), 5)


def test_texture_enums() raises:
    var both = WGPUTextureUsage.RENDER_ATTACHMENT | WGPUTextureUsage.TEXTURE_BINDING
    assert_true(both.contains(WGPUTextureUsage.RENDER_ATTACHMENT))
    assert_true(both.contains(WGPUTextureUsage.TEXTURE_BINDING))


def main() raises:
    test_null_pointers()
    print("  PASS: test_null_pointers")
    test_raw_alloc()
    print("  PASS: test_raw_alloc")
    test_string_view()
    print("  PASS: test_string_view")
    test_texture_enums()
    print("  PASS: test_texture_enums")
    print("test_public_surface: ALL PASSED")
