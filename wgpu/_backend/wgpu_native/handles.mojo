"""wgpu._backend.wgpu_native.handles - one type per kind of webgpu.h handle."""

from wgpu._backend.wgpu_native.cptr import COpaquePtr


struct Handle[kind: StaticString](RegisterPassable, ImplicitlyCopyable, Boolable):
    """A `WGPU<kind>` of webgpu.h: an opaque pointer that may be NULL.

    Same size and C ABI as the pointer, so it is what the loader passes to C.
    Two kinds are two types: a texture handle where a buffer handle belongs is
    a compile error (tests/compile_fail/mixed_handles.mojo). `None` is NULL;
    `if handle:` asks whether it is not.
    """

    var raw: COpaquePtr

    @implicit
    def __init__(out self, null: type_of(None)):
        self.raw = None

    def __init__(out self, *, raw: COpaquePtr):
        """A handle from outside this binding; nothing checks its kind."""
        self.raw = raw

    @staticmethod
    def null() -> Self:
        return Self(None)

    def __bool__(self) -> Bool:
        return Bool(self.raw)


comptime AdapterHandle = Handle["Adapter"]
comptime BindGroupHandle = Handle["BindGroup"]
comptime BindGroupLayoutHandle = Handle["BindGroupLayout"]
comptime BufferHandle = Handle["Buffer"]
comptime CommandBufferHandle = Handle["CommandBuffer"]
comptime CommandEncoderHandle = Handle["CommandEncoder"]
comptime ComputePassEncoderHandle = Handle["ComputePassEncoder"]
comptime ComputePipelineHandle = Handle["ComputePipeline"]
comptime DeviceHandle = Handle["Device"]
comptime ExternalTextureHandle = Handle["ExternalTexture"]
comptime InstanceHandle = Handle["Instance"]
comptime PipelineLayoutHandle = Handle["PipelineLayout"]
comptime QuerySetHandle = Handle["QuerySet"]
comptime QueueHandle = Handle["Queue"]
comptime RenderBundleHandle = Handle["RenderBundle"]
comptime RenderBundleEncoderHandle = Handle["RenderBundleEncoder"]
comptime RenderPassEncoderHandle = Handle["RenderPassEncoder"]
comptime RenderPipelineHandle = Handle["RenderPipeline"]
comptime SamplerHandle = Handle["Sampler"]
comptime ShaderModuleHandle = Handle["ShaderModule"]
comptime SurfaceHandle = Handle["Surface"]
comptime TextureHandle = Handle["Texture"]
comptime TextureViewHandle = Handle["TextureView"]
