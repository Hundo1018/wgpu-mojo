"""
Surface RAII wrapper for on-screen rendering.

A Surface represents a platform window surface (Wayland/X11) that wgpu can
render into.  The normal flow is:

    surface = instance.create_surface_wayland(display, wl_surface)
    surface.configure(adapter_handle, device_handle, width, height)
    # render loop:
    frame = surface.get_current_texture()  # returns SurfaceFrame
    # ... render to tex ...
    surface.present()
"""

from std.memory import OpaquePointer
from std.memory import ArcPointer
from wgpu._backend.wgpu_native.loader import WGPULib
from wgpu._backend.wgpu_native.nulls import null_opaque, null_ptr, null_any_ptr
from wgpu._backend.wgpu_native.types import (
    WGPUSurfaceHandle, WGPUInstanceHandle, WGPUAdapterHandle, WGPUDeviceHandle, WGPUTextureHandle,
    WGPUTextureUsage, WGPUSType, WGPUPresentMode, WGPUCompositeAlphaMode,
    WGPUSurfaceGetCurrentTextureStatus,
)
from wgpu._backend.wgpu_native.alloc_guard import AllocGuard
from wgpu._backend.wgpu_native.handles import SurfaceHandle as SurfaceHandleNewtype
from wgpu._backend.wgpu_native.structs import (
    WGPUChainedStruct, WGPUStringView,
    WGPUSurfaceDescriptor, WGPUSurfaceCapabilities, WGPUSurfaceConfiguration,
    WGPUSurfaceTexture,
    WGPUSurfaceSourceWaylandSurface, WGPUSurfaceSourceXlibWindow, str_to_sv,
)
from wgpu._backend.wgpu_native.target import WGPU_TARGET_WEB
from wgpu._backend.wgpu_native.web_structs import (
    WGPUSurfaceSourceCanvasHTMLSelector,
    WGPU_STYPE_SURFACE_SOURCE_CANVAS_HTML_SELECTOR,
)


@fieldwise_init
struct SurfaceFrame(TrivialRegisterPassable):
    """Return value from Surface.get_current_texture().

    Use is_renderable() to check whether the frame is safe to draw into.
    A suboptimal frame is still renderable, but a resize is recommended.
    """
    var texture: WGPUTextureHandle
    var status:  UInt32

    def is_renderable(self) -> Bool:
        """True when the frame can be rendered to (optimal or suboptimal)."""
        return (
            self.status == WGPUSurfaceGetCurrentTextureStatus.SuccessOptimal or
            self.status == WGPUSurfaceGetCurrentTextureStatus.SuccessSuboptimal
        )

    def is_optimal(self) -> Bool:
        """True when the swapchain is in the ideal state."""
        return self.status == WGPUSurfaceGetCurrentTextureStatus.SuccessOptimal

    def is_suboptimal(self) -> Bool:
        """True when renderable but a surface resize / reconfigure is recommended."""
        return self.status == WGPUSurfaceGetCurrentTextureStatus.SuccessSuboptimal

    def is_lost(self) -> Bool:
        """True when the surface is lost and must be reconfigured before rendering."""
        return self.status == WGPUSurfaceGetCurrentTextureStatus.Lost


