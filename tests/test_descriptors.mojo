"""BGL fills the one sub-struct its Binding names and leaves the others zero (no GPU)."""

from std.testing import assert_equal, assert_false, assert_true
from wgpu import (
    BGL, Binding, SamplerBinding, StorageAccess, TextureSample,
    WGPUBindGroupLayoutEntry, WGPUBufferBindingType, WGPUBufferUsage, WGPUMapMode,
    WGPUSamplerBindingType, WGPUShaderStage, WGPUStorageTextureAccess,
    WGPUTextureFormat, WGPUTextureSampleType, WGPUTextureViewDimension,
)


def words(e: WGPUBindGroupLayoutEntry) -> List[UInt64]:
    """Every field that is not a chain pointer, in order."""
    return [
        UInt64(e.binding), e.visibility, UInt64(e.binding_array_size),
        UInt64(e.buffer.type), UInt64(e.buffer.has_dynamic_offset), e.buffer.min_binding_size,
        UInt64(e.sampler.type),
        UInt64(e.texture.sample_type), UInt64(e.texture.view_dimension), UInt64(e.texture.multisampled),
        UInt64(e.storage_texture.access), UInt64(e.storage_texture.format), UInt64(e.storage_texture.view_dimension),
    ]


def expect(e: WGPUBindGroupLayoutEntry, want: List[UInt64], label: String) raises:
    var got = words(e)
    assert_equal(len(got), len(want))
    for i in range(len(want)):
        assert_equal(got[i], want[i], String(label, " field ", i))


def test_buffers() raises:
    var top = UInt64.max
    expect(BGL.buffer_uniform(0), [0, 3, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0], "uniform")
    expect(BGL.buffer_uniform(UInt32.max, WGPUShaderStage.NONE, top), [UInt64(UInt32.max), 0, 0, 2, 0, top, 0, 0, 0, 0, 0, 0, 0], "uniform, extremes")
    expect(BGL.buffer_storage(1), [1, 4, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0], "storage")
    expect(BGL.buffer_storage(1, read_only=True, min_binding_size=16), [1, 4, 0, 4, 0, 16, 0, 0, 0, 0, 0, 0, 0], "read only")


def test_samplers() raises:
    var kinds: List[SamplerBinding] = [.filtering, .non_filtering, .comparison]
    var codes: List[UInt32] = [WGPUSamplerBindingType.Filtering, WGPUSamplerBindingType.NonFiltering, WGPUSamplerBindingType.Comparison]
    for i in range(len(kinds)):
        expect(BGL.sampler(2, kind=kinds[i]), [2, 2, 0, 0, 0, 0, UInt64(codes[i]), 0, 0, 0, 0, 0, 0], String("sampler ", i))


def test_textures() raises:
    var d2 = UInt64(WGPUTextureViewDimension.D2)
    var kinds: List[TextureSample] = [.float, .unfilterable_float, .depth, .sint, .uint]
    var codes: List[UInt32] = [
        WGPUTextureSampleType.Float, WGPUTextureSampleType.UnfilterableFloat, WGPUTextureSampleType.Depth,
        WGPUTextureSampleType.Sint, WGPUTextureSampleType.Uint,
    ]
    for i in range(len(kinds)):
        expect(BGL.texture_2d(3, sample=kinds[i], multisampled=True), [3, 2, 0, 0, 0, 0, 0, UInt64(codes[i]), d2, 1, 0, 0, 0], String("texture ", i))
    expect(BGL.texture_depth_2d(3), words(BGL.texture_2d(3, sample=.depth)), "depth")
    var cube = UInt64(WGPUTextureViewDimension.Cube)
    expect(BGL.entry(4, WGPUShaderStage.VERTEX, .texture(.float, WGPUTextureViewDimension.Cube, False)), [4, 1, 0, 0, 0, 0, 0, 2, cube, 0, 0, 0, 0], "cube")


def test_storage_textures() raises:
    var d2 = UInt64(WGPUTextureViewDimension.D2)
    var format = WGPUTextureFormat.RGBA8Unorm
    var kinds: List[StorageAccess] = [.write_only, .read_only, .read_write]
    var codes: List[UInt32] = [WGPUStorageTextureAccess.WriteOnly, WGPUStorageTextureAccess.ReadOnly, WGPUStorageTextureAccess.ReadWrite]
    for i in range(len(kinds)):
        expect(BGL.storage_texture_2d(5, format, access=kinds[i]), [5, 4, 0, 0, 0, 0, 0, 0, 0, 0, UInt64(codes[i]), UInt64(format), d2], String("storage texture ", i))


def test_flag_operators() raises:
    var read = WGPUMapMode.READ
    assert_equal((~read).value, UInt64.max - 1)
    assert_equal((~~read).value, UInt64(1))
    assert_true((~read & read) == WGPUMapMode.NONE)
    assert_true(~read != read)
    var all = WGPUBufferUsage(UInt64.max)
    assert_true(all.contains(WGPUBufferUsage.QUERY_RESOLVE | WGPUBufferUsage.MAP_READ))
    assert_false((WGPUBufferUsage.VERTEX | WGPUBufferUsage.INDEX).contains(WGPUBufferUsage.VERTEX | WGPUBufferUsage.UNIFORM))
    assert_true(WGPUBufferUsage.NONE.contains(WGPUBufferUsage.NONE))


def main() raises:
    test_buffers()
    print("  PASS: test_buffers")
    test_samplers()
    print("  PASS: test_samplers")
    test_textures()
    print("  PASS: test_textures")
    test_storage_textures()
    print("  PASS: test_storage_textures")
    test_flag_operators()
    print("  PASS: test_flag_operators")
