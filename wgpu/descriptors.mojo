"""
Bind group layout entries without null-field boilerplate.

A WGPUBindGroupLayoutEntry has one sub-struct per kind of resource, of which
exactly one is filled. `Binding` says which one and holds its settings;
`BGL.entry` fills the C struct, the only place that knows the unused ones.

    BGL.buffer_storage(0, WGPUShaderStage.COMPUTE)
    BGL.entry(3, WGPUShaderStage.COMPUTE, .texture(.uint, WGPUTextureViewDimension.D3, False))
"""

from wgpu._backend.wgpu_native.structs import (
    WGPUBindGroupLayoutEntry,
    WGPUBufferBindingLayout,
    WGPUSamplerBindingLayout,
    WGPUTextureBindingLayout,
    WGPUStorageTextureBindingLayout,
)
from wgpu._backend.wgpu_native.types import (
    WGPUBufferBindingType, WGPUSamplerBindingType, WGPUTextureSampleType,
    WGPUStorageTextureAccess, WGPUTextureViewDimension, WGPUShaderStage,
)


enum SamplerBinding(ImplicitlyCopyable, Equatable):
    """How a shader may use a sampler."""

    case filtering
    case non_filtering
    case comparison

    def code(self) -> UInt32:
        """The WGPUSamplerBindingType."""
        match self:
            case .filtering:
                return WGPUSamplerBindingType.Filtering
            case .non_filtering:
                return WGPUSamplerBindingType.NonFiltering
            case .comparison:
                return WGPUSamplerBindingType.Comparison


enum TextureSample(ImplicitlyCopyable, Equatable):
    """What a shader reads from a sampled texture."""

    case float
    case unfilterable_float
    case depth
    case sint
    case uint

    def code(self) -> UInt32:
        """The WGPUTextureSampleType."""
        match self:
            case .float:
                return WGPUTextureSampleType.Float
            case .unfilterable_float:
                return WGPUTextureSampleType.UnfilterableFloat
            case .depth:
                return WGPUTextureSampleType.Depth
            case .sint:
                return WGPUTextureSampleType.Sint
            case .uint:
                return WGPUTextureSampleType.Uint


enum StorageAccess(ImplicitlyCopyable, Equatable):
    """What a shader may do with a storage texture."""

    case write_only
    case read_only
    case read_write

    def code(self) -> UInt32:
        """The WGPUStorageTextureAccess."""
        match self:
            case .write_only:
                return WGPUStorageTextureAccess.WriteOnly
            case .read_only:
                return WGPUStorageTextureAccess.ReadOnly
            case .read_write:
                return WGPUStorageTextureAccess.ReadWrite


union Binding(ImplicitlyCopyable):
    """The resource at one binding of a bind group layout.

    Formats and view dimensions are the constants of webgpu.h
    (WGPUTextureFormat, WGPUTextureViewDimension).
    """

    case uniform_buffer(UInt64)  # smallest bound size in bytes; 0: checked at draw time
    case storage_buffer(Bool, UInt64)  # read only, smallest bound size
    case sampler(SamplerBinding)
    case texture(TextureSample, UInt32, Bool)  # view dimension, multisampled
    case storage_texture(StorageAccess, UInt32, UInt32)  # format, view dimension


struct BGL:
    """
    Factory methods for WGPUBindGroupLayoutEntry.

    `entry` takes any `Binding`; the others are the common cases by name.
    """

    @staticmethod
    def entry(binding: UInt32, visibility: WGPUShaderStage, resource: Binding) -> WGPUBindGroupLayoutEntry:
        var out = WGPUBindGroupLayoutEntry(
            None, binding, visibility.value, UInt32(0),
            WGPUBufferBindingLayout(None, UInt32(0), UInt32(0), UInt64(0)),
            WGPUSamplerBindingLayout(None, UInt32(0)),
            WGPUTextureBindingLayout(None, UInt32(0), UInt32(0), UInt32(0)),
            WGPUStorageTextureBindingLayout(None, UInt32(0), UInt32(0), UInt32(0)),
        )
        match resource:
            case .uniform_buffer(min_size):
                out.buffer = WGPUBufferBindingLayout(None, WGPUBufferBindingType.Uniform, UInt32(0), min_size)
            case .storage_buffer(read_only, min_size):
                var kind = WGPUBufferBindingType.ReadOnlyStorage if read_only else WGPUBufferBindingType.Storage
                out.buffer = WGPUBufferBindingLayout(None, kind, UInt32(0), min_size)
            case .sampler(kind):
                out.sampler = WGPUSamplerBindingLayout(None, kind.code())
            case .texture(sample, dimension, multisampled):
                out.texture = WGPUTextureBindingLayout(None, sample.code(), dimension, UInt32(Int(multisampled)))
            case .storage_texture(access, format, dimension):
                out.storage_texture = WGPUStorageTextureBindingLayout(None, access.code(), format, dimension)
        return out

    @staticmethod
    def buffer_uniform(
        binding: UInt32,
        visibility: WGPUShaderStage = WGPUShaderStage.VERTEX | WGPUShaderStage.FRAGMENT,
        min_binding_size: UInt64 = 0,
    ) -> WGPUBindGroupLayoutEntry:
        return Self.entry(binding, visibility, .uniform_buffer(min_binding_size))

    @staticmethod
    def buffer_storage(
        binding: UInt32,
        visibility: WGPUShaderStage = WGPUShaderStage.COMPUTE,
        read_only: Bool = False,
        min_binding_size: UInt64 = 0,
    ) -> WGPUBindGroupLayoutEntry:
        return Self.entry(binding, visibility, .storage_buffer(read_only, min_binding_size))

    @staticmethod
    def sampler(
        binding: UInt32,
        visibility: WGPUShaderStage = WGPUShaderStage.FRAGMENT,
        kind: SamplerBinding = .filtering,
    ) -> WGPUBindGroupLayoutEntry:
        return Self.entry(binding, visibility, .sampler(kind))

    @staticmethod
    def texture_2d(
        binding: UInt32,
        visibility: WGPUShaderStage = WGPUShaderStage.FRAGMENT,
        sample: TextureSample = .float,
        multisampled: Bool = False,
    ) -> WGPUBindGroupLayoutEntry:
        return Self.entry(binding, visibility, .texture(sample, WGPUTextureViewDimension.D2, multisampled))

    @staticmethod
    def texture_depth_2d(
        binding: UInt32,
        visibility: WGPUShaderStage = WGPUShaderStage.FRAGMENT,
    ) -> WGPUBindGroupLayoutEntry:
        return Self.entry(binding, visibility, .texture(.depth, WGPUTextureViewDimension.D2, False))

    @staticmethod
    def storage_texture_2d(
        binding: UInt32,
        format: UInt32,
        visibility: WGPUShaderStage = WGPUShaderStage.COMPUTE,
        access: StorageAccess = .write_only,
    ) -> WGPUBindGroupLayoutEntry:
        return Self.entry(binding, visibility, .storage_texture(access, format, WGPUTextureViewDimension.D2))