struct Surface(Movable):
    """RAII wrapper around a WGPUSurface for on-screen rendering."""

    var _lib:    ArcPointer[WGPULib]
    var _handle: WGPUSurfaceHandle
    var _format: UInt32   # texture format chosen during configure()
    var _width:  UInt32
    var _height: UInt32

    def __init__(out self, lib: ArcPointer[WGPULib], handle: WGPUSurfaceHandle):
        self._lib    = lib
        self._handle = handle
        self._format = 0
        self._width  = 0
        self._height = 0

    def __init__(out self, *, deinit move: Self):
        self._lib    = move._lib^
        self._handle = move._handle
        self._format = move._format
        self._width  = move._width
        self._height = move._height

    def __deinit__(deinit self):
        if Int(self._handle) != 0:
            self._lib[].surface_unconfigure(self._handle)
        self._lib[].surface_release(self._handle)

    def clone(self) -> Self:
        """Share ownership of this GPU object via `wgpuSurfaceAddRef`.

        A refcount bump, not a GPU-side copy: both wrappers refer to the same
        object and each releases on drop, so it survives until the last one
        goes away. The configured format/size carry over.
        """
        self._lib[].surface_add_ref(self._handle)
        var copy = Self(self._lib, self._handle)
        copy._format = self._format
        copy._width  = self._width
        copy._height = self._height
        return copy^

    # ------------------------------------------------------------------
    # Properties
    # ------------------------------------------------------------------

    def handle(self) -> SurfaceHandleNewtype:
        return SurfaceHandleNewtype(self._handle)

    def format(self) -> UInt32:
        """Texture format chosen during configure()."""
        return self._format

    def width(self) -> UInt32:
        return self._width

    def height(self) -> UInt32:
        return self._height

    # ------------------------------------------------------------------
    # Configure — query caps, pick format, call wgpuSurfaceConfigure
    # ------------------------------------------------------------------

    def configure(
        mut self,
        adapter: WGPUAdapterHandle,
        device: WGPUDeviceHandle,
        width: UInt32,
        height: UInt32,
        present_mode: UInt32 = WGPUPresentMode.Fifo,
        extra_usage: WGPUTextureUsage = WGPUTextureUsage(0),
    ):
        """Configure the swap chain. Must be called before get_current_texture().

        `extra_usage` is OR-ed onto RENDER_ATTACHMENT; pass COPY_SRC to read
        frames back (see wgpu.capture)."""
        # Query supported formats; use first (preferred) or fall back to Bgra8Unorm.
        var fmt: UInt32 = 0x1B  # Bgra8Unorm fallback
        with AllocGuard[WGPUSurfaceCapabilities](1) as caps_p:
            caps_p[] = WGPUSurfaceCapabilities(
                null_opaque(), UInt64(0),
                UInt(0), null_ptr[UInt32](),
                UInt(0), null_ptr[UInt32](),
                UInt(0), null_ptr[UInt32](),
            )
            _ = self._lib[].surface_get_capabilities(self._handle, adapter, caps_p)
            if caps_p[].format_count > 0:
                fmt = caps_p[].formats[unsafe_offset=0]
            self._lib[].surface_capabilities_free(caps_p)

        self._format = fmt
        self._width  = width
        self._height = height

        with AllocGuard[WGPUSurfaceConfiguration](1) as config_p:
            config_p[] = WGPUSurfaceConfiguration(
                null_opaque(),
                device,
                fmt,
                UInt64((WGPUTextureUsage.RENDER_ATTACHMENT | extra_usage).value),
                width,
                height,
                UInt(0),
                null_ptr[UInt32](),
                WGPUCompositeAlphaMode.Auto,
                present_mode,
            )
            self._lib[].surface_configure(self._handle, config_p)

    # ------------------------------------------------------------------
    # Per-frame operations
    # ------------------------------------------------------------------

    def get_current_texture(self) -> SurfaceFrame:
        """Acquire the next swapchain texture.

        Returns a SurfaceFrame. Render only when status == 1 or 2.
        """
        with AllocGuard[WGPUSurfaceTexture](1) as st_p:
            st_p[] = WGPUSurfaceTexture(
                null_opaque(),
                null_opaque(),
                UInt32(0),
            )
            self._lib[].surface_get_current_texture(self._handle, st_p)
            return SurfaceFrame(st_p[].texture, st_p[].status)

    def present(self):
        """Present the rendered frame.

        wgpuSurfacePresent returns a WGPUStatus. It is discarded here rather
        than raised: a non-success status is normal when the surface is
        outdated (a resize, typically), and a render loop should respond by
        reconfiguring, not by unwinding. Callers that need it can read the
        status through the loader directly.

        On the web this does nothing: the browser presents the canvas when
        control returns to its event loop (there is no
        wgpuSurfacePresent in the browser).
        """
        comptime if not WGPU_TARGET_WEB:
            _ = self._lib[].surface_present(self._handle)

