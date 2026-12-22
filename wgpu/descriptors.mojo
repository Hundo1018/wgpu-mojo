"""
Builder helpers that eliminate null-field boilerplate.

Replace verbose WGPUBindGroupLayoutEntry construction with named factories:

    # Before (7 parameters with null-filled sub-structs):
    WGPUBindGroupLayoutEntry(
        None, binding, WGPUShaderStage.COMPUTE.value, UInt32(0),
        WGPUBufferBindingLayout(None, WGPUBufferBindingType.Storage, UInt32(0), UInt64(0)),
        WGPUSamplerBindingLayout(None, UInt32(0)),
        WGPUTextureBindingLayout(None, UInt32(0), UInt32(0), UInt32(0)),
        WGPUStorageTextureBindingLayout(None, UInt32(0), UInt32(0), UInt32(0)),
    )

    # After (one readable call):
    BGL.buffer_storage(binding=0, visibility=ShaderStage.COMPUTE)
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
    WGPUStorageTextureAccess, WGPUTextureFormat, WGPUTextureViewDimension,
    WGPUShaderStage,
)


# ---------------------------------------------------------------------------
# Null sub-structs — used internally to fill unused binding slots
# ---------------------------------------------------------------------------

def _null_buffer_layout() -> WGPUBufferBindingLayout:
    return WGPUBufferBindingLayout(None, UInt32(0), UInt32(0), UInt64(0))

def _null_sampler_layout() -> WGPUSamplerBindingLayout:
    return WGPUSamplerBindingLayout(None, UInt32(0))

def _null_texture_layout() -> WGPUTextureBindingLayout:
    return WGPUTextureBindingLayout(None, UInt32(0), UInt32(0), UInt32(0))

def _null_storage_texture_layout() -> WGPUStorageTextureBindingLayout:
    return WGPUStorageTextureBindingLayout(None, UInt32(0), UInt32(0), UInt32(0))


# ---------------------------------------------------------------------------
# BGL — BindGroupLayoutEntry builder
# ---------------------------------------------------------------------------

struct BGL:
    """
    Factory methods for WGPUBindGroupLayoutEntry.

    Each method fills ONLY the relevant sub-struct; all others are zeroed.
    No more None / UInt32(0) boilerplate.
    """

    @staticmethod
    def buffer_uniform(
        binding: UInt32,
        visibility: UInt64 = WGPUShaderStage.VERTEX.value | WGPUShaderStage.FRAGMENT.value,
        min_binding_size: UInt64 = 0,
    ) -> WGPUBindGroupLayoutEntry:
        return WGPUBindGroupLayoutEntry(
            None, binding, visibility, UInt32(0),
            WGPUBufferBindingLayout(
                None, WGPUBufferBindingType.Uniform, UInt32(0), min_binding_size
            ),
            _null_sampler_layout(), _null_texture_layout(), _null_storage_texture_layout(),
        )

    @staticmethod
    def buffer_storage(
        binding: UInt32,
        visibility: UInt64 = WGPUShaderStage.COMPUTE.value,
        read_only: Bool = False,
        min_binding_size: UInt64 = 0,
    ) -> WGPUBindGroupLayoutEntry:
        var buf_type = WGPUBufferBindingType.ReadOnlyStorage if read_only else WGPUBufferBindingType.Storage
        return WGPUBindGroupLayoutEntry(
            None, binding, visibility, UInt32(0),
            WGPUBufferBindingLayout(None, buf_type, UInt32(0), min_binding_size),
            _null_sampler_layout(), _null_texture_layout(), _null_storage_texture_layout(),
        )

    @staticmethod
    def sampler(
        binding: UInt32,
        visibility: UInt64 = WGPUShaderStage.FRAGMENT.value,
        sampler_type: UInt32 = WGPUSamplerBindingType.Filtering,
    ) -> WGPUBindGroupLayoutEntry:
        return WGPUBindGroupLayoutEntry(
            None, binding, visibility, UInt32(0),
            _null_buffer_layout(),
            WGPUSamplerBindingLayout(None, sampler_type),
            _null_texture_layout(), _null_storage_texture_layout(),
        )

    @staticmethod
    def texture_2d(
        binding: UInt32,
        visibility: UInt64 = WGPUShaderStage.FRAGMENT.value,
        sample_type: UInt32 = WGPUTextureSampleType.Float,
        multisampled: Bool = False,
    ) -> WGPUBindGroupLayoutEntry:
        return WGPUBindGroupLayoutEntry(
            None, binding, visibility, UInt32(0),
            _null_buffer_layout(), _null_sampler_layout(),
            WGPUTextureBindingLayout(
                None, sample_type,
                WGPUTextureViewDimension.D2,
                UInt32(1) if multisampled else UInt32(0),
            ),
            _null_storage_texture_layout(),
        )

    @staticmethod
    def storage_texture_2d(
        binding: UInt32,
        format: UInt32,
        visibility: UInt64 = WGPUShaderStage.COMPUTE.value,
        access: UInt32 = WGPUStorageTextureAccess.WriteOnly,
    ) -> WGPUBindGroupLayoutEntry:
        return WGPUBindGroupLayoutEntry(
            None, binding, visibility, UInt32(0),
            _null_buffer_layout(), _null_sampler_layout(), _null_texture_layout(),
            WGPUStorageTextureBindingLayout(
                None, access, format, WGPUTextureViewDimension.D2
            ),
        )

    @staticmethod
    def texture_depth_2d(
        binding: UInt32,
        visibility: UInt64 = WGPUShaderStage.FRAGMENT.value,
    ) -> WGPUBindGroupLayoutEntry:
        return WGPUBindGroupLayoutEntry(
            None, binding, visibility, UInt32(0),
            _null_buffer_layout(), _null_sampler_layout(),
            WGPUTextureBindingLayout(
                None, WGPUTextureSampleType.Depth,
                WGPUTextureViewDimension.D2, UInt32(0),
            ),
            _null_storage_texture_layout(),
        )
