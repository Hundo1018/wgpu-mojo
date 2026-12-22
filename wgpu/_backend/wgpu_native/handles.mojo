"""wgpu._backend.wgpu_native.handles - strongly typed handle wrappers (newtype pattern)."""

from wgpu._backend.wgpu_native.cptr import COpaquePtr


@fieldwise_init
struct AdapterHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> AdapterHandle:
        return AdapterHandle(None)


@fieldwise_init
struct DeviceHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> DeviceHandle:
        return DeviceHandle(None)


@fieldwise_init
struct QueueHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> QueueHandle:
        return QueueHandle(None)


@fieldwise_init
struct BufferHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> BufferHandle:
        return BufferHandle(None)


@fieldwise_init
struct TextureHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> TextureHandle:
        return TextureHandle(None)


@fieldwise_init
struct TextureViewHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> TextureViewHandle:
        return TextureViewHandle(None)


@fieldwise_init
struct SamplerHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> SamplerHandle:
        return SamplerHandle(None)


@fieldwise_init
struct ShaderModuleHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> ShaderModuleHandle:
        return ShaderModuleHandle(None)


@fieldwise_init
struct BindGroupLayoutHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> BindGroupLayoutHandle:
        return BindGroupLayoutHandle(None)


@fieldwise_init
struct BindGroupHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> BindGroupHandle:
        return BindGroupHandle(None)


@fieldwise_init
struct PipelineLayoutHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> PipelineLayoutHandle:
        return PipelineLayoutHandle(None)


@fieldwise_init
struct ComputePipelineHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> ComputePipelineHandle:
        return ComputePipelineHandle(None)


@fieldwise_init
struct RenderPipelineHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> RenderPipelineHandle:
        return RenderPipelineHandle(None)


@fieldwise_init
struct CommandEncoderHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> CommandEncoderHandle:
        return CommandEncoderHandle(None)


@fieldwise_init
struct CommandBufferHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> CommandBufferHandle:
        return CommandBufferHandle(None)


@fieldwise_init
struct QuerySetHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> QuerySetHandle:
        return QuerySetHandle(None)


@fieldwise_init
struct SurfaceHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> SurfaceHandle:
        return SurfaceHandle(None)


@fieldwise_init
struct InstanceHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> InstanceHandle:
        return InstanceHandle(None)


@fieldwise_init
struct ComputePassEncoderHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> ComputePassEncoderHandle:
        return ComputePassEncoderHandle(None)


@fieldwise_init
struct RenderPassEncoderHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> RenderPassEncoderHandle:
        return RenderPassEncoderHandle(None)


@fieldwise_init
struct RenderBundleHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> RenderBundleHandle:
        return RenderBundleHandle(None)


@fieldwise_init
struct RenderBundleEncoderHandle(RegisterPassable, ImplicitlyCopyable):
    var raw: COpaquePtr

    @staticmethod
    def null() -> RenderBundleEncoderHandle:
        return RenderBundleEncoderHandle(None)