# ------------------------------------------------------------------
# Factory functions — platform-specific surface creation
# (Free functions because static methods on parameterized structs
#  can't infer the struct's implicit parameters.)
# ------------------------------------------------------------------

def create_surface_wayland(
    lib: ArcPointer[WGPULib],
    inst: WGPUInstanceHandle,
    display: OpaquePointer[MutUntrackedOrigin],
    wayland_surface: OpaquePointer[MutUntrackedOrigin],
) raises -> Surface:
    """Create a surface from a Wayland display and wl_surface pointer."""
    # `with` scopes, not bare guards: a guard whose last use is `.ptr()` is
    # destroyed by ASAP destruction right there — before wgpu-native reads the
    # chain — and the freed SType made it panic with "Unsupported Surface".
    var h: WGPUSurfaceHandle
    with AllocGuard[WGPUSurfaceSourceWaylandSurface](1) as src:
        src[] = WGPUSurfaceSourceWaylandSurface(
            WGPUChainedStruct(null_opaque(), WGPUSType.SurfaceSourceWaylandSurface),
            display,
            wayland_surface,
        )
        with AllocGuard[WGPUSurfaceDescriptor](1) as desc:
            desc[] = WGPUSurfaceDescriptor(
                src.unsafe_bitcast[NoneType](), WGPUStringView.null_view()
            )
            h = lib[].instance_create_surface(inst, desc)
    if h == null_opaque():
        raise Error("wgpuInstanceCreateSurface returned null (Wayland)")
    return Surface(lib, h)

def create_surface_xlib(
    lib: ArcPointer[WGPULib],
    inst: WGPUInstanceHandle,
    display: OpaquePointer[MutUntrackedOrigin],
    window: UInt64,
) raises -> Surface:
    """Create a surface from an X11 Display* and Window id."""
    # `with` scopes for the same reason as create_surface_wayland.
    var h: WGPUSurfaceHandle
    with AllocGuard[WGPUSurfaceSourceXlibWindow](1) as src:
        src[] = WGPUSurfaceSourceXlibWindow(
            WGPUChainedStruct(null_opaque(), WGPUSType.SurfaceSourceXlibWindow),
            display,
            window,
        )
        with AllocGuard[WGPUSurfaceDescriptor](1) as desc:
            desc[] = WGPUSurfaceDescriptor(
                src.unsafe_bitcast[NoneType](), WGPUStringView.null_view()
            )
            h = lib[].instance_create_surface(inst, desc)
    if h == null_opaque():
        raise Error("wgpuInstanceCreateSurface returned null (X11)")
    return Surface(lib, h)


def create_surface_canvas(
    lib: ArcPointer[WGPULib],
    inst: WGPUInstanceHandle,
    selector: String,
) raises -> Surface:
    """Create a surface from an HTML canvas, by CSS selector (e.g. "#canvas").
    Web target only."""
    comptime assert WGPU_TARGET_WEB, "create_surface_canvas needs -D WGPU_TARGET=web"
    var h: WGPUSurfaceHandle
    with AllocGuard[WGPUSurfaceSourceCanvasHTMLSelector](1) as src:
        src[] = WGPUSurfaceSourceCanvasHTMLSelector(
            WGPUChainedStruct(null_opaque(), WGPU_STYPE_SURFACE_SOURCE_CANVAS_HTML_SELECTOR),
            str_to_sv(selector),
        )
        with AllocGuard[WGPUSurfaceDescriptor](1) as desc:
            desc[] = WGPUSurfaceDescriptor(
                src.unsafe_bitcast[NoneType](), WGPUStringView.null_view()
            )
            h = lib[].instance_create_surface(inst, desc)
    _ = selector
    if h == null_opaque():
        raise Error("wgpuInstanceCreateSurface returned null (canvas " + selector + ")")
    return Surface(lib, h)
