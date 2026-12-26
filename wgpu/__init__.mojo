"""
Wgpu — Pure Mojo bindings for wgpu-native (WebGPU).

Quick start:
    from wgpu.instance import Instance

    var instance = Instance()
    var adapter  = instance.request_adapter()
    var device   = adapter.request_device()
    ...
"""

# Top-level entry points
from wgpu.instance import Instance
from wgpu.adapter import Adapter
from wgpu.diagnostics import set_log_level, preflight

# High-level RAII wrappers
from wgpu.device        import Device
from wgpu.buffer        import Buffer
from wgpu.texture       import Texture, TextureView
from wgpu.surface       import Surface, SurfaceFrame
from wgpu.sampler       import Sampler
from wgpu.shader        import ShaderModule
from wgpu.bind_group    import BindGroup, BindGroupLayout
from wgpu.pipeline_layout import PipelineLayout
from wgpu.pipeline      import ComputePipeline, RenderPipeline
from wgpu.command       import CommandEncoder, CommandBuffer
from wgpu.compute_pass  import ComputePassEncoder
from wgpu.render_pass   import RenderPassEncoder
from wgpu.query_set     import QuerySet
from wgpu.rendercanvas  import RenderCanvas

# One type per kind of handle; WGPU<Kind>Handle is the same type
from wgpu._backend.wgpu_native.handles import (
    Handle, AdapterHandle, DeviceHandle, QueueHandle, BufferHandle,
    TextureHandle, TextureViewHandle, SamplerHandle, ShaderModuleHandle,
    BindGroupLayoutHandle, BindGroupHandle, PipelineLayoutHandle,
    ComputePipelineHandle, RenderPipelineHandle,
    CommandEncoderHandle, CommandBufferHandle,
    QuerySetHandle, SurfaceHandle,
    InstanceHandle, ComputePassEncoderHandle, RenderPassEncoderHandle,
)

# Low-level types (for users who need raw descriptors)
from wgpu._backend.wgpu_native.types import (
    WGPUAdapterType, WGPUAddressMode, WGPUBackendType,
    WGPUBlendFactor, WGPUBlendOperation, WGPUBufferBindingType,
    WGPUCallbackMode, WGPUCompareFunction, WGPUCullMode,
    WGPUFeatureName, WGPUFilterMode, WGPUFrontFace, WGPUIndexFormat,
    WGPULoadOp, WGPUMapAsyncStatus, WGPUMipmapFilterMode,
    WGPUPresentMode, WGPUPrimitiveTopology, WGPUQueryType,
    WGPURequestAdapterStatus, WGPURequestDeviceStatus,
    WGPUSamplerBindingType, WGPUStatus,
    WGPUSType,
    WGPUStorageTextureAccess, WGPUStoreOp,
    WGPUTextureAspect, WGPUTextureDimension,
    WGPUTextureFormat, WGPUTextureSampleType, WGPUTextureViewDimension,
    WGPUVertexFormat, WGPUVertexStepMode,
    WGPUBufferUsage, WGPUColorWriteMask, WGPUMapMode, WGPUShaderStage, WGPUTextureUsage,
    WGPU_WHOLE_SIZE, WGPU_LIMIT_U32_UNDEFINED, WGPU_LIMIT_U64_UNDEFINED,
)
from wgpu._backend.wgpu_native.structs import (
    WGPUStringView, str_to_sv,
    WGPUExtent3D, WGPUOrigin3D, WGPUColor,
    WGPUBlendComponent, WGPUBlendState,
    WGPULimits, wgpu_limits_default,
    WGPUBindGroupEntry, WGPUBindGroupLayoutEntry,
    WGPUBindGroupDescriptor, WGPUBindGroupLayoutDescriptor,
    WGPUBufferBindingLayout, WGPUSamplerBindingLayout,
    WGPUTextureBindingLayout, WGPUStorageTextureBindingLayout,
    WGPUConstantEntry,
    WGPUComputeState, WGPUComputePipelineDescriptor,
    WGPUVertexAttribute, WGPUVertexBufferLayout, WGPUVertexState,
    WGPUMultisampleState, WGPUPrimitiveState,
    WGPUStencilFaceState, WGPUDepthStencilState,
    WGPUColorTargetState, WGPUFragmentState,
    WGPURenderPassColorAttachment, WGPURenderPassDepthStencilAttachment,
    WGPURenderPassDescriptor, WGPURenderPipelineDescriptor,
    WGPUTextureDescriptor, WGPUTextureViewDescriptor,
    WGPUSamplerDescriptor,
    WGPUSurfaceDescriptor, WGPUSurfaceCapabilities, WGPUSurfaceConfiguration,
    WGPUSurfaceTexture,
    WGPUSurfaceSourceWaylandSurface, WGPUSurfaceSourceXlibWindow,
    WGPUTexelCopyBufferLayout, WGPUTexelCopyBufferInfo, WGPUTexelCopyTextureInfo,
    WGPUAdapterInfo,
)

# Helpers a consumer needs to fill raw descriptors (they were reachable only through the private `_ffi` /
# `_backend` paths, which ludens-engine imported at 76 places): nullable pointers, storage for descriptor
# arrays, the texture handle, and the timestamp-writes descriptor.
from wgpu._backend.wgpu_native.alloc_guard import raw_alloc, untracked
from wgpu._backend.wgpu_native.cptr import CPtr, COpaquePtr
from wgpu._backend.wgpu_native.types import WGPUTextureHandle
from wgpu._backend.wgpu_native.structs import WGPUPassTimestampWrites

# New Layer 3 high-level API
from wgpu.gpu         import GPU, WgpuComputeProgram
from wgpu.descriptors import BGL, Binding, SamplerBinding, StorageAccess, TextureSample

# Safe core types (Layer 2 additions)
from wgpu._core.session import Session
from wgpu._core.wgpu_native.buffer import MappedBuffer

# API discovery (works from a compiled package without source access)
from wgpu.api_index import api_index
