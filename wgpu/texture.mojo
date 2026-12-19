"""
Texture and TextureView RAII wrappers.
"""

from std.memory import OpaquePointer
from std.memory import ArcPointer
from wgpu._backend.wgpu_native.loader import WGPULib
from wgpu._backend.wgpu_native.nulls import null_opaque, null_ptr, null_any_ptr
from wgpu._backend.wgpu_native.types import WGPUTextureHandle, WGPUTextureViewHandle
from wgpu._backend.wgpu_native.structs import WGPUTextureViewDescriptor, WGPUStringView, str_to_sv
from wgpu._backend.wgpu_native.handles import TextureHandle, TextureViewHandle


struct TextureView(Movable, Boolable):
    """RAII wrapper around a WGPUTextureView."""

    var _lib:    ArcPointer[WGPULib]
    var _handle: WGPUTextureViewHandle

    def __init__(out self, lib: ArcPointer[WGPULib], handle: WGPUTextureViewHandle):
        self._lib    = lib
        self._handle = handle

    def __init__(out self, *, deinit move: Self):
        self._lib    = move._lib^
        self._handle = move._handle

    def __deinit__(deinit self):
        self._lib[].texture_view_release(self._handle)

    def clone(self) -> Self:
        """Share ownership of this GPU object via `wgpuTextureViewAddRef`.

        A refcount bump, not a GPU-side copy: both wrappers refer to the same
        object and each releases on drop, so it survives until the last one
        goes away.
        """
        self._lib[].texture_view_add_ref(self._handle)
        return Self(self._lib, self._handle)

    def handle(self) -> TextureViewHandle:
        return TextureViewHandle(self._handle)

    def __bool__(self) -> Bool:
        return Int(self._handle) != 0

struct Texture(Movable, Boolable):
    """RAII wrapper around a WGPUTexture."""

    var _lib:    ArcPointer[WGPULib]
    var _handle: WGPUTextureHandle

    def __init__(out self, lib: ArcPointer[WGPULib], handle: WGPUTextureHandle):
        self._lib    = lib
        self._handle = handle

    def __init__(out self, *, deinit move: Self):
        self._lib    = move._lib^
        self._handle = move._handle

    def __deinit__(deinit self):
        self._lib[].texture_release(self._handle)

    def native_metal_texture(self) -> OpaquePointer[MutUntrackedOrigin]:
        """Underlying `MTLTexture`, or null on non-Metal backends."""
        return self._lib[].texture_get_native_metal_texture(self._handle)

    def clone(self) -> Self:
        """Share ownership of this GPU object via `wgpuTextureAddRef`.

        A refcount bump, not a GPU-side copy: both wrappers refer to the same
        object and each releases on drop, so it survives until the last one
        goes away.
        """
        self._lib[].texture_add_ref(self._handle)
        return Self(self._lib, self._handle)

    def handle(self) -> TextureHandle:
        return TextureHandle(self._handle)

    def __bool__(self) -> Bool:
        return Int(self._handle) != 0

    def width(self) -> UInt32:
        return self._lib[].texture_get_width(self._handle)

    def height(self) -> UInt32:
        return self._lib[].texture_get_height(self._handle)

    def depth_or_array_layers(self) -> UInt32:
        return self._lib[].texture_get_depth_or_array_layers(self._handle)

    def format(self) -> UInt32:
        return self._lib[].texture_get_format(self._handle)

    def dimension(self) -> UInt32:
        return self._lib[].texture_get_dimension(self._handle)

    def mip_level_count(self) -> UInt32:
        return self._lib[].texture_get_mip_level_count(self._handle)

    def sample_count(self) -> UInt32:
        return self._lib[].texture_get_sample_count(self._handle)

    def create_view_default(self) raises -> TextureView:
        var h = self._lib[].texture_create_view(
            self._handle,
            null_ptr[WGPUTextureViewDescriptor](),
        )
        return TextureView(self._lib, h)

    def create_view(
        self,
        desc: Pointer[WGPUTextureViewDescriptor, MutUntrackedOrigin],
    ) raises -> TextureView:
        var h = self._lib[].texture_create_view(self._handle, desc)
        return TextureView(self._lib, h)

